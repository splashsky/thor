package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Declaration and assignment checking over resolved values (see
// declare-checking.md). Declarations match names against values with
// optional declared types and constant requirements; assignments match
// targets against values with mutability and optional compound
// operators. Values arrive already classified as operands; multi-value
// results arrive expanded with expands set when a single call produced
// them. Construction failures return Errors; language violations
// report SEM016 into caller buffers, except shared operator rules
// (constant-only string concatenation, shift counts) which keep their
// SEM009 diagnostics. Successful declarations answer one type per
// name through types_out; zero initialization fills the declared type
// with no values. Evaluation order across pairs is a lowering
// concern: pairs check independently in order.

// One declared name with its span for diagnostics.
Declare_Name :: struct {
	name: string,
	span: source.Span,
}

// One value with the span covering it for diagnostics.
Declare_Value :: struct {
	span:  source.Span,
	value: Operand,
}

// One assignment target: its type must already be resolved, and only
// mutable targets accept new values.
Assign_Target :: struct {
	name:    string,
	span:    source.Span,
	type:    Type_ID,
	mutable: bool,
}

// Compound assignment operators. There is no Xor_Assign: `^` parses as
// dereference, and no And_Not_Assign: `&^=` is not valid syntax.
Assign_Op :: enum {
	None,
	Invalid,
	Add,
	Sub,
	Mul,
	Quo,
	Rem,
	Shl,
	Shr,
	Bit_And,
	Bit_Or,
}

// Declares names with values. A zero declared type infers one default
// per value; an empty value list zero-initializes the declared type.
// Only the first missing value of an expanded call reports per name;
// plain arity mismatches report the counts once.
@(require_results)
check_declare :: proc(artifact: Artifact, names: []Declare_Name, declared: Type_ID, values: []Declare_Value, expands: bool, is_const: bool, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, types_out: []Type_ID) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(names) == 0 {
		return drained(&state)
	}
	if len(types_out) < len(names) {
		return 0, .Too_Small
	}
	if len(values) == 0 {
		if declared == 0 {
			emit_count_mismatch(&state, span, len(names), 0)
			return drained(&state)
		}
		for i in 0..<len(names) {
			types_out[i] = declared
		}
		return drained(&state)
	}
	bound := check_arity(&state, span, names, len(values), expands)
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	for i in 0..<bound {
		side, side_error := classify(artifact, values[i].value, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		if is_const && side.constant == 0 {
			types_out[i] = 0
			emit_const_value(&state, values[i].span, names[i].name)
			continue
		}
		goal := declared
		if goal == 0 {
			inferred, inferred_error := infer_default_type(artifact, side)
			if inferred_error != .None {
				return state.diagnostics, inferred_error
			}
			goal = inferred
			data, data_error = artifact_data(artifact)
			if data_error != .None {
				return 0, data_error
			}
		}
		_ = convert_declare_value(artifact, data, goal, side, values[i].span, description, scratch, &state)
		types_out[i] = goal
	}
	for i in bound..<len(names) {
		types_out[i] = 0
	}
	return drained(&state)
}

// Assigns values to targets with an optional compound operator. Plain
// assignment converts each value toward its target type; compound
// assignment checks operator validity first, then converts, reusing
// the operator slice's shift and string-concatenation rules.
@(require_results)
check_assign :: proc(artifact: Artifact, targets: []Assign_Target, values: []Declare_Value, expands: bool, op: Assign_Op, op_span: source.Span, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return 0, .Invalid_Kind
	}
	if len(targets) == 0 {
		return drained(&state)
	}
	if len(values) == 0 {
		emit_count_mismatch(&state, span, len(targets), 0)
		return drained(&state)
	}
	names := make([]Declare_Name, len(targets), scratch)
	if names == nil {
		return 0, .Allocation_Failed
	}
	defer delete(names, scratch)
	for target, i in targets {
		names[i] = Declare_Name{target.name, target.span}
	}
	bound := check_arity(&state, span, names, len(values), expands)
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	for i in 0..<bound {
		side, side_error := classify(artifact, values[i].value, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		if targets[i].type == 0 {
			return state.diagnostics, .Unresolved
		}
		if !targets[i].mutable {
			emit_immutable(&state, targets[i].span, targets[i].name)
			continue
		}
		goal, goal_error := type_identity(artifact, targets[i].type)
		if goal_error != .None {
			return state.diagnostics, goal_error
		}
		if op == .None {
			_ = convert_declare_value(artifact, data, goal, side, values[i].span, description, scratch, &state)
			continue
		}
		if compound_error := check_compound_value(artifact, data, goal, side, values[i].span, targets[i].span, op, op_span, description, scratch, &state); compound_error != .None {
			return state.diagnostics, compound_error
		}
	}
	return drained(&state)
}

// Reports arity once with per-name follow-ups for expanded calls, and
// answers how many pairs bind.
@(private="package", require_results)
check_arity :: proc(state: ^name_check_state, span: source.Span, names: []Declare_Name, count: int, expands: bool) -> int {
	if len(names) == count {
		return count
	}
	emit_count_mismatch(state, span, len(names), count)
	if expands && len(names) > count {
		for i in count..<len(names) {
			emit_missing_expression(state, names[i].span, names[i].name)
		}
	}
	return min(len(names), count)
}

// Converts one value toward its goal type, reporting SEM016 on
// failure. Answers whether the pair fits.
@(private="package", require_results)
convert_declare_value :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> bool {
	conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return false
	}
	spelling := target_spelling(artifact, goal, description)
	switch conversion.kind {
	case .Fits:
		return true
	case .Truncates:
		emit_truncated_value(state, span, conversion.shown, spelling)
		return false
	case .Convert:
		emit_convert_value(state, span, conversion.value, spelling, conversion.source)
		return false
	case .Assign:
		emit_assign_value(state, span, side, spelling, scratch)
		return false
	}
	return false
}

