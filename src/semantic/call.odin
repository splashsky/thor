package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Call checking over resolved procedures (see call-checking.md).
// Direct calls match positional and named arguments against parameter
// symbols with untyped conversion toward parameter types; procedure
// groups trial members silently and resolve the unique best score.
// Typed arguments never convert. Construction failures return Errors;
// language violations report SEM015 into caller buffers. Results
// answer the first result type, or the zero operand for void.

// One call argument: an empty name marks a positional argument, and
// the span locates the argument itself for diagnostics. Binding
// diagnostics span the whole named argument through `arg_span`,
// which matches `span` for positional arguments.
Call_Argument :: struct {
	name:     string,
	span:     source.Span,
	value:    Operand,
	spelling: string,
	folded:   string,
	arg_span: source.Span,
	// Already-reported arguments skip conversion but still count
	// for arity; later siblings of a failed expansion suppress.
	poisoned: bool,
}

// Calls a procedure type with positional and named arguments. Missing
// parameters with defaults score without diagnostics; the first
// missing one without a default fails. Extra positionals fail once
// without converting bound arguments, and otherwise every bound
// argument converts toward its parameter type.
@(require_results)
check_call :: proc(artifact: Artifact, callee: Type_ID, name: string, args: []Call_Argument, span: source.Span, param_spellings: []string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None {
		return {}, state.diagnostics, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, state.diagnostics, info_error
	}
	if info.kind != .Proc {
		emit_not_callable(&state, span)
		return {}, drained(&state)
	}
	outcome := match_call_arguments(artifact, info, name, args, span, param_spellings, description, scratch, &state)
	if outcome.blocked != 0 || outcome.hard != 0 || outcome.close != 0 {
		return {}, drained(&state)
	}
	return Operand{type = proc_result_type(artifact, info)}, drained(&state)
}

// Counts one procedure type's results for drivers deciding value
// positions. Non-procedure types fail; the count answers void,
// single, and multi-result shapes alike.
@(require_results)
proc_result_count :: proc(artifact: Artifact, callee: Type_ID) -> (int, Error) {
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None {
		return 0, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, info_error
	}
	if info.kind != .Proc {
		return 0, .Invalid_Kind
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	count := 0
	for symbol in data.symbols {
		if symbol.scope == info.results {
			count += 1
		}
	}
	return count, .None
}

// Fills one procedure type's result types in symbol order for
// drivers expanding multi-result calls. Overfull buffers and
// untyped members fail; non-procedure types fail.
@(require_results)
proc_result_types :: proc(artifact: Artifact, callee: Type_ID, out: []Type_ID) -> (int, Error) {
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None {
		return 0, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, info_error
	}
	if info.kind != .Proc {
		return 0, .Invalid_Kind
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	count := 0
	for symbol in data.symbols {
		if symbol.scope != info.results {
			continue
		}
		if count >= len(out) {
			return 0, .Too_Large
		}
		if symbol.type == 0 {
			return 0, .Dangling_Reference
		}
		out[count] = symbol.type
		count += 1
	}
	return count, .None
}

// Reports one call result used where a value is required: void
// calls cannot supply values, and multi-result calls need an
// arity position that expands them. Single results report nothing.
@(require_results)
check_call_result_use :: proc(artifact: Artifact, span: source.Span, spelling: string, count: int, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	_ = artifact
	state := name_check_state{messages = messages, labels = labels, text = text}
	if count == 0 {
		emit_void_result(&state, span, spelling)
	} else if count > 1 {
		emit_multi_result(&state, span, count)
	}
	if state.exhausted {
		return 0, .Exhausted
	}
	return drained(&state)
}

// Reports one void call used as a unary operand, which takes the
// operator-specific shape.
@(require_results)
check_void_unary_use :: proc(artifact: Artifact, span: source.Span, spelling: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	_ = artifact
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expression has no value '", spelling, "'")
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Use a call that returns a value."})
	return drained(&state)
}

// Reports one void call used as a compound-assignment value or an
// index, which share the trailing shape.
@(require_results)
check_void_compound_use :: proc(artifact: Artifact, span: source.Span, spelling: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	_ = artifact
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'", spelling, "' used as a value")
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Use a call that returns a value."})
	return drained(&state)
}

@(private="package")
emit_void_result :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "'", spelling, "' call does not return a value and cannot be used as a value")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Use the call as a statement."})
}

