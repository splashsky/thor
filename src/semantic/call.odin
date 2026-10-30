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
	// Whether the driver vouches the argument expression is
	// addressable (a variable or a field/index/deref chain over
	// one, with no constants or call results): only addressable
	// arguments earn the address-taking hint on direct
	// mismatches. Group suggestions ignore this bit and follow
	// the conversion rules alone.
	addressable: bool,
	// Invalid-type rendering (such as `^invalid type`) for
	// arguments the driver evaluated to a type instead of a
	// value: these skip conversion and report the assign-a-type
	// shape. Empty for valid arguments.
	invalid_text: string,
	// Whether the argument is the `nil` literal, which carries
	// no operand: it converts toward nilable goals and takes
	// the close shape otherwise, matching declaration sites.
	is_nil: bool,
	// A bare compound literal awaits contextual checking by each group member.
	is_composite: bool,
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
		// Overflow collapses the call to an undetermined single
		// value; every other failure (binding or conversion)
		// keeps the declared result type so outer positions
		// still check against it.
		if outcome.overflowed {
			return {}, drained(&state)
		}
		return Operand{type = proc_result_type(artifact, info)}, drained(&state)
	}
	return Operand{type = proc_result_type(artifact, info)}, drained(&state)
}

// Reports one call against a callee whose type is not a procedure:
// names the callee and renders its type the way member diagnostics
// do, so untyped constants keep their domain (`untyped integer`)
// while values keep their nominal or structural spelling (`Color`,
// `^int`). Construction failures return Errors; language
// violations report SEM015 into caller buffers.
@(require_results)
check_call_callee :: proc(artifact: Artifact, name: string, callee: Type_ID, constant: Constant_ID, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	spelling := callee_type_spelling(artifact, callee, constant, description, scratch)
	emit_not_procedure(&state, span, name, spelling)
	return drained(&state)
}

// Renders one non-procedure callee's type: a typeless constant
// answers its domain, anything else its member spelling, with the
// operand-type fallback where nothing renders. A constant carrying
// its own type is already annotated, so only typeless constants
// take the domain shape. Scratch-owned, living as long as the
// caller's diagnostics.
@(private="package", require_results)
callee_type_spelling :: proc(artifact: Artifact, callee: Type_ID, constant: Constant_ID, description: target.Description, scratch: mem.Allocator) -> string {
	if constant != 0 {
		if data, data_error := artifact_data(artifact); data_error == .None {
			if u64(constant) <= u64(len(data.constants)) {
				info := data.constants[int(constant) - 1]
				if info.type == 0 {
					switch info.kind {
					case .Integer:
						return "untyped integer"
					case .Rational, .Float_Bits:
						return "untyped float"
					case .Boolean:
						return "untyped bool"
					case .String:
						return "untyped string"
					case .Empty, .Array, .Nil:
					}
				}
			}
		}
	}
	if rendered, rendered_ok := render_member_type(artifact, callee, description, scratch); rendered_ok {
		return rendered
	}
	if rendered, rendered_ok := render_deref_type(artifact, callee, description, scratch); rendered_ok {
		return rendered
	}
	return "the operand type"
}

