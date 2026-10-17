package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Polymorphic procedure checking over driver-declared type variables
// (see polymorphism-checking.md). Type variables live in the type
// table as Poly kinds minted per declaration, so identity is the
// Type_ID and two identically named variables never compare equal.
// The driver owns `$` scopes and syntax: it declares variables,
// renders signatures and where-condition text, and evaluates where
// verdicts with semantic type queries. Semantic checking owns
// variable identity, declaration references, call-site inference,
// substitution, and the diagnostic shapes. Construction failures
// return Errors; language violations report SEM024 into caller
// buffers. Nil operands have no constant model yet, so nil inference
// stays deferred; rune literals arrive as integers and infer `int`.

// One polymorphic parameter: the declared pattern type holding Poly
// variables, an optional specialization pattern binding further
// variables, the driver type spelling, and an optional default.
// Value parameters such as `$N: int` are ordinary slots with concrete
// patterns; only bare variables infer.
Poly_Param :: struct {
	name:             string,
	pattern:          Type_ID,
	spec:             Type_ID,
	spelling:         string,
	spec_spelling:    string,
	has_default:      bool,
	default:          Operand,
	default_span:     source.Span,
	default_spelling: string,
}

// One driver-evaluated where condition in source order. The caller
// string renders the instantiation site as `path(line:col)`.
Poly_Where :: struct {
	spelling:    string,
	span:        source.Span,
	verdict:     Poly_Verdict,
	definitions: []string,
	caller:      string,
}

// Driver verdicts for one where condition: holding conditions stay
// silent, failing ones report definitions, and malformed ones
// report the constant-boolean requirement.
Poly_Verdict :: enum {
	Holds,
	Fails,
	Malformed,
}

// Checks result-type variable references against the declared
// variables collected from the parameter patterns. Every Poly
// variable in the result must be declared; anything else reports
// `Undeclared polymorphic parameter 'T' in return type` at the
// result span, with the previous declaration as a label when the
// driver knows one. Only first-order composites resolve here;
// nested procedures declare their own variables while struct,
// union, and length positions stay outside instantiation.
@(require_results)
check_poly_result :: proc(artifact: Artifact, declared: []Type_ID, result: Type_ID, result_span, prev_span: source.Span, has_prev: bool, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if result == 0 {
		return drained(&state)
	}
	refs := make([dynamic]Type_ID, 0, 4, scratch)
	defer delete(refs)
	if collect_poly_refs(artifact, result, 0, &refs) != .None {
		return state.diagnostics, .Invalid_Type
	}
	for ref in refs {
		known := false
		for known_id in declared {
			if known_id == ref {
				known = true
				break
			}
		}
		if known {
			continue
		}
		name, name_error := poly_name(artifact, ref)
		if name_error != .None {
			return state.diagnostics, name_error
		}
		emit_poly_undeclared(&state, name, result_span, prev_span, has_prev)
	}
	return drained(&state)
}

// Collects Poly variable references under a type in first-order
// composites: aliases, distinct bindings, pointers, slices, arrays,
// and maps. Nested procedures, structs, and unions stay outside
// instantiation and are not descended.
@(private="package", require_results)
collect_poly_refs :: proc(artifact: Artifact, id: Type_ID, depth: int, refs: ^[dynamic]Type_ID) -> Error {
	if depth > 64 {
		return .Dangling_Reference
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Poly:
		append(refs, id)
		return .None
	case .Alias, .Distinct, .Pointer, .Slice:
		return collect_poly_refs(artifact, info.elem_a, depth + 1, refs)
	case .Array:
		return collect_poly_refs(artifact, info.elem_a, depth + 1, refs)
	case .Map:
		if collect_poly_refs(artifact, info.elem_a, depth + 1, refs) != .None {
			return .Dangling_Reference
		}
		return collect_poly_refs(artifact, info.elem_b, depth + 1, refs)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc:
		return .None
	}
	return .None
}

// Substitutes inferred types for variables, rebuilding first-order
// composites around substituted elements. Unlisted and uninferred
// variables keep their identity; structs, unions, procedures, and
// array lengths stay outside instantiation and pass through.
@(private="package", require_results)
substitute_poly :: proc(artifact: Artifact, id: Type_ID, vars, types: []Type_ID, depth: int) -> (Type_ID, Error) {
	if id == 0 {
		return 0, .None
	}
	if depth > 64 {
		return 0, .Dangling_Reference
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if u64(id) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Poly:
		for variable, i in vars {
			if variable == id && i < len(types) && types[i] != 0 {
				return types[i], .None
			}
		}
		return id, .None
	case .Alias:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_alias(artifact, elem)
	case .Distinct:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_distinct(artifact, elem)
	case .Pointer:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_pointer(artifact, elem)
	case .Slice:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_slice(artifact, elem)
	case .Array:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_array(artifact, elem, info.count)
	case .Map:
		key, key_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if key_error != .None {
			return 0, key_error
		}
		value, value_error := substitute_poly(artifact, info.elem_b, vars, types, depth + 1)
		if value_error != .None {
			return 0, value_error
		}
		return artifact_map(artifact, key, value)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc:
		return id, .None
	}
	return id, .None
}