@(private="package")
emit_multi_result :: proc(state: ^name_check_state, span: source.Span, count: int) {
	digits: [32]u8
	message, message_ok := compose_message(state, render_u64(u64(count), digits[:]), "-valued expression found where single value expected", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Bind each result to its own name."})
}

// One overload candidate supplied by the driver in declaration
// order. The driver flattens nested groups, renders the signature
// (`proc` type with defaults and results) and the declaration site
// (`path(line:col)`), and qualifies the display name with its package.
// Parameter spellings render the rechecked winner's goal types when
// the driver knows them.
Call_Group_Member :: struct {
	proc_type: Type_ID,
	name:      string,
	qualified: string,
	signature: string,
	location:  string,
	params:    []string,
}

// Calls a procedure group, resolving the unique best overload. A
// single member checks directly with errors surfacing under the group
// name; multiple members trial silently with rollback, eliminate
// binding-blocked candidates, and rank survivors by (hard failures,
// close failures, score). Zero survivors and hard-tied survivors fail
// with the no-match diagnostic listing every member, clean-tied
// survivors fail with the ambiguous diagnostic listing the tie, and a
// unique survivor rechecks with errors surfacing unless fully clean.
// Duplicate signatures are a declaration error, so success ties only
// arise from genuinely ambiguous arguments. The call span locates
// member diagnostics; the name span locates group diagnostics.
@(require_results)
check_call_group :: proc(artifact: Artifact, name: string, members: []Call_Group_Member, args: []Call_Argument, span, name_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(members) == 0 {
		emit_no_match(&state, span, name)
		return {}, drained(&state)
	}
	if len(members) == 1 {
		info, info_error := type_info(artifact, members[0].proc_type)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind != .Proc {
			return {}, state.diagnostics, .Invalid_Symbol
		}
		outcome := match_call_arguments(artifact, info, name, args, span, members[0].params, description, scratch, &state)
		if outcome.blocked != 0 || outcome.hard != 0 || outcome.close != 0 {
			return {}, drained(&state)
		}
		return Operand{type = proc_result_type(artifact, info)}, drained(&state)
	}
	trials := make([]Match_Result, len(members), scratch)
	if trials == nil {
		return {}, state.diagnostics, .Allocation_Failed
	}
	defer delete(trials, scratch)
	for member, i in members {
		info, info_error := type_info(artifact, member.proc_type)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind != .Proc {
			return {}, state.diagnostics, .Invalid_Symbol
		}
		trials[i] = trial_call_arguments(artifact, info, name, args, span, description, scratch, &state)
	}
	alive := make([dynamic]int, 0, len(members), scratch)
	defer delete(alive)
	for outcome, i in trials {
		if outcome.blocked == 0 {
			append(&alive, i)
		}
	}
	if len(alive) == 0 {
		emit_no_match_multi(&state, name_span, name, members, args, description, scratch, artifact)
		return {}, drained(&state)
	}
	best := alive[0]
	tied := false
	for i in alive[1:] {
		order := compare_trials(trials[i], trials[best])
		if order < 0 {
			best = i
			tied = false
		} else if order == 0 {
			tied = true
		}
	}
	if tied {
		if trials[best].hard != 0 {
			emit_no_match_multi(&state, name_span, name, members, args, description, scratch, artifact)
			return {}, drained(&state)
		}
		emit_ambiguous(&state, name_span, name, members, trials, best, args, description, scratch, artifact)
		return {}, drained(&state)
	}
	if trials[best].close != 0 || trials[best].hard != 0 {
		winner_info, winner_error := type_info(artifact, members[best].proc_type)
		if winner_error != .None {
			return {}, state.diagnostics, winner_error
		}
		_ = match_call_arguments(artifact, winner_info, name, args, span, members[best].params, description, scratch, &state)
		return {}, drained(&state)
	}
	winner_info, winner_error := type_info(artifact, members[best].proc_type)
	if winner_error != .None {
		return {}, state.diagnostics, winner_error
	}
	return Operand{type = proc_result_type(artifact, winner_info)}, drained(&state)
}

// Orders trial outcomes lexicographically: fewer hard failures win,
// then fewer close failures, then the lower conversion score.
@(private="package", require_results)
compare_trials :: proc "contextless" (a, b: Match_Result) -> int {
	if a.hard != b.hard {
		return -1 if a.hard < b.hard else 1
	}
	if a.close != b.close {
		return -1 if a.close < b.close else 1
	}
	if a.score != b.score {
		return -1 if a.score < b.score else 1
	}
	return 0
}

// One graded argument match: the conversion score plus the count of
// blocked bindings (arity, name, and missing violations plus
// untriable operands), close failures (untyped bool toward integer
// goals, diagnosed with the legacy shape), and hard failures (every
// other failed conversion). Clean means no failures of any kind;
// groups eliminate blocked candidates first, then rank survivors by
// (hard, close, score).
Match_Result :: struct {
	score:   int,
	close:   int,
	hard:    int,
	blocked: int,
}

// One bound argument outcome: Fits converts cleanly, Close is an
// untyped bool toward an integer goal, and Fails covers every other
// failure including binding violations counted by the matcher.
Arg_Match :: enum {
	Fits,
	Close,
	Fails,
}

// Matches arguments against parameters in order: extra positionals
// fail once, unknown and duplicate names fail each, and only the first
// missing parameter without a default fails. Bound arguments convert
// toward their parameter type for the score; binding violations block
// the candidate while conversion failures grade into close and hard
// counts. Scores prefer exact types, then same-domain conversion,
// then cross-domain conversion, with defaulted parameters penalized.
@(private="package", require_results)
match_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, param_spellings: []string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> Match_Result {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return Match_Result{blocked = 1}
	}
	params := make([dynamic]Symbol_ID, 0, len(args) + 1, scratch)
	defer delete(params)
	for symbol, i in data.symbols {
		if symbol.scope == info.params {
			append(&params, Symbol_ID(i + 1))
		}
	}
	bound := make([]int, len(params), scratch)
	defer delete(bound, scratch)
	for i in 0..<len(params) {
		bound[i] = -1
	}
	outcome: Match_Result
	positionals := 0
	for arg in args {
		if arg.name == "" {
			positionals += 1
		}
	}
	overflowed := false
	position := 0
	for arg, index in args {
		if arg.name != "" {
			continue
		}
		if position >= len(params) {
			if !overflowed {
				emit_too_many(state, span, name, len(params), positionals)
				overflowed = true
				outcome.blocked += 1
			}
			continue
		}
		bound[position] = index
		position += 1
	}
	for arg, index in args {
		if arg.name == "" {
			continue
		}
		target := -1
		for param, i in params {
			if member_name(data, data.symbols[int(param) - 1]) == arg.name {
				target = i
				break
			}
		}
		if target < 0 {
			emit_unknown_param(state, arg.arg_span, arg.name)
			outcome.blocked += 1
			continue
		}
		if bound[target] >= 0 {
			emit_duplicate_param(state, arg.arg_span, arg.name)
			outcome.blocked += 1
			continue
		}
		bound[target] = index
	}
	missing_reported := false
	for i in 0..<len(params) {
		if bound[i] >= 0 {
			continue
		}
		if has_param_default(data, params[i]) {
			outcome.score += 1
			continue
		}
		if !missing_reported {
			param_name := member_name(data, data.symbols[int(params[i]) - 1])
			param_spelling := param_type_spelling(artifact, data, params[i], description)
			emit_missing_param(state, span, param_name, param_spelling)
			missing_reported = true
			outcome.blocked += 1
		}
	}
	if overflowed {
		return outcome
	}
	siblings: Sibling_Failure
	for i in 0..<len(params) {
		if bound[i] < 0 {
			continue
		}
		if sibling_suppressed(siblings, args[bound[i]].span, bound[i]) {
			continue
		}
		if args[bound[i]].poisoned {
			note_sibling_failure(&siblings, args[bound[i]].span, bound[i])
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return Match_Result{blocked = 1}
		}
		goal_spelling := ""
		if i < len(param_spellings) {
			goal_spelling = param_spellings[i]
		}
		points, argument_match := check_call_argument(artifact, data, data.symbols[int(params[i]) - 1].type, argument, args[bound[i]].span, args[bound[i]].spelling, args[bound[i]].folded, goal_spelling, description, scratch, state)
		outcome.score += points
		switch argument_match {
		case .Fits:
		case .Close:
			outcome.close += 1
			note_sibling_failure(&siblings, args[bound[i]].span, bound[i])
		case .Fails:
			outcome.hard += 1
			note_sibling_failure(&siblings, args[bound[i]].span, bound[i])
		}
	}
	return outcome
}