@(private="package")
emit_not_procedure :: proc(state: ^name_check_state, span: source.Span, name, spelling: string) {
	message, message_ok := compose_not_procedure(state, name, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Call a procedure or procedure group instead."})
}

@(private="package", require_results)
compose_not_procedure :: proc(state: ^name_check_state, name, spelling: string) -> (string, bool) {
	before := "Cannot call a non-procedure: '"
	middle := "' of type '"
	after := "'"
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

// Fills one procedure type's parameter types in symbol order for
// drivers rendering signatures. Overfull buffers and untyped
// members fail; non-procedure types fail.
@(require_results)
proc_param_types :: proc(artifact: Artifact, callee: Type_ID, out: []Type_ID) -> (int, Error) {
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
		if symbol.scope != info.params {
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

// Looks up a named parameter only in the procedure's parameter scope.
@(require_results)
proc_named_param_type :: proc(artifact: Artifact, callee: Type_ID, name: string) -> (Type_ID, bool, Error) {
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None { return 0, false, canonical_error }
	info, info_error := type_info(artifact, canonical)
	if info_error != .None { return 0, false, info_error }
	if info.kind != .Proc { return 0, false, .Invalid_Kind }
	data, data_error := artifact_data(artifact)
	if data_error != .None { return 0, false, data_error }
	if len(name) == 0 || name == "_" { return 0, false, .None }
	for symbol in data.symbols {
		if symbol.scope != info.params || member_name(data, symbol) != name { continue }
		if symbol.type == 0 { return 0, false, .Dangling_Reference }
		return symbol.type, true, .None
	}
	return 0, false, .None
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

// Driver-triaged generic outcome for one group member: concrete
// members trial here, while generics arrive classified by the
// driver's silent inference (clean winners, failed rechecks, or
// blocked skips) with a zero procedure type.
Group_Generic :: enum u8 {
	Concrete,
	Clean,
	Failed,
	Blocked,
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
	generic:   Group_Generic,
	// For each argument, whether its contextual literal checked cleanly.
	composite_fits: []bool,
}

// Calls a procedure group, resolving the unique best overload. A
// single member checks directly with errors surfacing under the group
// name; multiple members trial silently with rollback, eliminate
// binding-blocked candidates, and rank survivors by (hard failures,
// close failures, score). Single values splat toward fixed array
// goals with the element rules, scoring past the element
// conversion. Concrete members trial here; driver-triaged generics
// arrive classified (clean, failed, or blocked) with a zero
// procedure type and never trial. A clean concrete winner beats
// everything; without one, a clean generic wins; without either,
// failed generics cancel concrete surfacing (a lone concrete
// failure surfaces only with no failed generic), and several hard
// failures never surface. Zero survivors and hard-tied survivors
// fail with the no-match diagnostic listing the display-filtered
// members, clean-tied survivors fail with the ambiguous diagnostic
// listing the tie, and a unique lone survivor rechecks with errors
// surfacing unless fully clean.
// No supplied members report the no-match head with the argument
// lines but no suggestions, since there is nothing to suggest.
// The winner answers the selected member's procedure type so drivers
// can fan out results exactly like a direct call; generic winners
// answer the member index instead with a zero type; paths selecting
// no member answer zero with a negative index. Duplicate signatures
// are a declaration error, so success ties only arise from genuinely
// ambiguous arguments.
// The call span locates member diagnostics; the name span locates
// group diagnostics.
@(require_results)
check_call_group :: proc(artifact: Artifact, name: string, members: []Call_Group_Member, args: []Call_Argument, span, name_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, winner: Type_ID, generic: int, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	has_composite := false
	for arg in args { if arg.is_composite { has_composite = true; break } }
	if has_composite {
		for member in members {
			if member.proc_type != 0 && len(member.composite_fits) != len(args) { return {}, 0, -1, 0, .Invalid_Value }
		}
	}
	if len(members) == 0 {
		emit_no_match_multi(&state, name_span, name, members, args, description, scratch, artifact)
		return {}, 0, -1, drained(&state)
	}
	if len(members) == 1 {
		info, info_error := type_info(artifact, members[0].proc_type)
		if info_error != .None {
			return {}, members[0].proc_type, -1, state.diagnostics, info_error
		}
		if info.kind != .Proc {
			return {}, members[0].proc_type, -1, state.diagnostics, .Invalid_Symbol
		}
		outcome := match_call_arguments(artifact, info, name, args, span, members[0].params, description, scratch, &state, members[0].composite_fits)
		if outcome.blocked != 0 || outcome.hard != 0 || outcome.close != 0 {
			if !outcome.overflowed {
				return Operand{type = proc_result_type(artifact, info)}, members[0].proc_type, -1, drained(&state)
			}
			return {}, members[0].proc_type, -1, drained(&state)
		}
		return Operand{type = proc_result_type(artifact, info)}, members[0].proc_type, -1, drained(&state)
	}
	trials := make([]Match_Result, len(members), scratch)
	if trials == nil {
		return {}, 0, -1, state.diagnostics, .Allocation_Failed
	}
	defer delete(trials, scratch)
	for member, i in members {
		if member.proc_type == 0 {
			trials[i] = Match_Result{blocked = 1}
			continue
		}
		info, info_error := type_info(artifact, member.proc_type)
		if info_error != .None {
			return {}, 0, -1, state.diagnostics, info_error
		}
		if info.kind != .Proc {
			return {}, 0, -1, state.diagnostics, .Invalid_Symbol
		}
		trials[i] = trial_call_arguments(artifact, info, name, args, span, description, scratch, &state, member.composite_fits)
	}
	generic_clean := -1
	generic_failed := 0
	generic_recheck := -1
	for member, i in members {
		#partial switch member.generic {
		case .Clean:
			if generic_clean < 0 {
				generic_clean = i
			}
		case .Failed:
			generic_failed += 1
			if generic_recheck < 0 {
				generic_recheck = i
			}
		}
	}
	alive := make([dynamic]int, 0, len(members), scratch)
	defer delete(alive)
	for outcome, i in trials {
		if outcome.blocked == 0 {
			append(&alive, i)
		}
	}
	if len(alive) == 0 {
		if generic_clean >= 0 {
			return {}, 0, generic_clean, drained(&state)
		}
		if generic_failed == 1 {
			return {}, 0, generic_recheck, drained(&state)
		}
		emit_no_match_multi(&state, name_span, name, members, args, description, scratch, artifact)
		return {}, 0, -1, drained(&state)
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
			return {}, 0, -1, drained(&state)
		}
		emit_ambiguous(&state, name_span, name, members, trials, best, args, description, scratch, artifact)
		return {}, 0, -1, drained(&state)
	}
	if trials[best].close == 0 && trials[best].hard == 0 {
		winner_info, winner_error := type_info(artifact, members[best].proc_type)
		if winner_error != .None {
			return {}, 0, -1, state.diagnostics, winner_error
		}
		return Operand{type = proc_result_type(artifact, winner_info)}, members[best].proc_type, -1, drained(&state)
	}
	if generic_clean >= 0 {
		return {}, 0, generic_clean, drained(&state)
	}
	hard_failers := 0
	for i in alive {
		if trials[i].hard != 0 {
			hard_failers += 1
		}
	}
	if generic_failed > 0 || hard_failers >= 2 {
		emit_no_match_multi(&state, name_span, name, members, args, description, scratch, artifact)
		return {}, 0, -1, drained(&state)
	}
	winner_info, winner_error := type_info(artifact, members[best].proc_type)
	if winner_error != .None {
		return {}, 0, -1, state.diagnostics, winner_error
	}
	_ = match_call_arguments(artifact, winner_info, name, args, span, members[best].params, description, scratch, &state, members[best].composite_fits)
	return {}, members[best].proc_type, -1, drained(&state)
}

// Orders trial outcomes by hard failures, contextual literal failures,
// close failures, then the ordinary conversion score.
@(private="package", require_results)
compare_trials :: proc "contextless" (a, b: Match_Result) -> int {
	if a.hard != b.hard {
		return -1 if a.hard < b.hard else 1
	}
	if a.composite_failed != b.composite_failed {
		return -1 if a.composite_failed < b.composite_failed else 1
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
// (hard, contextual failures, close, score).
Match_Result :: struct {
	composite_failed: int,
	score:   int,
	close:   int,
	hard:    int,
	blocked: int,
	// Too many positional arguments fired: the call collapses
	// to an undetermined single value, while other binding
	// failures (missing, unknown, duplicate) keep the declared
	// result type like conversion failures.
	overflowed: bool,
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
match_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, param_spellings: []string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, composite_fits: []bool = nil) -> Match_Result {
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
				outcome.overflowed = true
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
			param_spelling := param_type_spelling(artifact, data, params[i], description, scratch)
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
		if args[bound[i]].is_composite {
			if bound[i] >= len(composite_fits) { outcome.blocked += 1; continue }
			if !composite_fits[bound[i]] { outcome.composite_failed += 1 }
			continue
		}
		if len(args[bound[i]].invalid_text) > 0 {
			emit_invalid_type_arg(state, args[bound[i]].span, args[bound[i]].invalid_text)
			outcome.hard += 1
			note_sibling_failure(&siblings, args[bound[i]].span, bound[i])
			continue
		}
		if args[bound[i]].poisoned {
			note_sibling_failure(&siblings, args[bound[i]].span, bound[i])
			continue
		}
		argument: Side
		if args[bound[i]].is_nil {
			argument = Side{class = .Untyped_Nil, text = args[bound[i]].spelling, has_text = len(args[bound[i]].spelling) > 0}
		} else {
			classified, argument_error := classify(artifact, args[bound[i]].value, description)
			if argument_error != .None {
				return Match_Result{blocked = 1}
			}
			argument = classified
		}
		goal_spelling := ""
		if i < len(param_spellings) {
			goal_spelling = param_spellings[i]
		}
		parameter := data.symbols[int(params[i]) - 1]
		points, argument_match := check_call_argument(artifact, data, parameter.type, argument, args[bound[i]].span, args[bound[i]].spelling, args[bound[i]].folded, goal_spelling, args[bound[i]].addressable, parameter.any_int, description, scratch, state)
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
trial_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, composite_fits: []bool = nil) -> Match_Result {
	saved_diagnostics := state.diagnostics
	saved_labels := state.labels_used
	saved_text := state.text_used
	saved_exhausted := state.exhausted
	outcome := match_call_arguments(artifact, info, name, args, span, nil, description, scratch, state, composite_fits)
	if outcome.blocked != 0 || outcome.close != 0 || outcome.hard != 0 {
		state.diagnostics = saved_diagnostics
		state.labels_used = saved_labels
		state.text_used = saved_text
		state.exhausted = saved_exhausted
	}
	return outcome
}

// Classifies one failed direct call without emitting: answers
// whether the failure overflowed (too many positionals) and
// whether it had binding failures (overflow, missing, unknown,
// or duplicate). The driver uses this on failures with no kept
// result type (void procedures and overflows) to tell undetermined
// overflows apart from void calls that keep their call shape.
@(require_results)
check_call_trial :: proc(artifact: Artifact, callee: Type_ID, name: string, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (overflowed, binding_failed: bool, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None {
		return false, false, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return false, false, info_error
	}
	if info.kind != .Proc {
		return false, false, .None
	}
	outcome := trial_call_arguments(artifact, info, name, args, span, description, scratch, &state)
	return outcome.overflowed, outcome.blocked != 0, .None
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
// next, and cross-domain conversion last. `any` goals take every
// value unless the caller passes strictness for operator shapes
// that keep their own diagnostics (compound assignment, union
// variant trials). Type 0 (a stubbed
// unresolvable signature) never fits: every argument reports the
// plain mismatch shape, whose goal spelling renders `invalid type`.
@(private="package", require_results)
convert_argument :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, argument: Side, description: target.Description, scratch: mem.Allocator, strict_any := false) -> (Conversion, Error) {
	if goal == 0 {
		return Conversion{kind = .Assign}, .None
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return {}, canonical_error
	}
	pinfo, pinfo_error := type_info(artifact, canonical)
	if pinfo_error != .None {
		return {}, pinfo_error
	}
	// `any` goals take every value: typed sides conclude while
	// untyped constants fit, so declarations, assignments, calls,
	// returns, defaults, and composites all accept. Compound
	// assignment passes strictness to keep its operator shapes;
	// comparisons keep their own incomparable and conversion
	// shapes.
	if pinfo.kind == .Any && !strict_any {
		return Conversion{kind = .Fits}, .None
	}
	if pinfo.kind == .Distinct && (argument.type == 0 || argument.boolean_result) {
		base, base_ok := unwrap_distinct(artifact, canonical)
		if !base_ok {
			return {}, .Invalid_Type
		}
		return convert_argument(artifact, data, base, argument, description, scratch, strict_any)
	}
	if pinfo.kind == .Union {
		return convert_union_argument(artifact, data, canonical, argument, description, scratch)
	}
	if pinfo.kind == .Array && pinfo.elem_a != 0 {
		return convert_splat_argument(artifact, data, canonical, pinfo.elem_a, argument, description, scratch)
	}
	if pinfo.kind == .Raw_Pointer && argument.type != 0 {
		base, base_ok := unwrap_distinct(artifact, argument.type)
		if !base_ok { return {}, .Invalid_Type }
		argument_info, argument_error := type_info(artifact, base)
		if argument_error != .None { return {}, argument_error }
		if argument_info.kind == .Pointer || argument_info.kind == .Multi_Pointer || argument_info.kind == .Raw_Pointer {
			return Conversion{kind = .Fits}, .None
		}
	}
	if argument.boolean_result {
		if pinfo.kind == .Boolean {
			return Conversion{kind = .Fits}, .None
		}
		if is_integer_goal(artifact, goal) {
			return Conversion{kind = .Close, value = argument.text, source = "untyped bool"}, .None
		}
		return Conversion{kind = .Convert, value = argument.text, source = "untyped bool"}, .None
	}
	if argument.type != 0 {
		// Matrix goals take structurally equal matrices through
		// distinct wrappers; identical anonymous structs take
		// each other structurally while every other typed
		// pairing keeps nominal equality.
		if matrix_shapes_equal(artifact, canonical, argument.type) {
			return Conversion{kind = .Fits}, .None
		}
		if anon_structs_equal(artifact, canonical, argument.type, scratch) {
			return Conversion{kind = .Fits}, .None
		}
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
		case .Matrix:
			if _, _, elem, ok := matrix_shape(artifact, goal); ok && matrix_scalar_fits(artifact, elem, argument, description, scratch) {
				return Conversion{kind = .Fits}, .None
			}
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
		case .Matrix:
			if _, _, elem, ok := matrix_shape(artifact, goal); ok && matrix_scalar_fits(artifact, elem, argument, description, scratch) {
				return Conversion{kind = .Fits}, .None
			}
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

// Converts one value toward a fixed array by filling every element
// from the single value. Typed values must equal the array or its
// element type; untyped constants convert toward the element with
// the ordinary rules, so representability still fails. Splat fits
// score past the element conversion, so exact matches win. Only
// fixed arrays splat: slices, maps, and other composites keep
// their own failures, and the caller reports against the array
// goal.
@(private="package", require_results)
convert_splat_argument :: proc(artifact: Artifact, data: ^Artifact_Data, goal, elem: Type_ID, argument: Side, description: target.Description, scratch: mem.Allocator) -> (Conversion, Error) {
	if argument.type != 0 {
		whole, whole_error := types_equal(artifact, argument.type, goal)
		if whole_error != .None {
			return {}, whole_error
		}
		if whole {
			return Conversion{kind = .Fits}, .None
		}
		equal, equal_error := types_equal(artifact, argument.type, elem)
		if equal_error != .None {
			return {}, equal_error
		}
		if equal {
			return Conversion{kind = .Fits, score = 2}, .None
		}
		return Conversion{kind = .Assign}, .None
	}
	conversion, conversion_error := convert_argument(artifact, data, elem, argument, description, scratch)
	if conversion_error != .None {
		return {}, conversion_error
	}
	// Fractional values never splat: truncation toward an element
	// reports the plain conversion failure against the array goal.
	if conversion.kind == .Truncates {
		return Conversion{kind = .Convert, value = argument.text, source = domain_name(argument)}, .None
	}
	if conversion.kind == .Fits {
		conversion.score += 2
	}
	return conversion, .None
}

// Whether a canonical goal type accepts `nil` as a value: pointers,
// procedures, maps, slices, and enums (where `nil` is the zero
// value), plus `any`, `cstring`, and `typeid`, whose zero value
// is `nil` per the reference. Unions accept `nil` through their
// own conversion; every other goal reports the legacy conversion
// shape. Distinct bindings unwrap to their base.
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
	case .Pointer, .Multi_Pointer, .Proc, .Map, .Slice, .Enum, .Bit_Set, .Any, .CString, .Typeid, .Raw_Pointer:
		return true
	case .Union:
		data, data_error := artifact_data(artifact)
		if data_error != .None { return false }
		policy, found := find_policy(data, unwrapped)
		return !found || policy.nil_policy != .No_Nil
	}
	return false
}

// Whether a call conversion goal reports the legacy shape instead
// of `got` or numeric: enums plus the composite goals the reference
// names without a folded value (fixed arrays, slices, structs, and
// pointers). Maps and every other goal keep their own shapes.
@(private="package", require_results)
goal_is_legacy_shape :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return false
	}
	#partial switch info.kind {
	case .Enum, .Array, .Slice, .Struct, .Pointer, .Multi_Pointer:
		return true
	}
	return false
}

// Diagnostic spelling of a call goal: the driver spelling when the
// driver knows one, reference spellings for the composite and enum
// goals the builtin printer cannot name, and the builtin printer
// otherwise. Unrenderable goals keep the operand type. Type 0
// (a stubbed unresolvable signature) spells `invalid type`,
// matching the reference compiler's goal rendering.
@(private="package", require_results)
call_goal_spelling :: proc(spelling: string, artifact: Artifact, goal: Type_ID, description: target.Description, scratch: mem.Allocator) -> string {
	if len(spelling) > 0 {
		return spelling
	}
	if goal == 0 {
		return "invalid type"
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return target_spelling(artifact, goal, description)
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return target_spelling(artifact, goal, description)
	}
	#partial switch info.kind {
	case .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Struct, .Union, .Enum, .Distinct:
		rendered, rendered_ok := render_member_type(artifact, canonical, description, scratch)
		if rendered_ok {
			return rendered
		}
	}
	return target_spelling(artifact, goal, description)
}

// Suggests an explicit cast when a typed-assign failure only fails
// on distinctness: both sides unwrap to the same type. Returns the
// note text, or empty when no cast applies. Composed into the
// caller's message state.
@(private="package", require_results)
// Suggests taking an addressable argument's address when the goal
// is a pointer to exactly the argument's type, spelling ``&`` plus
// the argument text. Constants, call results, and compound
// expressions never hint (the driver only vouches variables and
// field/index/deref chains), nor do untyped values, which take the
// conversion shapes instead. Anything inapplicable answers empty
// without failing; only text exhaustion fails.
pointer_hint_note :: proc(artifact: Artifact, goal: Type_ID, argument: Side, spelling: string, addressable: bool, state: ^name_check_state) -> (string, bool) {
	if !addressable || argument.type == 0 || argument.constant != 0 {
		return "", true
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return "", true
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Pointer {
		return "", true
	}
	equal, equal_error := types_equal(artifact, argument.type, info.elem_a)
	if equal_error != .None || !equal {
		return "", true
	}
	return compose_message(state, "\tSuggestion: Did you mean `&", spelling, "`")
}

// Suggests stripping one leading `&` (or appending `^`) when a
// pointer-typed argument misses a non-pointer goal naming exactly
// its pointee: `&v` against `int` becomes `v`, while a
// parenthesized `(&v)` becomes `(&v)^`. Goals the pointee cannot
// name stay silent, as do constants and untyped arguments, which
// take the conversion shapes instead. Anything inapplicable
// answers empty without failing; only text exhaustion fails.
@(private="package", require_results)
pointer_strip_note :: proc(artifact: Artifact, goal: Type_ID, argument: Side, spelling: string, state: ^name_check_state) -> (string, bool) {
	if len(spelling) == 0 || argument.type == 0 || argument.constant != 0 {
		return "", true
	}
	canonical, canonical_error := type_identity(artifact, argument.type)
	if canonical_error != .None {
		return "", true
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Pointer || info.elem_a == 0 {
		return "", true
	}
	equal, equal_error := types_equal(artifact, info.elem_a, goal)
	if equal_error != .None || !equal {
		return "", true
	}
	if spelling[0] == '&' {
		return compose_message(state, "\tSuggestion: Did you mean `", spelling[1:], "`")
	}
	return compose_message(state, "\tSuggestion: Did you mean `", spelling, "^`")
}

assign_cast_note :: proc(artifact: Artifact, goal, source: Type_ID, state: ^name_check_state, goal_spelling: string) -> (string, bool) {
	unwrapped_goal, goal_ok := unwrap_distinct(artifact, goal)
	unwrapped_source, source_ok := unwrap_distinct(artifact, source)
	if !goal_ok || !source_ok {
		return "", true
	}
	equal, equal_error := types_equal(artifact, unwrapped_goal, unwrapped_source)
	if equal_error != .None || !equal {
		// Same-shape structs suggest a direct cast even when
		// their identities differ; field order matters and
		// anything else stays head-only.
		if equal_error != .None || !struct_shapes_equal(artifact, unwrapped_goal, unwrapped_source, 0) {
			return "", true
		}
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
		if goal_is_nilable(artifact, canonical) { return Conversion{kind = .Fits}, .None }
		return Conversion{kind = .Close, value = argument.text, source = "untyped nil"}, .None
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
	// Union variants never take untyped values into `any`: the
	// reference reports the untyped-head conversion shape instead
	// of fitting, so trials stay strict here while every other
	// position takes the lenient rule.
	for variant, i in variants {
		trial, trial_error := convert_argument(artifact, data, variant, argument, description, scratch, true)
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

// Checks one conversion-call value against a union goal with
// declaration-style diagnostics: unique fits and nil conclude
// with the goal type while ambiguous, close, and rejected shapes
// report at the value span with the caller's goal spelling. Typed
// mismatches and other non-union outcomes stay unhandled so the
// caller keeps its cast path; only fits and union Convert shapes
// set handled. Empty operands route as untyped nil, mirroring the
// loop header, since the driver answers `nil` without a type.
@(require_results)
check_union_convert :: proc(artifact: Artifact, goal: Type_ID, goal_spelling: string, operand: Operand, spelling: string, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, handled: bool, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return Operand{}, state.diagnostics, false, data_error
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None || canonical == 0 {
		return Operand{}, state.diagnostics, false, canonical_error
	}
	side: Side
	if operand.type == 0 && operand.constant == 0 {
		side = Side{class = .Untyped_Nil}
	} else {
		classified, side_error := classify(artifact, operand, description)
		if side_error != .None {
			return Operand{}, state.diagnostics, false, side_error
		}
		side = classified
	}
	conversion, conversion_error := convert_argument(artifact, data, canonical, side, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return Operand{}, state.diagnostics, false, conversion_error
	}
	if conversion.kind == .Fits {
		found, drain_error := drained(&state)
		return Operand{type = goal}, found, true, drain_error
	}
	if conversion.kind != .Convert {
		return Operand{}, state.diagnostics, false, .None
	}
	if conversion.close_variant != 0 {
		close_spelling := target_spelling(artifact, conversion.close_variant, description)
		close_notes, close_notes_ok := compose_enum_suggest_notes(&state, artifact, conversion.close_variant, side.class == .Untyped_String, scratch)
		if !close_notes_ok {
			state.exhausted = true
			found, drain_error := drained(&state)
			return Operand{}, found, true, drain_error
		}
		emit_declare_enum(&state, span, spelling, close_spelling, conversion.source, close_notes)
		found, drain_error := drained(&state)
		return Operand{}, found, true, drain_error
	}
	if conversion.list_variants == nil {
		return Operand{}, state.diagnostics, false, .None
	}
	emit_declare_union(&state, span, spelling, goal_spelling, conversion.source, conversion.list_variants, conversion.list_ambiguous, artifact, description, scratch)
	found, drain_error := drained(&state)
	return Operand{}, found, true, drain_error
}

// Converts one bound argument toward its parameter type for the
// score, reporting SEM015 on failure. Untyped failures take the
// `got` shape, integer overflow the numeric shape with the violated
// bound, untyped bools toward integer goals and enum goals the legacy
// shape, and typed mismatches the procedure-argument tail. A typed
// non-constant addressable argument against a pointer goal naming
// exactly its type hints at taking the address instead of casting.
@(private="package", require_results)
check_call_argument :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, argument: Side, span: source.Span, spelling, folded, goal_spelling: string, addressable, any_int: bool, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (int, Arg_Match) {
	conversion, conversion_error := convert_argument(artifact, data, goal, argument, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return 0, .Fails
	}
	if any_int && conversion.kind == .Assign && is_integer_goal(artifact, goal) && argument.type != 0 {
		integer_argument, type_error := is_any_int_parameter_type(artifact, argument.type)
		if type_error != .None { return 0, .Fails }
		if integer_argument { return 1, .Fits }
	}
	rendered := call_goal_spelling(goal_spelling, artifact, goal, description, scratch)
	if argument.class == .Untyped_Nil && conversion.kind == .Close {
		rendered = assign_goal_spelling(artifact, goal, goal_spelling, description, scratch)
	}
	if argument.boolean_result && (conversion.kind == .Convert || conversion.kind == .Close) && conversion.list_variants == nil {
		emit_boolean_result_conversion(state, span, spelling, rendered, argument, is_integer_goal(artifact, goal), "SEM015", "Convert the argument to the parameter type explicitly.")
		if conversion.kind == .Close { return 0, .Close }
		return 0, .Fails
	}
	switch conversion.kind {
	case .Fits:
		return conversion.score, .Fits
	case .Truncates:
		emit_truncated_arg(state, span, spelling, rendered, conversion.shown)
		return 0, .Fails
	case .Convert:
		if goal_is_legacy_shape(artifact, goal) {
			notes, notes_ok := compose_enum_suggest_notes(state, artifact, goal, argument.class == .Untyped_String, scratch)
			if !notes_ok {
				state.exhausted = true
				return 0, .Fails
			}
			emit_enum_arg(state, span, spelling, rendered, conversion.source, notes)
			return 0, .Fails
		}
		if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && argument.class == .Untyped_Int {
			emit_numeric_arg(state, span, spelling, folded, rendered, signed, bits, scratch)
			return 0, .Fails
		}
		emit_convert_arg(state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling), untyped_zero_boolean_goal(artifact, goal, argument))
		return 0, .Fails
	case .Close:
		if argument.class == .Untyped_Bool && argument.text == "false" && is_integer_goal(artifact, goal) {
			message, message_ok := compose_convert(state, spelling, rendered, conversion.source)
			if !message_ok { state.exhausted = true; return 0, .Fails }
			message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")
			if !message_ok { state.exhausted = true; return 0, .Fails }
			append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Convert the argument to the parameter type explicitly."})
			return 0, .Close
		}
		close_notes, close_notes_ok := compose_enum_suggest_notes(state, artifact, goal, argument.class == .Untyped_String, scratch)
		if !close_notes_ok {
			state.exhausted = true
			return 0, .Fails
		}
		emit_enum_arg(state, span, spelling, rendered, conversion.source, close_notes)
		return 0, .Close
	case .Assign:
		note, note_ok := pointer_hint_note(artifact, goal, argument, spelling, addressable, state)
		if note_ok && len(note) == 0 {
			note, note_ok = pointer_strip_note(artifact, goal, argument, spelling, state)
		}
		if note_ok && len(note) == 0 {
			note, note_ok = assign_cast_note(artifact, goal, argument.type, state, rendered)
		}
		if !note_ok {
			state.exhausted = true
			return 0, .Fails
		}
		emit_assign_arg(state, span, spelling, assign_source_name(artifact, argument, description, scratch), rendered, note, scratch)
		return 0, .Fails
	}
	return 0, .Fails
}

// Reports one invalid-type argument: the driver evaluated a type
// where a value belongs, so conversion never runs.
@(private="package")
emit_invalid_type_arg :: proc(state: ^name_check_state, span: source.Span, rendered: string) {
	message, message_ok := compose_message(state, "Cannot assign '", rendered, "', a type, to a procedure argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Use a value instead of a type."})
}

// Diagnostic spelling of a parameter type.
@(private="package", require_results)
param_type_spelling :: proc(artifact: Artifact, data: ^Artifact_Data, param: Symbol_ID, description: target.Description, scratch: mem.Allocator) -> string {
	type := data.symbols[int(param) - 1].type
	canonical, identity_error := type_identity(artifact, type)
	if identity_error == .None {
		if nominal, ok := render_member_nominal(artifact, canonical, scratch); ok {return nominal}
	}
	if info, err := type_info(artifact, canonical); identity_error == .None && err == .None && info.kind == .Array {
		if leaf, leaf_ok := array_leaf_type(artifact, type); leaf_ok {
			if kind, kind_ok := canonical_type_kind(artifact, leaf); kind_ok {
				#partial switch kind {
				case .Integer, .Boolean, .Float, .String, .Union:
					if rendered, ok := array_ordered_name(artifact, type, description, scratch, 0); ok {return rendered}
				}
			}
		}
	}
	if info, err := type_info(artifact, canonical); identity_error == .None && err == .None && (info.kind == .Pointer || info.kind == .Multi_Pointer) {
		current := canonical
		for _ in 0..=8 {
			pointer_info, pointer_error := type_info(artifact, current)
			if pointer_error != .None {break}
			if pointer_info.kind != .Pointer && pointer_info.kind != .Multi_Pointer {
				#partial switch pointer_info.kind {
				case .Integer, .Boolean, .Float, .String, .Raw_Pointer, .CString, .Typeid, .Any, .Distinct, .Enum:
					if rendered, ok := assert_nominal_chain(artifact, canonical, description, scratch); ok {return rendered}
				case .Struct, .Union:
					if _, named := render_member_nominal(artifact, current, scratch); named {
						if rendered, ok := assert_nominal_chain(artifact, canonical, description, scratch); ok {return rendered}
					}
				}
				break
			}
			current, identity_error = type_identity(artifact, pointer_info.elem_a)
			if identity_error != .None {break}
		}
	}
	if info, err := type_info(artifact, canonical); identity_error == .None && err == .None {
		if info.kind == .Slice && missing_simple_type(artifact, info.elem_a) {
			if rendered, ok := render_member_type(artifact, canonical, description, scratch); ok {return rendered}
		}
		if info.kind == .Map && missing_simple_type(artifact, info.elem_a) && missing_simple_type(artifact, info.elem_b) {
			if rendered, ok := render_member_type(artifact, canonical, description, scratch); ok {return rendered}
		}
	}
	return target_spelling(artifact, type, description)
}

@(private="package", require_results)
missing_simple_type :: proc(artifact: Artifact, type: Type_ID) -> bool {
	kind, ok := canonical_type_kind(artifact, type)
	if !ok {return false}
	return kind == .Integer || kind == .Boolean || kind == .Float || kind == .String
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
emit_enum_arg :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string, notes: []string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, notes, "Convert the argument to the parameter type explicitly."})
}

@(private="package")
emit_convert_arg :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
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

// Reports one positional argument following a named one at the
// offending argument span. Callers skip every other argument
// finding once this fires, matching the reference.
@(require_results)
check_positional_after_named :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Place positional arguments before named ones."})
	return drained(&state)
}

