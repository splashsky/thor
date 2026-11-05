package semantic

import "../diagnostic"
import "../syntax"
import "../target"
import "core:mem"

@(private="package")
retained_builtin_atomic_arithmetic_name :: proc(id: Builtin_ID) -> string {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Atomic_Add: return "atomic_add"
	case .Intrinsic_Atomic_Sub: return "atomic_sub"
	case .Intrinsic_Atomic_And: return "atomic_and"
	case .Intrinsic_Atomic_Nand: return "atomic_nand"
	case .Intrinsic_Atomic_Or: return "atomic_or"
	case .Intrinsic_Atomic_Xor: return "atomic_xor"
	case .Intrinsic_Atomic_Add_Explicit: return "atomic_add_explicit"
	case .Intrinsic_Atomic_Sub_Explicit: return "atomic_sub_explicit"
	case .Intrinsic_Atomic_And_Explicit: return "atomic_and_explicit"
	case .Intrinsic_Atomic_Nand_Explicit: return "atomic_nand_explicit"
	case .Intrinsic_Atomic_Or_Explicit: return "atomic_or_explicit"
	case .Intrinsic_Atomic_Xor_Explicit: return "atomic_xor_explicit"
	}
	return ""
}

@(private="package")
retained_builtin_is_atomic_arithmetic :: proc(id: Builtin_ID) -> bool {
	return retained_builtin_atomic_arithmetic_name(id) != ""
}

@(private="package")
retained_builtin_is_atomic_arithmetic_explicit :: proc(id: Builtin_ID) -> bool {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Atomic_Add_Explicit, .Intrinsic_Atomic_Sub_Explicit, .Intrinsic_Atomic_And_Explicit,
	     .Intrinsic_Atomic_Nand_Explicit, .Intrinsic_Atomic_Or_Explicit, .Intrinsic_Atomic_Xor_Explicit:
		return true
	}
	return false
}

@(private="package")
retained_builtin_atomic_arithmetic :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	name := retained_builtin_atomic_arithmetic_name(id)
	pointee, pointer_error := retained_builtin_atomic_pointee(input, id, report, node, first, name)
	if pointer_error != .None || pointee.mode == .Invalid {return pointee, pointer_error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	argument, argument_error := syntax.node(input.tree, second)
	if argument_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested := input
	nested.node, nested.expected_type = second, pointee.type
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	assigned, assignment_error := retained_check_assignment(nested, value, pointee.type, name, false, report)
	if assignment_error != .None {return {}, assignment_error}
	if assigned.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	if retained_builtin_is_atomic_arithmetic_explicit(id) {
		order_id, next_error := syntax.next_sibling(input.tree, second)
		if next_error != .None || order_id == 0 {return {}, .Invalid_Value}
		order, order_error := retained_builtin_atomic_order(input, id, report, order_id, "")
		if order_error != .None {return {}, order_error}
		if order < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	}
	data := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_underlying_basic(data.artifact, pointee.type)
	if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if basic_error != .None {return {}, basic_error}
	class, class_error := retained_value_class(data.artifact, pointee.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	prefix := ""
	if class != .Integer && class != .Bool {
		prefix = "Expected an integer type for '"
	} else {
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		mismatch := false
		#partial switch basic.typed {
		case .I16le, .U16le, .I32le, .U32le, .I64le, .U64le, .I128le, .U128le:
			mismatch = input.description.byte_order != .Little
		case .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
			mismatch = input.description.byte_order != .Big
		}
		if mismatch {prefix = "Expected an integer type of the same platform endianness for '"}
	}
	if prefix == "" {return pointee, .None}
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	type_name, rendered := render_member_type(data.artifact, pointee.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !rendered {return {}, retained_uncovered_builtin(input, id, report)}
	if len(type_name) > max(int) - 256 {return {}, .Too_Large}
	text := make([]u8, len(type_name) + 256, input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], name)
	at += copy(text[at:], "', got ")
	at += copy(text[at:], type_name)
	pointer_node, pointer_node_error := syntax.node(input.tree, first)
	if pointer_node_error != .None {return {}, .Invalid_Value}
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM013", severity = .Error, primary = pointer_node.span, message = string(text[:at]),
	}); error != .None {return {}, error}
	// The reference retains the value mode after this diagnostic.
	return pointee, .None
}