// Trials one overload with rollback: diagnostics vanish unless the
// match is clean, and clean matches never emit, so a clean winner
// needs no second pass.
@(private="package", require_results)
trial_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> Match_Result {
	saved_diagnostics := state.diagnostics
	saved_labels := state.labels_used
	saved_text := state.text_used
	saved_exhausted := state.exhausted
	outcome := match_call_arguments(artifact, info, name, args, span, nil, description, scratch, state)
	if outcome.blocked != 0 || outcome.close != 0 || outcome.hard != 0 {
		state.diagnostics = saved_diagnostics
		state.labels_used = saved_labels
		state.text_used = saved_text
		state.exhausted = saved_exhausted
	}
	return outcome
}

// Whether a parameter carries a recorded default value.
@(private="package", require_results)
has_param_default :: proc "contextless" (data: ^Artifact_Data, param: Symbol_ID) -> bool {
	for given in data.defaults {
		if given.symbol == param {
			return true
		}
	}
	return false
}

// Outcome of converting one value toward a goal type without emitting:
// calls and declarations share these conversion rules while reporting
// their own diagnostics. Fits carries the overload score; Truncates
// carries the rendered value; Convert carries the value text and its
// untyped domain name. Close is an untyped bool toward an integer
// goal: diagnosed with the legacy shape like Convert, but ranked
// closer than hard failures in procedure-group trials.
Conversion_Kind :: enum {
	Fits,
	Truncates,
	Convert,
	Close,
	Assign,
}