@(private="package")
emit_assign_arg :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string, note: string, scratch: mem.Allocator) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in a procedure argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if len(note) > 0 {
		owned, own_ok := own_note(note, scratch)
		if !own_ok {
			state.exhausted = true
			return
		}
		notes = owned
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
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, head, nil, notes, "Pass a value the parameter type can represent."})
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
		bullet, bullet_ok := compose_arg_bullet(state, artifact, arg, description, scratch)
		if !bullet_ok {
			state.exhausted = true
			return
		}
		if len(bullet) > 0 {
			append(&notes, bullet)
		}
	}
	for member, i in members {
		if compare_trials(trials[i], trials[best]) != 0 {
			continue
		}
		display, display_ok := compose_candidate_line(state, member.name, member.signature, member.location, 0, 0)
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
// `at`-aligned candidate line per member in declaration order. When
// some member would take a positional argument's address, the head
// names that mismatched argument at its span and a suggestion block
// replaces the given-types list ahead of the candidates.
@(private="package")
emit_no_match_multi :: proc(state: ^name_check_state, span: source.Span, name: string, members: []Call_Group_Member, args: []Call_Argument, description: target.Description, scratch: mem.Allocator, artifact: Artifact) {
	suggest_at := group_pointer_suggestion(artifact, members, args, description, scratch)
	at_span := span
	message := ""
	message_ok := false
	if suggest_at < 0 {
		message, message_ok = compose_message(state, "No procedures or ambiguous call for procedure group '", name, "' that match with the given arguments")
	} else {
		number: [8]u8
		n := suggest_at + 1
		end := len(number)
		for n > 0 {
			end -= 1
			number[end] = u8(n % 10) + '0'
			n /= 10
		}
		head, head_ok := compose_message(state, "mismatched argument #", string(number[end:]), " in call to '")
		message_ok = head_ok
		if head_ok {
			message, message_ok = compose_message(state, head, name, "'")
		}
		at_span = args[suggest_at].span
	}
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([dynamic]string, 0, 3 + len(args) + len(members), scratch)
	if suggest_at >= 0 {
		suggestion, suggestion_ok := compose_message(state, "\tSuggestion:", "", "")
		call_line, call_ok := compose_pointer_suggestion(name, args, suggest_at, scratch)
		if !suggestion_ok || !call_ok {
			state.exhausted = true
			return
		}
		append(&notes, suggestion)
		append(&notes, call_line)
	} else if len(args) == 0 {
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
			bullet, bullet_ok := compose_arg_bullet(state, artifact, arg, description, scratch)
			if !bullet_ok {
				state.exhausted = true
				return
			}
			if len(bullet) > 0 {
				append(&notes, bullet)
			}
		}
	}
	shown, shown_error := filter_display_members(artifact, members, args, description, scratch)
	if shown_error != .None {
		state.exhausted = true
		return
	}
	if len(shown) > 0 {
		suggest, suggest_ok := compose_message(state, "Did you mean one of the following overloads?", "", "")
		if !suggest_ok {
			state.exhausted = true
			return
		}
		append(&notes, suggest)
	}
	name_width := 0
	sig_width := 0
	for i in shown {
		if len(members[i].qualified) > name_width {
			name_width = len(members[i].qualified)
		}
		if len(members[i].signature) > sig_width {
			sig_width = len(members[i].signature)
		}
	}
	for i in shown {
		display, display_ok := compose_candidate_line(state, members[i].qualified, members[i].signature, members[i].location, name_width - len(members[i].qualified), sig_width - len(members[i].signature))
		if !display_ok {
			state.exhausted = true
			return
		}
		append(&notes, display)
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, at_span, message, nil, notes[:], "Pass arguments matching one group member."})
}