// Infers variables from one bound argument: the specialization
// pattern matches first, then the parameter pattern descends.
// First binding wins per variable; later arguments convert toward
// inferred types instead of conflicting. A specialization mismatch
// reports `Argument's type ... does not satisfy the polymorphic
// constraint ...` and skips conversion for that argument.
@(private="package", require_results)
infer_poly_arg :: proc(artifact: Artifact, param: Poly_Param, side: Side, vars: []Type_ID, types: []Type_ID, description: target.Description, span: source.Span, state: ^name_check_state) -> (skip: bool, error: Error) {
	if param.spec != 0 {
		matched, match_error := match_poly_spec(artifact, param.spec, param.spec_spelling, side, vars, types, description, span, state)
		if match_error != .None {
			return false, match_error
		}
		if !matched {
			return true, .None
		}
	}
	return false, infer_poly_pattern(artifact, param.pattern, side, vars, types, 0)
}

// Matches a specialization pattern against an argument type,
// binding nested variables. Untyped arguments never satisfy
// composite specializations; typed arguments must share the
// composite kind, descending through elements.
@(private="package", require_results)
match_poly_spec :: proc(artifact: Artifact, spec: Type_ID, spelling: string, side: Side, vars: []Type_ID, types: []Type_ID, description: target.Description, span: source.Span, state: ^name_check_state) -> (bool, Error) {
	if side.type == 0 {
		emit_poly_spec(state, span, domain_name(side), spelling)
		return false, .None
	}
	spec_info, spec_error := type_info(artifact, spec)
	if spec_error != .None {
		return false, spec_error
	}
	arg_info, arg_error := type_info(artifact, side.type)
	if arg_error != .None {
		return false, arg_error
	}
	switch spec_info.kind {
	case .Slice, .Pointer, .Array:
		if arg_info.kind != spec_info.kind {
			emit_poly_spec(state, span, target_spelling(artifact, side.type, description), spelling)
			return false, .None
		}
		return true, infer_poly_pattern(artifact, spec_info.elem_a, Side{type = arg_info.elem_a}, vars, types, 0)
	case .Map:
		if arg_info.kind != .Map {
			emit_poly_spec(state, span, target_spelling(artifact, side.type, description), spelling)
			return false, .None
		}
		if infer_poly_pattern(artifact, spec_info.elem_a, Side{type = arg_info.elem_a}, vars, types, 0) != .None {
			return false, .Dangling_Reference
		}
		return true, infer_poly_pattern(artifact, spec_info.elem_b, Side{type = arg_info.elem_b}, vars, types, 0)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc:
		return true, .None
	}
	return true, .None
}

// Binds variables from a pattern against an argument side,
// descending through composite elements. Untyped sides bind their
// default type; typed sides bind exactly; composites without a
// matching typed shape bind nothing.
@(private="package", require_results)
infer_poly_pattern :: proc(artifact: Artifact, pattern: Type_ID, side: Side, vars: []Type_ID, types: []Type_ID, depth: int) -> Error {
	if depth > 64 {
		return .Dangling_Reference
	}
	pattern_info, pattern_error := type_info(artifact, pattern)
	if pattern_error != .None {
		return pattern_error
	}
	if pattern_info.kind == .Poly {
		for variable, i in vars {
			if variable == pattern && i < len(types) && types[i] == 0 {
				bound, bound_error := infer_default_type(artifact, side)
				if bound_error != .None {
					return bound_error
				}
				types[i] = bound
				return .None
			}
		}
		return .None
	}
	if side.type == 0 {
		return .None
	}
	arg_info, arg_error := type_info(artifact, side.type)
	if arg_error != .None {
		return arg_error
	}
	switch pattern_info.kind {
	case .Pointer, .Slice, .Array:
		if arg_info.kind != pattern_info.kind {
			return .None
		}
		elem_side := Side{type = arg_info.elem_a}
		return infer_poly_pattern(artifact, pattern_info.elem_a, elem_side, vars, types, depth + 1)
	case .Map:
		if arg_info.kind != .Map {
			return .None
		}
		key_side := Side{type = arg_info.elem_a}
		if infer_poly_pattern(artifact, pattern_info.elem_a, key_side, vars, types, depth + 1) != .None {
			return .Dangling_Reference
		}
		value_side := Side{type = arg_info.elem_b}
		return infer_poly_pattern(artifact, pattern_info.elem_b, value_side, vars, types, depth + 1)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc:
		return .None
	}
	return .None
}