Conversion :: struct {
	kind:   Conversion_Kind,
	score:  int,
	shown:  string,
	value:  string,
	source: string,
	// Union goal resolution. A lone close match reports with the
	// variant spelling; listed variants render the ambiguous or
	// only-accepts tails. Scratch-owned; nil when unused.
	close_variant:  Type_ID,
	list_variants:  []Type_ID,
	list_ambiguous: bool,
}

// Converts one value toward a goal type. Typed values must equal the
// goal exactly; untyped constants convert with representability
// enforced, scoring exact defaults first, same-domain conversion
// next, and cross-domain conversion last.
@(private="package", require_results)
convert_argument :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, argument: Side, description: target.Description, scratch: mem.Allocator) -> (Conversion, Error) {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return {}, canonical_error
	}
	pinfo, pinfo_error := type_info(artifact, canonical)
	if pinfo_error != .None {
		return {}, pinfo_error
	}
	if pinfo.kind == .Distinct && argument.type == 0 {
		base, base_ok := unwrap_distinct(artifact, canonical)
		if !base_ok {
			return {}, .Invalid_Type
		}
		return convert_argument(artifact, data, base, argument, description, scratch)
	}
	if pinfo.kind == .Union {
		return convert_union_argument(artifact, data, canonical, argument, description, scratch)
	}
	if argument.type != 0 {
		equal, equal_error := types_equal(artifact, argument.type, canonical)
		if equal_error != .None {
			return {}, equal_error
		}
		if equal {
			return Conversion{kind = .Fits}, .None
		}
		return Conversion{kind = .Assign}, .None
	}
	switch argument.class {
	case .Untyped_Int:
		#partial switch pinfo.kind {
		case .Integer:
			_, value_error := const_to_integer(argument.text, pinfo.signed, pinfo.bits, description, scratch)
			if value_error == .Overflow {
				return Conversion{kind = .Convert, value = argument.text, source = "untyped integer"}, .None
			}
			if value_error != .None {
				return {}, value_error
			}
			if pinfo.bits == 0 && pinfo.signed {
				return Conversion{kind = .Fits}, .None
			}
			return Conversion{kind = .Fits, score = 1}, .None
		case .Float:
			_, value_error := const_to_float(argument.text, pinfo.bits, scratch)
			if value_error == .Overflow {
				return Conversion{kind = .Convert, value = argument.text, source = "untyped integer"}, .None
			}
			if value_error != .None {
				return {}, value_error
			}
			return Conversion{kind = .Fits, score = 2}, .None
		}
		return Conversion{kind = .Convert, value = argument.text, source = "untyped integer"}, .None
	case .Untyped_Float:
		#partial switch pinfo.kind {
		case .Float:
			_, value_error := const_to_float(argument.text, pinfo.bits, scratch)
			if value_error == .Overflow {
				return Conversion{kind = .Convert, value = argument.text, source = "untyped float"}, .None
			}
			if value_error != .None {
				return {}, value_error
			}
			if pinfo.bits == 64 {
				return Conversion{kind = .Fits}, .None
			}
			return Conversion{kind = .Fits, score = 1}, .None
		case .Integer:
			_, value_error := const_to_integer(argument.text, pinfo.signed, pinfo.bits, description, scratch)
			if value_error == .Truncates {
				rendered := make([]u8, len(argument.text) + 8, scratch)
				if rendered == nil {
					return {}, .Allocation_Failed
				}
				shown, shown_error := const_render_truncation(argument.text, rendered)
				if shown_error != .None {
					return {}, shown_error
				}
				return Conversion{kind = .Truncates, shown = shown}, .None
			}
			if value_error == .Overflow {
				return Conversion{kind = .Convert, value = argument.text, source = "untyped float"}, .None
			}
			if value_error != .None {
				return {}, value_error
			}
			return Conversion{kind = .Fits, score = 2}, .None
		}
		return Conversion{kind = .Convert, value = argument.text, source = "untyped float"}, .None
	case .Untyped_Bool:
		if pinfo.kind == .Boolean {
			return Conversion{kind = .Fits}, .None
		}
		if is_integer_goal(artifact, goal) {
			return Conversion{kind = .Close, value = argument.text, source = "untyped bool"}, .None
		}
		return Conversion{kind = .Convert, value = argument.text, source = "untyped bool"}, .None
	case .Untyped_String:
		if pinfo.kind == .String {
			return Conversion{kind = .Fits}, .None
		}
		value, value_ok := convert_value(argument, scratch)
		if !value_ok {
			return {}, .Allocation_Failed
		}
		return Conversion{kind = .Convert, value = value, source = "untyped string"}, .None
	case .Untyped_Nil:
		if goal_is_nilable(artifact, canonical) {
			return Conversion{kind = .Fits}, .None
		}
		return Conversion{kind = .Close, value = argument.text, source = "untyped nil"}, .None
	case .Integer, .Float, .Bool, .Enum, .String, .Bit_Set, .Other, .Invalid:
		return Conversion{kind = .Assign}, .None
	}
	return Conversion{kind = .Assign}, .None
}