// Answers the argument index whose address some member would
// take, or -1: the first positional slot (by positional order, so
// named arguments never shift it) where a concrete member's
// parameter is a pointer whose element the argument converts to
// exactly. Typed arguments match by identity, untyped constants by
// exact representability through the shared conversion rules, and
// untyped bools toward integer goals count. Anything unreadable,
// unevaluated, named, spelling-free, or past every member's arity
// answers -1 without failing.
@(private="package", require_results)
group_pointer_suggestion :: proc(artifact: Artifact, members: []Call_Group_Member, args: []Call_Argument, description: target.Description, scratch: mem.Allocator) -> int {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return -1
	}
	position := 0
	for arg, index in args {
		if len(arg.name) > 0 {
			continue
		}
		slot := position
		position += 1
		if len(arg.spelling) == 0 {
			continue
		}
		side, side_error := classify(artifact, arg.value, description)
		if side_error != .None {
			continue
		}
		for member in members {
			if member.proc_type == 0 {
				continue
			}
			param, param_error := group_param_at(artifact, member.proc_type, slot)
			if param_error != .None || param == 0 {
				continue
			}
			canonical, canonical_error := type_identity(artifact, param)
			if canonical_error != .None {
				continue
			}
			info, info_error := type_info(artifact, canonical)
			if info_error != .None || info.kind != .Pointer {
				continue
			}
			if pointer_arg_suggestible(artifact, data, info.elem_a, side, description, scratch) {
				return index
			}
		}
	}
	return -1
}

