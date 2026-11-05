package semantic

import "core:mem"

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_constant_utf16_cstring :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.type == 0 || operand.mode == .Constant && (operand.exact == 0 || u64(operand.exact) > u64(len(data.values))) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.mode != .Constant || data.values[int(operand.exact) - 1].value.kind != .String {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None || argument.span.end < argument.span.start ||
		   argument.span.end - argument.span.start > u64(max(int)) {return {}, .Invalid_Value}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		type_name, rendered := render_member_type(data.artifact, operand.type, input.description, scratch)
		if !rendered {return {}, retained_uncovered_builtin(input, id, report)}
		spelling_buffer := make([]u8, max(1, int(argument.span.end - argument.span.start)), scratch)
		if spelling_buffer == nil {return {}, .Allocation_Failed}
		spelling, spelling_error := retained_simple_expression_text(input, first, spelling_buffer)
		if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if spelling_error != .None {return {}, spelling_error}
		if len(type_name) > max(int) - 128 || len(spelling) > max(int) - len(type_name) - 128 {return {}, .Too_Large}
		text := make([]u8, len(type_name) + len(spelling) + 128, scratch)
		if text == nil {return {}, .Allocation_Failed}
		at := copy(text, "'constant_utf16_cstring' expected a constant string value, got ")
		at += copy(text[at:], spelling)
		at += copy(text[at:], " of type ")
		at += copy(text[at:], type_name)
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument.span, message = string(text[:at])}
		if finding_error := retained_record_diagnostic(input.diagnostics, finding); finding_error != .None {return {}, finding_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	result_type: Type_ID
	if input.expected_type != 0 {
		basic, basic_error := retained_underlying_basic(data.artifact, input.expected_type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.typed == target.Basic_Kind.CString16 {result_type = input.expected_type}
	}
	if result_type == 0 {
		element, element_error := retained_typed_basic(data.artifact, .U16)
		if element_error != .None {return {}, element_error}
		result_type, error = artifact_multi_pointer(data.artifact, element)
		if error != .None {return {}, error}
	}
	return Retained_Operand{
		mode = .Value, type = result_type, provenance = {input.node, node.span}, utf16_cstring_source = operand.exact,
	}, .None
}

@(require_results)
retained_utf16_cstring_source :: proc(checker: Retained_Checker, operand: Retained_Operand, output: []u8) -> (int, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	id := operand.utf16_cstring_source
	if operand.mode != .Value || id == 0 || u64(id) > u64(len(data.values)) {return 0, .Invalid_Constant}
	value := data.values[int(id) - 1].value
	if value.kind != .String {return 0, .Invalid_Constant}
	if len(output) < len(value.string_value) {return 0, .Too_Small}
	copy(output, value.string_value)
	return len(value.string_value), .None
}
