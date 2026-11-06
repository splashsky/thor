package semantic

import "../syntax"
import "core:mem"

@(private="package")
retained_builtin_simd_shuffle :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, count: int) -> (Retained_Operand, Error) {
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	prechecked, precheck_error := check_retained_expression(nested, report)
	if precheck_error != .None {return {}, precheck_error}
	if prechecked.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	x, x_error := check_retained_expression(nested, report)
	if x_error != .None {return {}, x_error}
	if x.mode == .Invalid || x.mode == .Type || x.mode == .No_Value || x.mode == .Builtin ||
	   x.mode == .Procedure_Group || x.mode == .Generic_Record || x.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested.node, nested.expected_type = second, x.type
	y, y_error := check_retained_expression(nested, report)
	if y_error != .None {return {}, y_error}
	if y.mode == .Invalid || y.mode == .Type || y.mode == .No_Value || y.mode == .Builtin ||
	   y.mode == .Procedure_Group || y.mode == .Generic_Record || y.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	y_basic, y_basic_error := retained_basic_info(data.artifact, y.type)
	if y_basic_error != .None && y_basic_error != .Invalid_Kind {return {}, y_basic_error}
	if y_basic_error == .None && y_basic.untyped != .Invalid {
		x_basic, x_basic_error := retained_basic_info(data.artifact, x.type)
		if x_basic_error != .None && x_basic_error != .Invalid_Kind {return {}, x_basic_error}
		if x_basic_error == .None && x_basic.untyped != .Invalid {
			equal, equal_error := types_equal(data.artifact, x.type, y.type)
			if equal_error != .None {return {}, equal_error}
			if !equal {return {}, retained_uncovered_builtin(input, id, report)}
		} else {
			converted, convert_error := retained_convert_to_typed(nested, y, x.type)
			if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
			   convert_error == .Overflow || convert_error == .Truncates {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			if convert_error != .None {return {}, convert_error}
			y = converted
		}
	}
	x_base, x_base_error := retained_underlying_type(data.artifact, x.type)
	y_base, y_base_error := retained_underlying_type(data.artifact, y.type)
	if x_base_error != .None {return {}, x_base_error}
	if y_base_error != .None {return {}, y_base_error}
	x_info, x_info_error := type_info(data.artifact, x_base)
	y_info, y_info_error := type_info(data.artifact, y_base)
	if x_info_error != .None {return {}, x_info_error}
	if y_info_error != .None {return {}, y_info_error}
	if x_info.kind == .Tuple || y_info.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	if x_info.kind != .SIMD || y_info.kind != .SIMD {
		span := x.provenance.span
		if x_info.kind == .SIMD {span = y.provenance.span}
		return retained_builtin_swizzle_finding(input, id, report, node, span, "'simd_shuffle' expected a simd vector type")
	}
	same, same_error := types_equal(data.artifact, x.type, y.type)
	if same_error != .None {return {}, same_error}
	if !same {
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		x_name, x_ok := render_deref_type(data.artifact, x.type, input.description, scratch)
		y_name, y_ok := render_deref_type(data.artifact, y.type, input.description, scratch)
		if !x_ok || !y_ok {return {}, retained_uncovered_builtin(input, id, report)}
		prefix, middle, suffix := "'simd_shuffle' expected 2 arguments of the same type, got '", "' vs '", "'"
		if len(x_name) > max(int) - len(prefix) - len(middle) - len(suffix) ||
		   len(y_name) > max(int) - len(prefix) - len(middle) - len(suffix) - len(x_name) {return {}, .Too_Large}
		text := make([]u8, len(prefix) + len(x_name) + len(middle) + len(y_name) + len(suffix), scratch)
		if text == nil {return {}, .Allocation_Failed}
		at := copy(text, prefix)
		at += copy(text[at:], x_name)
		at += copy(text[at:], middle)
		at += copy(text[at:], y_name)
		at += copy(text[at:], suffix)
		return retained_builtin_swizzle_finding(input, id, report, node, x.provenance.span, string(text[:at]))
	}
	if x_info.count > max(u64) / 2 {return {}, .Too_Large}
	max_count := x_info.count * 2
	digits: [32]u8
	bound := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = render_u64(max_count, digits[:])}, {}, {}, {}}}
	zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
	arg, sibling_error := syntax.next_sibling(input.tree, second)
	if sibling_error != .None {return {}, .Invalid_Value}
	for _ in 2..<count {
		argument, argument_error := syntax.node(input.tree, arg)
		if argument_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(argument.kind) {return {}, retained_uncovered_builtin(input, id, report)}
		nested.node, nested.expected_type = arg, 0
		index, index_error := check_retained_expression(nested, report)
		if index_error != .None {return {}, index_error}
		if index.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
		#partial switch index.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		if index.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		class, class_error := retained_value_class(data.artifact, index.type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class != .Integer || index.mode != .Constant {
			return retained_builtin_swizzle_finding(input, id, report, node, argument.span, "Indices to 'simd_shuffle' must be constant integers")
		}
		if index.exact == 0 || u64(index.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		value := data.values[int(index.exact) - 1].value
		negative, negative_error := exact_compare(.Less, value, zero, input.scratch)
		if negative_error != .None {return {}, negative_error}
		if negative {return retained_builtin_swizzle_finding(input, id, report, node, argument.span, "Negative 'simd_shuffle' index")}
		in_range, range_error := exact_compare(.Less, value, bound, input.scratch)
		if range_error != .None {return {}, range_error}
		if !in_range {return retained_builtin_swizzle_finding(input, id, report, node, argument.span, "'simd_shuffle' index exceeds length")}
		arg, sibling_error = syntax.next_sibling(input.tree, arg)
		if sibling_error != .None {return {}, .Invalid_Value}
	}
	length := u64(count - 2)
	buffer: [192]u8
	at := 0
	if length > max_count {
		at += copy(buffer[at:], "Too many 'simd_shuffle' indices, ")
		at += copy(buffer[at:], render_u64(length, digits[:]))
		at += copy(buffer[at:], " > ")
		at += copy(buffer[at:], render_u64(max_count, digits[:]))
	} else if length == 0 || length & (length - 1) != 0 {
		at += copy(buffer[at:], "'simd_shuffle' must have a power of two index arguments, got ")
		at += copy(buffer[at:], render_u64(length, digits[:]))
	} else if length > 64 {
		at += copy(buffer[at:], "'simd_shuffle' constructs a #simd vector beyond the maximum element count of 64, got ")
		at += copy(buffer[at:], render_u64(length, digits[:]))
	}
	if at != 0 {return retained_builtin_swizzle_finding(input, id, report, node, node.span, string(buffer[:at]))}
	result, result_error := retained_simd_type(data.artifact, x_info.elem_a, length)
	if result_error == .Invalid_Kind || result_error == .Invalid_Value {return {}, retained_uncovered_builtin(input, id, report)}
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