// Whether an argument converts exactly toward a pointed-to element
// type: typed arguments by identity (distinct types never equal
// their base), untyped constants by exact representability through
// the shared conversion rules (untyped bools toward integer goals
// count, fractional floats do not). Anything else answers false.
@(private="package", require_results)
pointer_arg_suggestible :: proc(artifact: Artifact, data: ^Artifact_Data, elem: Type_ID, side: Side, description: target.Description, scratch: mem.Allocator) -> bool {
	if side.type != 0 {
		equal, equal_error := types_equal(artifact, side.type, elem)
		return equal_error == .None && equal
	}
	conversion, conversion_error := convert_argument(artifact, data, elem, side, description, scratch)
	if conversion_error != .None {
		return false
	}
	return conversion.kind == .Fits || conversion.kind == .Close
}

// The parameter type at a positional slot, or 0 past the arity.
// Zero procedure types (driver-triaged generics) answer 0;
// non-procedure types fail. Slots follow declaration order, the
// same order positional binding uses.
@(private="package", require_results)
group_param_at :: proc(artifact: Artifact, proc_type: Type_ID, slot: int) -> (Type_ID, Error) {
	if proc_type == 0 || slot < 0 {
		return 0, .None
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	info, info_error := type_info(artifact, proc_type)
	if info_error != .None {
		return 0, info_error
	}
	if info.kind != .Proc {
		return 0, .Invalid_Kind
	}
	at := 0
	for symbol in data.symbols {
		if symbol.scope == info.params {
			if at == slot {
				return symbol.type, .None
			}
			at += 1
		}
	}
	return 0, .None
}

// Composes the address-taking suggestion line: the group name with
// every argument spelling in order, `&`-prefixed on the target
// slot. Named arguments keep their `name = ` prefix; the target is
// always positional. Scratch-owned like other composed text.
@(private="package", require_results)
compose_pointer_suggestion :: proc(name: string, args: []Call_Argument, target: int, scratch: mem.Allocator) -> (string, bool) {
	need := len("\t\t") + len(name) + len("()") + 1
	for arg in args {
		need += len(arg.spelling) + len(arg.name) + len(" = ") + len(", ")
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "\t\t")
	at += copy(out[at:], name)
	at += copy(out[at:], "(")
	for arg, i in args {
		if i > 0 {
			at += copy(out[at:], ", ")
		}
		if len(arg.name) > 0 {
			at += copy(out[at:], arg.name)
			at += copy(out[at:], " = ")
		} else if i == target {
			at += copy(out[at:], "&")
		}
		at += copy(out[at:], arg.spelling)
	}
	at += copy(out[at:], ")")
	return string(out[:at]), true
}

// Selects the no-match candidate rows: with a typed composite or
// nominal first argument only members whose first parameter is
// identical render, otherwise members whose first parameter could
// take the first argument (scalar, pointer, distinct, and
// polymorphic goals, or members without parameters), falling back
// to every member when the filter empties. Calls without arguments
// list every member. Scratch-owned, living as long as the
// caller's diagnostics.
@(private="package", require_results)
filter_display_members :: proc(artifact: Artifact, members: []Call_Group_Member, args: []Call_Argument, description: target.Description, scratch: mem.Allocator) -> ([]int, Error) {
	shown := make([dynamic]int, 0, len(members), scratch)
	if len(members) > 0 && shown == nil {
		return nil, .Allocation_Failed
	}
	if len(args) == 0 {
		for i in 0..<len(members) {
			append(&shown, i)
		}
		return shown[:], .None
	}
	first, first_error := classify(artifact, args[0].value, description)
	if first_error != .None {
		// Unevaluated arguments hide nothing: list every member
		// rather than failing the whole diagnostic.
		for i in 0..<len(members) {
			append(&shown, i)
		}
		return shown[:], .None
	}
	strict := false
	if first.type != 0 {
		canonical, canonical_error := type_identity(artifact, first.type)
		if canonical_error != .None {
			return nil, canonical_error
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return nil, info_error
		}
		#partial switch info.kind {
		case .Boolean, .Integer, .Float, .String:
		case:
			strict = true
		}
	}
	if strict {
		for member, i in members {
			param, param_error := group_first_param(artifact, member.proc_type)
			if param_error != .None {
				return nil, param_error
			}
			if param == 0 {
				continue
			}
			equal, equal_error := types_equal(artifact, first.type, param)
			if equal_error != .None {
				return nil, equal_error
			}
			if equal {
				append(&shown, i)
			}
		}
		if len(shown) > 0 {
			return shown[:], .None
		}
		if strict {
			for i in 0..<len(members) {
				append(&shown, i)
			}
			return shown[:], .None
		}
	}
	for member, i in members {
		param, param_error := group_first_param(artifact, member.proc_type)
		if param_error != .None {
			return nil, param_error
		}
		if group_param_tryable(artifact, param) {
			append(&shown, i)
		}
	}
	if len(shown) == 0 {
		for i in 0..<len(members) {
			append(&shown, i)
		}
	}
	return shown[:], .None
}

