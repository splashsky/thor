package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_byte_swap :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, arg: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = arg, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	info, info_error := type_info(data.artifact, operand.type)
	if info_error != .None {return {}, info_error}
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	base_info, base_info_error := type_info(data.artifact, base)
	if base_info_error != .None {return {}, base_info_error}
	if base_info.kind == .Enum || base_info.kind == .Bit_Set {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		size, _, size_error := retained_type_extent(data.artifact, operand.type, input.description)
		if size_error == .Invalid_Kind || size_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
		if size_error != .None {return {}, size_error}
		if size < 2 {return {}, retained_uncovered_builtin(input, id, report)}
		return Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}, .None
	}
	if info.kind == .SIMD {
		class, class_error := retained_value_class(data.artifact, info.elem_a)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class == .Float {return retained_builtin_bit_type_error(input, id, report, node, operand, true)}
		if class != .Bool && class != .Integer || operand.mode == .Constant {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		size, _, extent_error := retained_type_extent(data.artifact, operand.type, input.description)
		if extent_error == .Invalid_Kind || extent_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
		if extent_error != .None {return {}, extent_error}
		if size < 2 {return {}, retained_uncovered_builtin(input, id, report)}
		return Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}, .None
	}
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool && class != .Integer && class != .Float {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	type, default_error := retained_default_type(data.artifact, operand.type)
	if default_error != .None {return {}, default_error}
	_, convert_error := retained_convert_to_typed(nested, operand, type)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
	   convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	size, _, extent_error := retained_type_extent(data.artifact, type, input.description)
	if extent_error == .Invalid_Kind || extent_error == .Unresolved {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if extent_error != .None {return {}, extent_error}
	result := Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}
	if size >= 2 {return result, .None}
	basic, basic_error := retained_basic_info(data.artifact, type)
	if basic_error == .Invalid_Kind || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	if basic_error != .None {return {}, basic_error}
	name := retained_basic_spelling(basic)
	if name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	prefix := "Type passed to 'byte_swap' must be at least 2 bytes, got "
	suffix := " with size of 1"
	if len(name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
	buffer := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	at := copy(buffer, prefix)
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], suffix)
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = operand.provenance.span, message = string(buffer[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return result, .None
}