// Whether a canonical goal type accepts `nil` as a value: pointers,
// procedures, maps, slices, and enums (where `nil` is the zero
// value). Unions accept `nil` through their own conversion; every
// other goal reports the legacy conversion shape. Distinct bindings
// unwrap to their base.
@(private="package", require_results)
goal_is_nilable :: proc(artifact: Artifact, canonical: Type_ID) -> bool {
	unwrapped, unwrap_ok := unwrap_distinct(artifact, canonical)
	if !unwrap_ok {
		return false
	}
	info, info_error := type_info(artifact, unwrapped)
	if info_error != .None {
		return false
	}
	#partial switch info.kind {
	case .Pointer, .Proc, .Map, .Slice, .Enum:
		return true
	}
	return false
}

// Suggests an explicit cast when a typed-assign failure only fails
// on distinctness: both sides unwrap to the same type. Returns the
// note text, or empty when no cast applies. Composed into the
// caller's message state.
@(private="package", require_results)
assign_cast_note :: proc(artifact: Artifact, goal, source: Type_ID, state: ^name_check_state, goal_spelling: string) -> (string, bool) {
	unwrapped_goal, goal_ok := unwrap_distinct(artifact, goal)
	unwrapped_source, source_ok := unwrap_distinct(artifact, source)
	if !goal_ok || !source_ok {
		return "", true
	}
	equal, equal_error := types_equal(artifact, unwrapped_goal, unwrapped_source)
	if equal_error != .None || !equal {
		return "", true
	}
	return compose_message(state, "\tSuggestion: The expression may be directly casted to type ", goal_spelling, "")
}

// Follows distinct bindings to their base type, resolving aliases
// along the way. Anything else answers the input unchanged;
// broken links fail.
@(private="package", require_results)
unwrap_distinct :: proc(artifact: Artifact, id: Type_ID) -> (Type_ID, bool) {
	current := id
	for _ in 0..=64 {
		canonical, canonical_error := type_identity(artifact, current)
		if canonical_error != .None {
			return 0, false
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return 0, false
		}
		if info.kind != .Distinct {
			return canonical, true
		}
		if info.elem_a == 0 {
			return 0, false
		}
		current = info.elem_a
	}
	return 0, false
}

