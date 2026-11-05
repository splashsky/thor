package semantic

import "../diagnostic"
import "../target"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_bit_set_invalid_element :: proc(input: Retained_Check_Input, element: syntax.Node_ID, type: Type_ID, report: ^Uncovered_Report) -> (Type_ID, bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return 0, false, retained_uncovered_node(input, report)}
	base, valid := retained_enum_underlying(data, type)
	if !valid {return 0, false, retained_uncovered_node(input, report)}
	if data.types[int(base) - 1].kind == .Enum {return 0, false, .None}
	if input.diagnostics == nil {return 0, false, retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, element)
	if node_error != .None {return 0, false, .Invalid_Value}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM067", severity = .Error, primary = node.span, message = "Expected an enum type for a bit_set",
	})
	if error != .None {return 0, false, error}
	recovery, append_error := append_type(data, Type_Info{kind = .Bit_Set, retained_bit_set = true})
	return recovery, true, append_error
}

@(private="package", require_results)
retained_bit_set_negative_capacity :: proc(input: Retained_Check_Input, element: syntax.Node_ID, lower, upper: i64, report: ^Uncovered_Report) -> (Type_ID, Error) {
	if lower >= 0 || upper < lower || input.diagnostics == nil {return 0, retained_uncovered_node(input, report)}
	difference: u64
	if upper < 0 {
		difference = u64(-(lower + 1)) - u64(-(upper + 1))
	} else {
		negative := u64(-(lower + 1)) + 1
		if u64(upper) > u64(max(i64) - 1) || negative > u64(max(i64) - 1) - u64(upper) {
			return 0, retained_uncovered_node(input, report)
		}
		difference = u64(upper) + negative
	}
	if difference >= u64(max(i64)) {return 0, retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, element)
	if node_error != .None {return 0, .Invalid_Value}
	digits: [32]u8
	required := render_u64(difference + 1, digits[:])
	prefix, suffix := "bit_set range is greater than 128 bits, ", " bits are required"
	message := make([]u8, len(prefix) + len(required) + len(suffix), input.scratch)
	if message == nil {return 0, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], required)
	at += copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM067", severity = .Error, primary = node.span, message = string(message[:at]),
	})
	if error != .None {return 0, error}
	checker := (^Retained_Checker_Data)(input.checker)
	return append_type((^Artifact_Data)(checker.artifact), Type_Info{kind = .Bit_Set, retained_bit_set = true})
}

@(private="package", require_results)
retained_enum_bit_set_negative_capacity :: proc(input: Retained_Check_Input, element: syntax.Node_ID, type: Type_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	base, valid := retained_enum_underlying(data, type)
	if !valid {return 0, retained_uncovered_node(input, report)}
	info := data.types[int(base) - 1]
	if info.kind != .Enum || info.enum_min == 0 || info.enum_max == 0 ||
	   u64(info.enum_min) > u64(len(data.constants)) || u64(info.enum_max) > u64(len(data.constants)) {
		return 0, retained_uncovered_node(input, report)
	}
	bounds: [2]i64
	for constant, i in ([2]Constant_ID{info.enum_min, info.enum_max}) {
		stored := data.constants[int(constant) - 1]
		text := pool_text(data, stored.text_off, stored.text_len)
		value, value_error := const_to_integer(text, true, 64, input.description, input.scratch)
		if value_error == .Overflow || value_error == .Invalid_Value || value_error == .Truncates {
			return 0, retained_uncovered_node(input, report)
		}
		if value_error != .None {return 0, value_error}
		bounds[i] = i64(value)
	}
	return retained_bit_set_negative_capacity(input, element, bounds[0], bounds[1], report)
}