// Checks one compound assignment: operator validity against the goal
// domain first, then value conversion, then the operator slice's
// string and shift rules. Shifts convert the amount before checking
// the target, mirroring binary shifts.
@(private="package", require_results)
check_compound_value :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, side: Side, span: source.Span, target_span: source.Span, op: Assign_Op, op_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> Error {
	info, info_error := type_info(artifact, goal)
	if info_error != .None {
		return info_error
	}
	if op == .Shl || op == .Shr {
		if side.class == .Untyped_Bool || side.class == .Untyped_String {
			value, value_ok := convert_value(side, scratch)
			if !value_ok {
				state.exhausted = true
				return .None
			}
			emit_convert(state, span, value, "untyped integer", domain_name(side))
			return .None
		}
		if info.kind != .Integer {
			emit_shifted(state, target_span)
			return .None
		}
		_, _, _, _, shift_error := check_shift_count(side, span, description, scratch, state, false)
		if shift_error != .None {
			return shift_error
		}
		return .None
	}
	if !compound_domain_ok(info.kind, op) {
		emit_compound_domain(state, op_span, op)
		return .None
	}
	if !convert_declare_value(artifact, data, goal, side, span, description, scratch, state) {
		return .None
	}
	if info.kind == .String {
		emit_nonconstant_concat(state, op_span)
	}
	return .None
}

// Whether a compound operator applies to a goal domain. Integers take
// every compound operator; floats take the arithmetic four; strings
// take only addition; booleans and bit sets take the bitwise two.
@(private="package", require_results)
compound_domain_ok :: proc "contextless" (kind: Type_Kind, op: Assign_Op) -> bool {
	switch kind {
	case .Integer:
		return op != .None && op != .Invalid
	case .Float:
		switch op {
		case .Add, .Sub, .Mul, .Quo:
			return true
		case .None, .Invalid, .Rem, .Shl, .Shr, .Bit_And, .Bit_Or:
			return false
		}
	case .String:
		return op == .Add
	case .Boolean, .Bit_Set:
		return op == .Bit_And || op == .Bit_Or
	case .Invalid, .Void, .Alias, .Distinct, .Pointer, .Slice, .Array, .Map, .Struct, .Union, .Enum, .Proc:
		return false
	}
	return false
}