// First parameter type of a procedure type, or 0 when it takes
// none. Zero types (driver-triaged generics) answer 0 so the
// display filter keeps them; non-procedure types fail.
@(private="package", require_results)
group_first_param :: proc(artifact: Artifact, proc_type: Type_ID) -> (Type_ID, Error) {
	if proc_type == 0 {
		return 0, .None
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	info, info_error := type_info(artifact, proc_type)
	if info_error != .None {
		return 0, info_error
	}
	if info.kind != .Proc {
		return 0, .Invalid_Kind
	}
	for symbol in data.symbols {
		if symbol.scope == info.params {
			return symbol.type, .None
		}
	}
	return 0, .None
}

// Whether a first parameter could take an unmatched first
// argument: scalar, pointer, distinct, and polymorphic goals stay
// listed while composite and enum goals drop. Members without
// parameters always stay. Unreadable types fail closed.
@(private="package", require_results)
group_param_tryable :: proc(artifact: Artifact, param: Type_ID) -> bool {
	if param == 0 {
		return true
	}
	canonical, canonical_error := type_identity(artifact, param)
	if canonical_error != .None {
		return false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return false
	}
	#partial switch info.kind {
	case .Boolean, .Integer, .Float, .String, .Pointer, .Multi_Pointer, .Distinct, .Poly:
		return true
	}
	return false
}