@(private="package", require_results)
retained_enum_bit_set_negative :: proc(input: Retained_Check_Input, element: syntax.Node_ID, type: Type_ID, report: ^Uncovered_Report) -> (Type_ID, bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	base, valid := retained_enum_underlying(data, type)
	if !valid {return 0, false, retained_uncovered_node(input, report)}
	info := data.types[int(base) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return 0, false, retained_uncovered_node(input, report)}
	if info.enum_min == 0 {return 0, false, .None}
	if u64(info.enum_min) > u64(len(data.constants)) {return 0, false, .Invalid_Value}
	minimum := data.constants[int(info.enum_min) - 1]
	text := pool_text(data, minimum.text_off, minimum.text_len)
	value, value_error := const_to_integer(text, true, 64, input.description, input.scratch)
	if value_error == .Overflow || value_error == .Invalid_Value || value_error == .Truncates {
		return 0, false, retained_uncovered_node(input, report)
	}
	if value_error != .None {return 0, false, value_error}
	lower := i64(value)
	if lower >= 0 {return 0, false, .None}
	if input.diagnostics == nil {return 0, false, retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, element)
	if node_error != .None {return 0, false, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, type, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return 0, false, retained_uncovered_node(input, report)}
	digits: [32]u8
	bound := render_i64(lower, digits[:])
	prefix, middle, suffix := "bit_set does not allow a negative lower bound (", ") of the element type '", "' when an underlying type is set"
	message := make([]u8, len(prefix) + len(bound) + len(middle) + len(spelling) + len(suffix), input.scratch)
	if message == nil {return 0, false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], bound)
	at += copy(message[at:], middle)
	at += copy(message[at:], spelling)
	at += copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM067", severity = .Error, primary = node.span, message = string(message[:at]),
	})
	if error != .None {return 0, false, error}
	recovery, append_error := append_type(data, Type_Info{kind = .Bit_Set, retained_bit_set = true})
	return recovery, true, append_error
}

@(private="package", require_results)
retained_range_bit_set_negative :: proc(input: Retained_Check_Input, interval: syntax.Node_ID, lower: i64, report: ^Uncovered_Report) -> (Type_ID, Error) {
	if input.diagnostics == nil {return 0, retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, interval)
	if node_error != .None {return 0, .Invalid_Value}
	digits: [32]u8
	value := render_i64(lower, digits[:])
	prefix, suffix := "bit_set does not allow a negative lower bound (", ") when an underlying type is set"
	message := make([]u8, len(prefix) + len(value) + len(suffix), input.scratch)
	if message == nil {return 0, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], value)
	at += copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM067", severity = .Error, primary = node.span, message = string(message[:at]),
	})
	if error != .None {return 0, error}
	checker := (^Retained_Checker_Data)(input.checker)
	return append_type((^Artifact_Data)(checker.artifact), Type_Info{kind = .Bit_Set, retained_bit_set = true})
}

@(private="package", require_results)
retained_range_bit_set_invalid_backing :: proc(input: Retained_Check_Input, backing_node: syntax.Node_ID, backing: Type_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	path: [65]Type_ID
	if input.diagnostics == nil || !retained_type_proven(data, backing, &path, 0) {
		return 0, retained_uncovered_node(input, report)
	}
	part, part_error := syntax.node(input.tree, backing_node)
	if part_error != .None {return 0, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, backing, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return 0, retained_uncovered_node(input, report)}
	prefix := "Expected an underlying integer or array of integers for the bit set, got "
	if len(spelling) > max(int) - len(prefix) {return 0, .Too_Large}
	message := make([]u8, len(prefix) + len(spelling), input.scratch)
	if message == nil {return 0, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM067", severity = .Error, primary = part.span, message = string(message[:at]),
	})
	if error != .None {return 0, error}
	return append_type(data, Type_Info{kind = .Bit_Set, retained_bit_set = true})
}

