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
// the span locates the argument itself for diagnostics.
Call_Argument :: struct {
	name:     string,
	span:     source.Span,
	value:    Operand,
	spelling: string,
	folded:   string,
}

// Calls a procedure type with positional and named arguments. Missing
// parameters with defaults score without diagnostics; the first
// missing one without a default fails. Extra positionals fail once,
// and every bound argument converts toward its parameter type.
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
	_, ok := match_call_arguments(artifact, info, name, args, span, param_spellings, description, scratch, &state)
	if !ok {
		return {}, drained(&state)
	}
	return Operand{type = proc_result_type(artifact, info)}, drained(&state)
}

// Calls a procedure group, resolving the unique best overload. A
// single member checks directly with errors surfacing; multiple
// members trial silently with rollback, and zero or tied winners fail
// with the group diagnostic. Duplicate signatures are a declaration
// error, so ties only arise from genuinely ambiguous arguments.
@(require_results)
check_call_group :: proc(artifact: Artifact, group: Symbol_ID, args: []Call_Argument, span: source.Span, param_spellings: []string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, state.diagnostics, data_error
	}
	if group == 0 || u64(group) > u64(len(data.symbols)) {
		return {}, state.diagnostics, .Invalid_Symbol
	}
	if data.symbols[int(group) - 1].kind != .Procedure_Group {
		return {}, state.diagnostics, .Invalid_Symbol
	}
	candidates := make([dynamic]Type_ID, 0, 4, scratch)
	defer delete(candidates)
	if !collect_group_procs(data, group, &candidates, 0) {
		group_name := member_name(data, data.symbols[int(group) - 1])
		emit_no_match(&state, span, group_name)
		return {}, drained(&state)
	}
	group_name := member_name(data, data.symbols[int(group) - 1])
	if len(candidates) == 1 {
		info, info_error := type_info(artifact, candidates[0])
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		_, ok := match_call_arguments(artifact, info, group_name, args, span, param_spellings, description, scratch, &state)
		if !ok {
			return {}, drained(&state)
		}
		return Operand{type = proc_result_type(artifact, info)}, drained(&state)
	}
	best := max(int)
	winner: Type_ID = 0
	tied := false
	for candidate in candidates {
		info, info_error := type_info(artifact, candidate)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		score, matched := trial_call_arguments(artifact, info, group_name, args, span, description, scratch, &state)
		if !matched {
			continue
		}
		if score < best {
			best = score
			winner = candidate
			tied = false
		} else if score == best {
			tied = true
		}
	}
	if winner == 0 || tied {
		emit_no_match(&state, span, group_name)
		return {}, drained(&state)
	}
	winner_info, winner_error := type_info(artifact, winner)
	if winner_error != .None {
		return {}, state.diagnostics, winner_error
	}
	return Operand{type = proc_result_type(artifact, winner_info)}, drained(&state)
}

// Flattens group members to procedure types in declaration order.
// Nested groups recurse with a depth cap; exceeding it fails closed.
@(private="package", require_results)
collect_group_procs :: proc(data: ^Artifact_Data, group: Symbol_ID, candidates: ^[dynamic]Type_ID, depth: int) -> bool {
	if depth > 32 {
		return false
	}
	start := len(candidates)
	for member in data.group_members {
		if member.group != group {
			continue
		}
		symbol := data.symbols[int(member.member) - 1]
		if symbol.kind == .Procedure_Group {
			if !collect_group_procs(data, member.member, candidates, depth + 1) {
				return false
			}
			continue
		}
		if symbol.kind != .Procedure || symbol.type == 0 {
			return false
		}
		append(candidates, symbol.type)
	}
	return len(candidates) > start
}