// Renders one `\t • type` argument bullet in call order, naming
// named arguments. Typed arguments render canonically; untyped
// constants render their domain name. Unevaluated arguments answer
// empty without failing so callers can skip the bullet instead of
// failing the whole diagnostic.
@(private="package", require_results)
compose_arg_bullet :: proc(state: ^name_check_state, artifact: Artifact, arg: Call_Argument, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	type_text := ""
	if arg.is_nil {
		type_text = "untyped nil"
	} else if arg.is_composite {
		text_ok: bool
		type_text, text_ok = compose_message(state, arg.spelling, " (untyped)", "")
		if !text_ok { return "", false }
	} else {
		side, side_error := classify(artifact, arg.value, description)
		if side_error != .None { return "", true }
		type_text = domain_name(side)
		if side.type != 0 { type_text = call_goal_spelling("", artifact, side.type, description, scratch) }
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
// padding `name_pad` spaces after the name for `::` alignment and
// `pad` spaces after the signature for `at` alignment.
@(private="package", require_results)
compose_candidate_line :: proc(state: ^name_check_state, name, signature, location: string, name_pad, pad: int) -> (string, bool) {
	head := "\t"
	middle := " :: "
	between := " at "
	need := len(head) + len(name) + name_pad + len(middle) + len(signature) + pad + len(between) + len(location)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], name)
	at += len(name)
	for _ in 0..<name_pad {
		state.text[at] = ' '
		at += 1
	}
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