@(private="package", require_results)
retained_range_bit_set :: proc(artifact: Artifact, element, backing: Type_ID, lower, upper: i64, description: target.Description) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	value_class, class_error := retained_value_class(artifact, element)
	if class_error != .None || value_class != .Integer {return 0, .Invalid_Type}
	basic, basic_error := retained_underlying_basic(artifact, element)
	if basic_error != .None || basic.typed == .Invalid {return 0, .Invalid_Type}
	count: u64
	if upper < lower {
		if upper == max(i64) || upper + 1 != lower {return 0, .Invalid_Value}
	} else {
		difference: u64
		if lower >= 0 {
			difference = u64(upper) - u64(lower)
		} else if upper < 0 {
			difference = u64(-(lower + 1)) - u64(-(upper + 1))
		} else {
			negative := u64(-(lower + 1)) + 1
			if u64(upper) > max(u64) - negative {return 0, .Overflow}
			difference = u64(upper) + negative
		}
		if difference == max(u64) {return 0, .Overflow}
		count = difference + 1
	}
	if backing == 0 {
		if count > 128 {return 0, .Too_Small}
	} else {
		if lower < 0 {return 0, .Invalid_Value}
		cover, cover_error := retained_bit_set_backing(artifact, backing, description)
		if cover_error != .None {return 0, cover_error}
		if count > cover {return 0, .Too_Small}
	}
	return append_type(data, Type_Info{
		kind = .Bit_Set, elem_a = element, elem_b = backing, count = count,
		retained_bit_set = true, retained_bit_set_range = true,
		retained_bit_set_lower = lower, retained_bit_set_upper = upper,
	})
}

@(private="package", require_results)
retained_bit_set_range :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, original := syntax.Node_ID(0)) -> (Type_ID, i64, i64, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, 0, error}
	if node.kind != .Range_Expression {return 0, 0, 0, .Invalid_Value}
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return 0, 0, 0, .Invalid_Value}
	operator, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator == 0 {return 0, 0, 0, .Invalid_Value}
	right, right_error := syntax.next_sibling(input.tree, operator)
	if right_error != .None || right == 0 {return 0, 0, 0, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, right)
	op_node, op_error := syntax.node(input.tree, operator)
	if after_error != .None || after != 0 || op_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return 0, 0, 0, .Invalid_Value}
	token, token_error := syntax.token(input.tree, op_node.tokens.start)
	if token_error != .None {return 0, 0, 0, .Invalid_Value}
	if token.kind != .Range_Full && token.kind != .Range_Half {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	left_input := input
	left_input.node, left_input.expected_type = left, 0
	lhs, lhs_error := check_retained_expression(left_input, report)
	if lhs_error != .None {return 0, 0, 0, lhs_error}
	right_input := input
	right_input.node, right_input.expected_type = right, 0
	rhs, rhs_error := check_retained_expression(right_input, report)
	if rhs_error != .None {return 0, 0, 0, rhs_error}
	if lhs.mode != .Constant || rhs.mode != .Constant || lhs.exact == 0 || rhs.exact == 0 {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	equal, equal_error := types_equal(data.artifact, lhs.type, rhs.type)
	if equal_error != .None {return 0, 0, 0, equal_error}
	if !equal {return 0, 0, 0, retained_uncovered_node(input, report)}
	class, class_error := retained_value_class(data.artifact, lhs.type)
	if class_error == .Invalid_Kind || class_error == .Invalid_Type {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	if class_error != .None {return 0, 0, 0, class_error}
	if class != .Integer {return 0, 0, 0, retained_uncovered_node(input, report)}
	element, default_error := retained_default_type(data.artifact, lhs.type)
	if default_error != .None {return 0, 0, 0, default_error}
	basic, basic_error := retained_underlying_basic(data.artifact, element)
	if basic_error != .None {return 0, 0, 0, basic_error}
	destination, destination_error := retained_exact_destination(input.description, basic.typed)
	if destination_error != .None {return 0, 0, 0, destination_error}
	bounds: [2]i64
	for operand, i in ([2]Retained_Operand{lhs, rhs}) {
		if u64(operand.exact) > u64(len(data.values)) {return 0, 0, 0, .Invalid_Constant}
		value := data.values[int(operand.exact) - 1].value
		if value.kind != .Integer {return 0, 0, 0, retained_uncovered_node(input, report)}
		_, conversion_error := retained_convert_exact(input, value, destination, false)
		if conversion_error == .Invalid_Value || conversion_error == .Invalid_Kind ||
		   conversion_error == .Overflow || conversion_error == .Truncates {
			return 0, 0, 0, retained_uncovered_node(input, report)
		}
		if conversion_error != .None {return 0, 0, 0, conversion_error}
		number, number_error := const_to_integer(value.components[0].text, true, 64, input.description, input.scratch)
		if number_error == .Overflow || number_error == .Invalid_Value || number_error == .Truncates {
			return 0, 0, 0, retained_uncovered_node(input, report)
		}
		if number_error != .None {return 0, 0, 0, number_error}
		bounds[i] = i64(number)
	}
	if bounds[0] > bounds[1] {
		if input.diagnostics == nil {return 0, 0, 0, retained_uncovered_node(input, report)}
		outer, outer_error := syntax.node(input.tree, input.node if original == 0 else original)
		if outer_error != .None {return 0, 0, 0, .Invalid_Value}
		lower_digits, upper_digits: [32]u8
		lower := render_i64(bounds[0], lower_digits[:])
		upper := render_i64(bounds[1], upper_digits[:])
		prefix, separator := "Lower interval bound larger than upper bound, ", " .. "
		message := make([]u8, len(prefix) + len(lower) + len(separator) + len(upper), input.scratch)
		if message == nil {return 0, 0, 0, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, prefix)
		at += copy(message[at:], lower)
		at += copy(message[at:], separator)
		at += copy(message[at:], upper)
		diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM035", severity = .Error, primary = outer.span, message = string(message[:at]),
		})
		return 0, 0, 0, diagnostic_error
	}
	if token.kind == .Range_Half && bounds[1] == min(i64) {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	if token.kind == .Range_Half {bounds[1] -= 1}
	return element, bounds[0], bounds[1], .None
}

@(private="package", require_results)
retained_bit_set_backing :: proc(artifact: Artifact, id: Type_ID, description: target.Description) -> (u64, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	underlying, valid := retained_enum_underlying(data, id)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(underlying) - 1]
	integer := underlying
	if info.kind == .Array {integer = info.elem_a}
	integer, valid = retained_enum_underlying(data, integer)
	if !valid {return 0, .Invalid_Type}
	kind := retained_legacy_basic(data.types[int(integer) - 1])
	#partial switch kind {
	case .I128, .U128, .I128le, .U128le, .I128be, .U128be:
	case:
		if _, base_error := retained_enum_base(artifact, integer, description); base_error != .None {
			return 0, .Invalid_Type
		}
	}
	size, _, extent_error := retained_type_extent(artifact, id, description)
	if extent_error != .None {return 0, extent_error}
	if size > max(u64) / 8 {return 0, .Overflow}
	return size * 8, .None
}