// Instantiates a polymorphic call: binds arguments positionally and
// by name with the call slice's binding diagnostics, infers variables
// from bound arguments in parameter order with first binding winning,
// reports uninferred variables at their first defaulted parameter,
// converts bound arguments toward substituted patterns, checks the
// first failing where condition, and answers the substituted result
// type. Defaults never infer; a lone survivor of binding elimination
// rechecks like procedure groups.
@(require_results)
check_poly_call :: proc(artifact: Artifact, name: string, params: []Poly_Param, vars: []Type_ID, result: Type_ID, wheres: []Poly_Where, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result_operand: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, state.diagnostics, data_error
	}
	types: []Type_ID = nil
	if len(vars) > 0 {
		types = make([]Type_ID, len(vars), scratch)
		if types == nil {
			return {}, state.diagnostics, .Allocation_Failed
		}
	}
	defer if types != nil {
		delete(types, scratch)
	}
	bound := make([]int, len(params), scratch)
	if bound == nil {
		return {}, state.diagnostics, .Allocation_Failed
	}
	defer delete(bound, scratch)
	for i in 0..<len(params) {
		bound[i] = -1
	}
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
				emit_too_many(&state, span, name, len(params), positionals)
				overflowed = true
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
			if param.name == arg.name {
				target = i
				break
			}
		}
		if target < 0 {
			emit_unknown_param(&state, arg.span, arg.name)
			continue
		}
		if bound[target] >= 0 {
			emit_duplicate_param(&state, arg.span, arg.name)
			continue
		}
		bound[target] = index
	}
	missing_reported := false
	for i in 0..<len(params) {
		if bound[i] >= 0 {
			continue
		}
		if params[i].has_default {
			continue
		}
		if !missing_reported {
			emit_missing_param(&state, span, params[i].name, type_spelling_or(params[i].spelling, artifact, params[i].pattern, description))
			missing_reported = true
		}
	}
	skipped := make([]bool, len(params), scratch)
	if skipped == nil {
		return {}, state.diagnostics, .Allocation_Failed
	}
	defer delete(skipped, scratch)
	for i in 0..<len(params) {
		if bound[i] < 0 {
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return {}, state.diagnostics, .None
		}
		arg_skip, infer_error := infer_poly_arg(artifact, params[i], argument, vars, types, description, args[bound[i]].span, &state)
		if infer_error != .None {
			return {}, state.diagnostics, infer_error
		}
		skipped[i] = arg_skip
	}
	for variable, i in vars {
		if i >= len(types) || types[i] != 0 {
			continue
		}
		for param in params {
			if !param.has_default {
				continue
			}
			refs := make([dynamic]Type_ID, 0, 4, scratch)
			defer delete(refs)
			if collect_poly_refs(artifact, param.pattern, 0, &refs) != .None {
				return {}, state.diagnostics, .Invalid_Type
			}
			if param.spec != 0 && collect_poly_refs(artifact, param.spec, 0, &refs) != .None {
				return {}, state.diagnostics, .Invalid_Type
			}
			found := false
			for ref in refs {
				if ref == variable {
					found = true
					break
				}
			}
			if found {
				emit_poly_infer(&state, artifact, variable, param.default_span, scratch)
				break
			}
		}
	}
	for i in 0..<len(params) {
		if bound[i] < 0 || skipped[i] {
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return {}, state.diagnostics, .None
		}
		goal, goal_error := substitute_poly(artifact, params[i].pattern, vars, types, 0)
		if goal_error != .None {
			return {}, state.diagnostics, goal_error
		}
		_, _ = check_call_argument(artifact, data, goal, argument, args[bound[i]].span, args[bound[i]].spelling, args[bound[i]].folded, "", description, scratch, &state)
	}
	for clause in wheres {
		switch clause.verdict {
		case .Holds:
			continue
		case .Fails:
			emit_poly_where(&state, clause, scratch)
		case .Malformed:
			emit_poly_malformed(&state, clause, scratch)
		}
		break
	}
	answered, answer_error := substitute_poly(artifact, result, vars, types, 0)
	if answer_error != .None {
		return {}, state.diagnostics, answer_error
	}
	return Operand{type = answered}, drained(&state)
}