// Converts one value toward a union goal. Typed values must equal a
// variant; `nil` fits every union; untyped constants score each
// variant with the ordinary rules, where the unique best fit wins,
// tied fits and multiple close matches report ambiguous, a lone
// close match reports with the variant spelling, and anything else
// lists every variant. Diagnostics stay `Convert` so callers keep
// their own shapes; declaration sites render the union tails.
@(private="package", require_results)
convert_union_argument :: proc(artifact: Artifact, data: ^Artifact_Data, canonical: Type_ID, argument: Side, description: target.Description, scratch: mem.Allocator) -> (Conversion, Error) {
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Union {
		return {}, .Invalid_Kind
	}
	variants := make([dynamic]Type_ID, 0, 4, scratch)
	if variants == nil {
		return {}, .Allocation_Failed
	}
	if collect_error := collect_union_variants(artifact, info.members, &variants); collect_error != .None {
		return {}, collect_error
	}
	if argument.type != 0 {
		same, same_error := types_equal(artifact, argument.type, canonical)
		if same_error != .None {
			return {}, same_error
		}
		if same {
			return Conversion{kind = .Fits}, .None
		}
		index, _ := match_union_variant(artifact, variants[:], argument.type)
		if index >= 0 {
			return Conversion{kind = .Fits}, .None
		}
		return Conversion{kind = .Assign}, .None
	}
	if argument.class == .Untyped_Nil {
		return Conversion{kind = .Fits}, .None
	}
	closes := make([dynamic]int, 0, len(variants), scratch)
	fits := make([dynamic]int, 0, len(variants), scratch)
	if len(variants) > 0 && (closes == nil || fits == nil) {
		return {}, .Allocation_Failed
	}
	best := -1
	best_score := max(int)
	best_tied := false
	close_hit: Conversion
	for variant, i in variants {
		trial, trial_error := convert_argument(artifact, data, variant, argument, description, scratch)
		if trial_error != .None {
			return {}, trial_error
		}
		switch trial.kind {
		case .Fits:
			if trial.score < best_score {
				best_score = trial.score
				best = i
				best_tied = false
				clear(&fits)
				append(&fits, i)
			} else if trial.score == best_score {
				best_tied = true
				append(&fits, i)
			}
		case .Close:
			if len(closes) == 0 {
				close_hit = trial
			}
			append(&closes, i)
		case .Truncates, .Convert, .Assign:
		}
	}
	if best >= 0 && !best_tied {
		return Conversion{kind = .Fits, score = best_score}, .None
	}
	if best >= 0 || len(closes) > 1 {
		slots := closes[:]
		if best >= 0 {
			slots = fits[:]
		}
		tied := union_select_variants(variants[:], slots, scratch)
		if tied == nil {
			return {}, .Allocation_Failed
		}
		return Conversion{kind = .Convert, value = argument.text, source = domain_name(argument), list_variants = tied, list_ambiguous = true}, .None
	}
	if len(closes) == 1 {
		// Stays `Convert` so callers keep their own shapes; the
		// declaration site renders the variant spelling.
		return Conversion{kind = .Convert, value = close_hit.value, source = close_hit.source, close_variant = variants[closes[0]]}, .None
	}
	if variants[:] == nil {
		return {}, .Allocation_Failed
	}
	return Conversion{kind = .Convert, value = argument.text, source = domain_name(argument), list_variants = variants[:]}, .None
}

// Maps union member slots to their variant types for diagnostic
// lists. Scratch-owned; reports nil when nothing is selected.
@(private="package", require_results)
union_select_variants :: proc(variants: []Type_ID, slots: []int, scratch: mem.Allocator) -> []Type_ID {
	out := make([]Type_ID, len(slots), scratch)
	if len(slots) > 0 && out == nil {
		return nil
	}
	for slot, i in slots {
		out[i] = variants[slot]
	}
	return out
}