@(private="package", require_results)
retained_enum_bit_set :: proc(artifact: Artifact, element, backing: Type_ID, description: target.Description, scratch: mem.Allocator) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	enum_type, valid := retained_enum_underlying(data, element)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(enum_type) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return 0, .Invalid_Type}
	base, base_error := retained_enum_base(artifact, info.elem_a, description)
	if base_error != .None {return 0, base_error}
	if base.size_bytes != info.enum_base_size {return 0, .Invalid_Value}
	width: u64 = 1
	if info.enum_min != 0 {
		minimum := data.constants[int(info.enum_min) - 1]
		maximum := data.constants[int(info.enum_max) - 1]
		low := pool_text(data, minimum.text_off, minimum.text_len)
		high := pool_text(data, maximum.text_off, maximum.text_len)
		bounds := [?]string{low, high}
		for text in bounds {
			buffer: [32]u8
			_, conversion_error := exact_convert(
				Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}},
				Exact_Type{kind = .Int, size_bytes = 8, signed = true},
				buffer[:], scratch,
			)
			if conversion_error != .None {return 0, conversion_error}
		}
		if backing != 0 {
			if len(low) > 0 && low[0] == '-' {return 0, .Invalid_Value}
			low = "0"
		}
		measured, width_error := range_width(high, low, false, scratch)
		if width_error != .None {return 0, width_error}
		width = measured
	}
	if backing == 0 {
		if width > 128 {return 0, .Too_Small}
	} else {
		cover, cover_error := retained_bit_set_backing(artifact, backing, description)
		if cover_error != .None {return 0, cover_error}
		if width > cover {return 0, .Too_Small}
	}
	return append_type(data, Type_Info{kind = .Bit_Set, elem_a = element, elem_b = backing, count = width, retained_bit_set = true})
}