// Reports a result type naming an undeclared variable, with the
// previous declaration as a label when the driver knows one.
@(private="package")
emit_poly_undeclared :: proc(state: ^name_check_state, name: string, result_span, prev_span: source.Span, has_prev: bool) {
	message, message_ok := compose_message(state, "Undeclared polymorphic parameter '", name, "' in return type")
	if !message_ok {
		state.exhausted = true
		return
	}
	labels: []diagnostic.Label = nil
	if has_prev {
		slot, slot_ok := reserve_label(state)
		if !slot_ok {
			state.exhausted = true
			return
		}
		state.labels[slot] = diagnostic.Label{span = prev_span, message = "Declared here."}
		labels = state.labels[slot:slot + 1]
	}
	append_message(state, diagnostic.Message{"SEM024", .Error, result_span, message, labels, nil, "Declare the variable as a parameter or remove it from the result."})
}

// Reports a variable no argument determines, at its first defaulted
// parameter, with the explicit-specialization guidance as a note.
@(private="package")
emit_poly_infer :: proc(state: ^name_check_state, artifact: Artifact, variable: Type_ID, span: source.Span, scratch: mem.Allocator) {
	name, name_error := poly_name(artifact, variable)
	if name_error != .None {
		state.exhausted = true
		return
	}
	message, message_ok := compose_message(state, "Cannot infer the polymorphic type '$", name, "' from this argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	full, full_ok := compose_poly_note(state, name)
	if !full_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([]string, 1, scratch)
	notes[0] = full
	append_message(state, diagnostic.Message{"SEM024", .Error, span, message, nil, notes, "Name the type explicitly or determine it from another argument."})
}

// Renders the inference guidance note naming the variable twice:
// `\tname the type explicitly (e.g. 'T{...}'), or determine '$T'
// from another argument`.
@(private="package", require_results)
compose_poly_note :: proc(state: ^name_check_state, name: string) -> (string, bool) {
	head := "\tname the type explicitly (e.g. '"
	middle := "{...}'), or determine '$"
	tail := "' from another argument"
	need := len(head) + len(name) + len(middle) + len(name) + len(tail)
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
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports an argument whose type misses a specialization pattern.
@(private="package")
emit_poly_spec :: proc(state: ^name_check_state, span: source.Span, argument, spec: string) {
	full, full_ok := compose_poly_spec_message(state, argument, spec)
	if !full_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM024", .Error, span, full, nil, nil, "Pass an argument matching the polymorphic constraint."})
}

// Renders `Argument's type '<arg>' does not satisfy the polymorphic
// constraint '<spec>'`.
@(private="package", require_results)
compose_poly_spec_message :: proc(state: ^name_check_state, argument, spec: string) -> (string, bool) {
	head := "Argument's type '"
	middle := "' does not satisfy the polymorphic constraint '"
	tail := "'"
	need := len(head) + len(argument) + len(middle) + len(spec) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], argument)
	at += len(argument)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spec)
	at += len(spec)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports the first failing where condition with its definitions
// and the caller location. Empty reference padding lines cannot
// travel in notes, so they are skipped.
@(private="package")
emit_poly_where :: proc(state: ^name_check_state, clause: Poly_Where, scratch: mem.Allocator) {
	message, message_ok := compose_message(state, "'where' clause evaluated to false:", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([dynamic]string, 0, 3 + len(clause.definitions), scratch)
	condition, condition_ok := compose_message(state, "\t", clause.spelling, "")
	if !condition_ok {
		state.exhausted = true
		return
	}
	append(&notes, condition)
	header, header_ok := compose_message(state, "\tWith the following definitions:", "", "")
	if !header_ok {
		state.exhausted = true
		return
	}
	append(&notes, header)
	for definition in clause.definitions {
		line, line_ok := compose_message(state, "\t\t", definition, "")
		if !line_ok {
			state.exhausted = true
			return
		}
		append(&notes, line)
	}
	caller, caller_ok := compose_message(state, clause.caller, " at caller location", "")
	if !caller_ok {
		state.exhausted = true
		return
	}
	append(&notes, caller)
	append_message(state, diagnostic.Message{"SEM024", .Error, clause.span, message, nil, notes[:], "Satisfy the where clause for the inferred types."})
}

// Reports a where condition that never evaluates to a constant
// boolean, with the caller location as its only note.
@(private="package")
emit_poly_malformed :: proc(state: ^name_check_state, clause: Poly_Where, scratch: mem.Allocator) {
	message, message_ok := compose_message(state, "'where' clauses expect a constant boolean evaluation", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	caller, caller_ok := compose_message(state, clause.caller, " at caller location", "")
	if !caller_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([]string, 1, scratch)
	notes[0] = caller
	append_message(state, diagnostic.Message{"SEM024", .Error, clause.span, message, nil, notes, "Write a constant boolean condition over the polymorphic parameters."})
}