// Converts one bound argument toward its parameter type for the
// score, reporting SEM015 on failure. Untyped failures take the
// `got` shape, integer overflow the numeric shape with the violated
// bound, untyped bools toward integer goals and enum goals the legacy
// shape, and typed mismatches the procedure-argument tail.
@(private="package", require_results)
check_call_argument :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, argument: Side, span: source.Span, spelling, folded, goal_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (int, Arg_Match) {
	conversion, conversion_error := convert_argument(artifact, data, goal, argument, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return 0, .Fails
	}
	rendered := type_spelling_or(goal_spelling, artifact, goal, description)
	switch conversion.kind {
	case .Fits:
		return conversion.score, .Fits
	case .Truncates:
		emit_truncated_arg(state, span, spelling, rendered, conversion.shown)
		return 0, .Fails
	case .Convert:
		if goal_is_enum(artifact, goal) {
			emit_enum_arg(state, span, spelling, rendered, conversion.source)
			return 0, .Fails
		}
		if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && argument.class == .Untyped_Int {
			emit_numeric_arg(state, span, spelling, folded, rendered, signed, bits, scratch)
			return 0, .Fails
		}
		emit_convert_arg(state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling))
		return 0, .Fails
	case .Close:
		emit_enum_arg(state, span, spelling, rendered, conversion.source)
		return 0, .Close
	case .Assign:
		note, note_ok := assign_cast_note(artifact, goal, argument.type, state, rendered)
		if !note_ok {
			state.exhausted = true
			return 0, .Fails
		}
		emit_assign_arg(state, span, spelling, assign_source_name(artifact, argument, scratch), rendered, note)
		return 0, .Fails
	}
	return 0, .Fails
}

// Diagnostic spelling of a parameter type.
@(private="package", require_results)
param_type_spelling :: proc(artifact: Artifact, data: ^Artifact_Data, param: Symbol_ID, description: target.Description) -> string {
	return target_spelling(artifact, data.symbols[int(param) - 1].type, description)
}

// First result type of a procedure, or 0 for void.
@(private="package", require_results)
proc_result_type :: proc(artifact: Artifact, info: Type_Info) -> Type_ID {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0
	}
	if info.results == 0 {
		return 0
	}
	for symbol in data.symbols {
		if symbol.scope == info.results {
			return symbol.type
		}
	}
	return 0
}

// SEM015 emitters: procedure-call violations.
@(private="package")
emit_enum_arg :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Convert the argument to the parameter type explicitly."})
}

@(private="package")
emit_convert_arg :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string) {
	message, message_ok := compose_got_convert(state, spelling, goal, source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Convert the argument to the parameter type explicitly."})
}

@(private="package")
emit_not_callable :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Cannot call a non-procedure value.", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Call a procedure or procedure group instead."})
}

@(private="package")
emit_too_many :: proc(state: ^name_check_state, span: source.Span, name: string, expected, got: int) {
	expected_digits: [32]u8
	got_digits: [32]u8
	message, message_ok := compose_too_many(state, name, render_u64(u64(expected), expected_digits[:]), render_u64(u64(got), got_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Remove the extra arguments."})
}

@(private="package", require_results)
compose_too_many :: proc(state: ^name_check_state, name, expected, got: string) -> (string, bool) {
	before := "Too many arguments for '"
	middle := "', expected "
	between := " arguments, got "
	after := ""
	need := len(before) + len(name) + len(middle) + len(expected) + len(between) + len(got) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], expected)
	at += len(expected)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], got)
	at += len(got)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_missing_param :: proc(state: ^name_check_state, span: source.Span, name, spelling: string) {
	message, message_ok := compose_missing_param(state, name, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass the missing parameter."})
}

@(private="package", require_results)
compose_missing_param :: proc(state: ^name_check_state, name, spelling: string) -> (string, bool) {
	before := "Parameter '"
	middle := "' of type '"
	after := "' is missing in procedure call"
	need := len(before) + len(name) + len(middle) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_unknown_param :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "No parameter named '", name, "' for this procedure type")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Rename the argument to a declared parameter."})
}

@(private="package")
emit_duplicate_param :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Duplicate parameter '", name, "' in procedure call")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass the parameter only once."})
}

@(private="package")
emit_assign_arg :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string, note: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in a procedure argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if len(note) > 0 {
		fixed := [1]string{note}
		notes = fixed[:]
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, notes, "Convert the argument to the parameter type explicitly."})
}

@(private="package")
emit_truncated_arg :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass a whole value for the parameter type."})
}

@(private="package")
emit_numeric_arg :: proc(state: ^name_check_state, span: source.Span, spelling, folded, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
	first := fold_or_spelling(folded, spelling)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	if !bound_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_numeric_overflow(state, first, spelling, goal, bound)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass a value the parameter type can represent."})
}

@(private="package")
emit_no_match :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "No procedures or ambiguous call for procedure group '", name, "' that match with the given arguments.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass arguments matching one group member."})
}