// Default type of an inferred value: the operand's own type when
// typed, otherwise the untyped defaults.
@(private="package", require_results)
infer_default_type :: proc(artifact: Artifact, side: Side) -> (Type_ID, Error) {
	if side.type != 0 {
		return side.type, .None
	}
	switch side.class {
	case .Untyped_Int:
		return artifact_integer(artifact, true, 0)
	case .Untyped_Float:
		return artifact_float(artifact, 64)
	case .Untyped_Bool:
		return artifact_type(artifact, .Boolean)
	case .Untyped_String:
		return artifact_type(artifact, .String)
	case .Integer, .Float, .Bool, .Enum, .String, .Bit_Set, .Other, .Invalid:
		return 0, .Invalid_Value
	}
	return 0, .Invalid_Value
}

// Compound spelling with the trailing `=`.
@(private="package", require_results)
assign_op_text :: proc "contextless" (op: Assign_Op) -> string {
	switch op {
	case .Add:
		return "+="
	case .Sub:
		return "-="
	case .Mul:
		return "*="
	case .Quo:
		return "/="
	case .Rem:
		return "%="
	case .Shl:
		return "<<="
	case .Shr:
		return ">>="
	case .Bit_And:
		return "&="
	case .Bit_Or:
		return "|="
	case .None, .Invalid:
		return ""
	}
	return ""
}

// SEM016 emitters: declaration and assignment violations.
@(private="package")
emit_count_mismatch :: proc(state: ^name_check_state, span: source.Span, names, values: int) {
	named_digits: [32]u8
	valued_digits: [32]u8
	message, message_ok := compose_count_mismatch(state, render_u64(u64(names), named_digits[:]), render_u64(u64(values), valued_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Match the number of names and values."})
}

@(private="package", require_results)
compose_count_mismatch :: proc(state: ^name_check_state, names, values: string) -> (string, bool) {
	before := "Assignment count mismatch '"
	middle := "' = '"
	after := "'."
	need := len(before) + len(names) + len(middle) + len(values) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], names)
	at += len(names)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], values)
	at += len(values)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_missing_expression :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Missing expression for '", name, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Provide a value for every name."})
}

@(private="package")
emit_assign_value :: proc(state: ^name_check_state, span: source.Span, side: Side, spelling: string, scratch: mem.Allocator) {
	value, value_ok := cast_value(side, scratch)
	if !value_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_assign_value(state, value, domain_name(side), spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Convert the value to the target type explicitly."})
}

@(private="package", require_results)
compose_assign_value :: proc(state: ^name_check_state, value, source, spelling: string) -> (string, bool) {
	before := "Cannot assign value "
	middle := " of type '"
	between := "' to '"
	after := "' in assignment."
	need := len(before) + len(value) + len(middle) + len(source) + len(between) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], value)
	at += len(value)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_convert_value :: proc(state: ^name_check_state, span: source.Span, value, spelling, source: string) {
	message, message_ok := compose_convert_arg(state, value, spelling, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Convert the value to the target type explicitly."})
}

@(private="package")
emit_truncated_value :: proc(state: ^name_check_state, span: source.Span, shown, spelling: string) {
	message, message_ok := compose_truncated_arg(state, shown, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Provide a whole value for the target type."})
}

@(private="package")
emit_const_value :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Cannot assign non-constant value to constant '", name, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use a compile-time known constant."})
}

@(private="package")
emit_immutable :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Cannot assign to '", name, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Declare the target mutable to assign to it."})
}

@(private="package")
emit_compound_domain :: proc(state: ^name_check_state, span: source.Span, op: Assign_Op) {
	tail := "numeric expressions"
	switch op {
	case .Rem, .Shl, .Shr:
		tail = "integers"
	case .Bit_And, .Bit_Or:
		tail = "integers, booleans, or bit sets"
	case .Add, .Sub, .Mul, .Quo, .None, .Invalid:
		tail = "numeric expressions"
	}
	message, message_ok := compose_compound_domain(state, assign_op_text(op), tail)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use an operator the target type supports."})
}

@(private="package", require_results)
compose_compound_domain :: proc(state: ^name_check_state, op, tail: string) -> (string, bool) {
	before := "Operator '"
	middle := "' is only allowed with "
	after := "."
	need := len(before) + len(op) + len(middle) + len(tail) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], op)
	at += len(op)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], tail)
	at += len(tail)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}