// Matches arguments against parameters in order: extra positionals
// fail once, unknown and duplicate names fail each, and only the first
// missing parameter without a default fails. Bound arguments convert
// toward their parameter type for the score; any diagnostic fails the
// match. Scores prefer exact types, then same-domain conversion, then
// cross-domain conversion, with defaulted parameters penalized.
@(private="package", require_results)
match_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, param_spellings: []string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (int, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, false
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
	score := 0
	ok := true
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
				ok = false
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
			emit_unknown_param(state, arg.span, arg.name)
			ok = false
			continue
		}
		if bound[target] >= 0 {
			emit_duplicate_param(state, arg.span, arg.name)
			ok = false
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
			score += 1
			continue
		}
		if !missing_reported {
			param_name := member_name(data, data.symbols[int(params[i]) - 1])
			param_spelling := param_type_spelling(artifact, data, params[i], description)
			emit_missing_param(state, span, param_name, param_spelling)
			missing_reported = true
			ok = false
		}
	}
	for i in 0..<len(params) {
		if bound[i] < 0 {
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return 0, false
		}
		goal_spelling := ""
		if i < len(param_spellings) {
			goal_spelling = param_spellings[i]
		}
		points, argument_ok := check_call_argument(artifact, data, params[i], argument, args[bound[i]].span, args[bound[i]].spelling, args[bound[i]].folded, goal_spelling, description, scratch, state)
		score += points
		if !argument_ok {
			ok = false
		}
	}
	return score, ok
}

// Trials one overload with rollback: diagnostics vanish on failure,
// and success never emits, so the winner needs no second pass.
@(private="package", require_results)
trial_call_arguments :: proc(artifact: Artifact, info: Type_Info, name: string, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (int, bool) {
	saved_diagnostics := state.diagnostics
	saved_labels := state.labels_used
	saved_text := state.text_used
	saved_exhausted := state.exhausted
	score, ok := match_call_arguments(artifact, info, name, args, span, nil, description, scratch, state)
	if !ok {
		state.diagnostics = saved_diagnostics
		state.labels_used = saved_labels
		state.text_used = saved_text
		state.exhausted = saved_exhausted
		return 0, false
	}
	return score, true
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
// untyped domain name.
Conversion_Kind :: enum {
	Fits,
	Truncates,
	Convert,
	Assign,
}

Conversion :: struct {
	kind:   Conversion_Kind,
	score:  int,
	shown:  string,
	value:  string,
	source: string,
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
	case .Integer, .Float, .Bool, .Enum, .String, .Bit_Set, .Other, .Invalid:
		return Conversion{kind = .Assign}, .None
	}
	return Conversion{kind = .Assign}, .None
}

// Converts one bound argument toward its parameter type for the
// score, reporting SEM015 on failure. Untyped failures take the
// `got` shape, integer overflow the numeric shape with the violated
// bound, and typed mismatches the procedure-argument tail.
@(private="package", require_results)
check_call_argument :: proc(artifact: Artifact, data: ^Artifact_Data, param: Symbol_ID, argument: Side, span: source.Span, spelling, folded, goal_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (int, bool) {
	goal := data.symbols[int(param) - 1].type
	conversion, conversion_error := convert_argument(artifact, data, goal, argument, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return 0, false
	}
	rendered := type_spelling_or(goal_spelling, artifact, goal, description)
	switch conversion.kind {
	case .Fits:
		return conversion.score, true
	case .Truncates:
		emit_truncated_arg(state, span, spelling, rendered, conversion.shown)
		return 0, false
	case .Convert:
		if goal_is_enum(artifact, goal) {
			emit_enum_arg(state, span, spelling, rendered, conversion.source)
			return 0, false
		}
		if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && argument.class == .Untyped_Int {
			emit_numeric_arg(state, span, spelling, folded, rendered, signed, bits, scratch)
			return 0, false
		}
		emit_convert_arg(state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling))
		return 0, false
	case .Assign:
		emit_assign_arg(state, span, spelling, domain_name(argument), rendered)
		return 0, false
	}
	return 0, false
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
	after := "."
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
	message, message_ok := compose_message(state, "No parameter named '", name, "' for this procedure type.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Rename the argument to a declared parameter."})
}

@(private="package")
emit_duplicate_param :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Duplicate parameter '", name, "' in procedure call.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass the parameter only once."})
}

@(private="package")
emit_assign_arg :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in a procedure argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Convert the argument to the parameter type explicitly."})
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

@(private="package", require_results)
compose_truncated_arg :: proc(state: ^name_check_state, shown, spelling: string) -> (string, bool) {
	before := "'"
	middle := "' truncated to '"
	after := "'."
	need := len(before) + len(shown) + len(middle) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], shown)
	at += len(shown)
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
emit_no_match :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "No procedures or ambiguous call for procedure group '", name, "' that match with the given arguments.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM015", .Error, span, message, nil, nil, "Pass arguments matching one group member."})
}