// Reports tied group winners: the ambiguous head plus the given
// argument types in call order and one bare-name candidate line per
// tied member in declaration order. Continuation lines travel in
// notes so structured renderers can join them verbatim.
@(private="package")
emit_ambiguous :: proc(state: ^name_check_state, span: source.Span, name: string, members: []Call_Group_Member, trials: []Match_Result, best: int, args: []Call_Argument, description: target.Description, scratch: mem.Allocator, artifact: Artifact) {
	message, message_ok := compose_message(state, "Ambiguous procedure group call '", name, "' that match with the given arguments")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([dynamic]string, 0, 2 + len(args) + len(members), scratch)
	types_line, types_ok := compose_message(state, "\tGiven argument types:", "", "")
	if !types_ok {
		state.exhausted = true
		return
	}
	append(&notes, types_line)
	for arg in args {
		bullet, bullet_ok := compose_arg_bullet(state, artifact, arg, description)
		if !bullet_ok {
			state.exhausted = true
			return
		}
		append(&notes, bullet)
	}
	for member, i in members {
		if compare_trials(trials[i], trials[best]) != 0 {
			continue
		}
		display, display_ok := compose_candidate_line(state, member.name, member.signature, member.location, 0)
		if !display_ok {
			state.exhausted = true
			return
		}
		append(&notes, display)
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, notes[:], "Pass arguments matching one group member."})
}

// Reports zero group winners: the no-match head plus the given
// argument types (or the no-arguments line) and one qualified,
// `at`-aligned candidate line per member in declaration order.
@(private="package")
emit_no_match_multi :: proc(state: ^name_check_state, span: source.Span, name: string, members: []Call_Group_Member, args: []Call_Argument, description: target.Description, scratch: mem.Allocator, artifact: Artifact) {
	message, message_ok := compose_message(state, "No procedures or ambiguous call for procedure group '", name, "' that match with the given arguments.")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([dynamic]string, 0, 3 + len(args) + len(members), scratch)
	if len(args) == 0 {
		empty, empty_ok := compose_message(state, "\tNo given arguments", "", "")
		if !empty_ok {
			state.exhausted = true
			return
		}
		append(&notes, empty)
	} else {
		types_line, types_ok := compose_message(state, "\tGiven argument types:", "", "")
		if !types_ok {
			state.exhausted = true
			return
		}
		append(&notes, types_line)
		for arg in args {
			bullet, bullet_ok := compose_arg_bullet(state, artifact, arg, description)
			if !bullet_ok {
				state.exhausted = true
				return
			}
			append(&notes, bullet)
		}
	}
	suggest, suggest_ok := compose_message(state, "Did you mean one of the following overloads?", "", "")
	if !suggest_ok {
		state.exhausted = true
		return
	}
	append(&notes, suggest)
	width := 0
	for member in members {
		length := len(member.qualified) + len(" :: ") + len(member.signature)
		if length > width {
			width = length
		}
	}
	for member in members {
		length := len(member.qualified) + len(" :: ") + len(member.signature)
		display, display_ok := compose_candidate_line(state, member.qualified, member.signature, member.location, width - length)
		if !display_ok {
			state.exhausted = true
			return
		}
		append(&notes, display)
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, notes[:], "Pass arguments matching one group member."})
}

// Renders one `\t • type` argument bullet in call order, naming
// named arguments. Typed arguments render canonically; untyped
// constants render their domain name.
@(private="package", require_results)
compose_arg_bullet :: proc(state: ^name_check_state, artifact: Artifact, arg: Call_Argument, description: target.Description) -> (string, bool) {
	side, side_error := classify(artifact, arg.value, description)
	if side_error != .None {
		return "", false
	}
	type_text := domain_name(side)
	if side.type != 0 {
		type_text = target_spelling(artifact, side.type, description)
	}
	head := "\t • "
	middle := ""
	if len(arg.name) > 0 {
		middle = " = "
	}
	need := len(head) + len(arg.name) + len(middle) + len(type_text)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], arg.name)
	at += len(arg.name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], type_text)
	at += len(type_text)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Renders one `\tname :: signature at location` candidate line,
// padding `pad` spaces after the signature for `at` alignment.
@(private="package", require_results)
compose_candidate_line :: proc(state: ^name_check_state, name, signature, location: string, pad: int) -> (string, bool) {
	head := "\t"
	middle := " :: "
	between := " at "
	need := len(head) + len(name) + len(middle) + len(signature) + pad + len(between) + len(location)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], signature)
	at += len(signature)
	for _ in 0..<pad {
		state.text[at] = ' '
		at += 1
	}
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], location)
	at += len(location)
	state.text_used = at
	return string(state.text[at - need:at]), true
}
