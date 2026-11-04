package semantic

import "../diagnostic"
import "../syntax"
import "../target"
import "core:mem"

@(private="package")
retained_builtin_type_field :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	first_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = first, 0
	operand: Retained_Operand
	error: Error
	if retained_is_expression(first_node.kind) {
		operand, error = check_retained_expression(nested, report)
	} else {
		operand.type, error = retained_resolve_type(nested, report)
		operand.mode = .Type
	}
	if error != .None {return {}, error}
	if operand.mode != .Type || operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	type, type_error := retained_resolve_type(nested, report)
	if type_error != .None {return {}, type_error}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind != .Struct || !info.retained_struct || info.retained_soa {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested.node = second
	field, field_error := check_retained_expression(nested, report)
	if field_error != .None {return {}, field_error}
	if field.mode == .Invalid || field.mode == .No_Value || field.mode == .Builtin ||
	   field.mode == .Type || field.mode == .Procedure_Group || field.mode == .Generic_Record || field.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	field_type, field_type_error := retained_underlying_type(data.artifact, field.type)
	if field_type_error != .None {return {}, field_type_error}
	field_info, field_info_error := type_info(data.artifact, field_type)
	if field_info_error != .None {return {}, field_info_error}
	if field_info.kind == .Tuple || field_info.kind == .Poly {return {}, retained_uncovered_builtin(input, id, report)}
	basic := retained_legacy_basic(field_info)
	is_string := field_info.kind == .Basic && field_info.basic.untyped == .String ||
		basic == .String || basic == .String16 || basic == .CString || basic == .CString16
	value: Exact_Value
	if field.mode == .Constant && field.exact == 0 {return {}, .Invalid_Constant}
	if field.exact != 0 {
		if u64(field.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		value = data.values[int(field.exact) - 1].value
	}
	if !is_string || field.mode != .Constant || value.kind != .String {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = field.provenance.span, message = "Expected a constant string for field argument"}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	selection, selection_error := retained_lookup_field(data.artifact, type, value.string_value, input.description, input.scratch)
	if selection_error == .Unresolved {
		if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field) {return retained_builtin_boolean(input, node, false)}
		return retained_builtin_missing_type_field(input, id, report, node, field, info, value.string_value)
	}
	if selection_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if selection_error != .None {return {}, selection_error}
	defer delete(selection.path, input.scratch)
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field) {return retained_builtin_boolean(input, node, true)}
	symbol, symbol_error := symbol_info(data.artifact, selection.field)
	if symbol_error != .None {return {}, symbol_error}
	if symbol.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	return Retained_Operand{mode = .Type, type = symbol.type, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_missing_type_field :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, field: Retained_Operand, info: Type_Info, name: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	for b in transmute([]u8)name {
		if b == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	field_count := 0
	for symbol in artifact.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {continue}
		field_count += 1
		if member_name(artifact, symbol) == "" {return {}, retained_uncovered_builtin(input, id, report)}
		canonical, canonical_error := type_identity(data.artifact, symbol.type)
		if canonical_error != .None {return {}, canonical_error}
		field_info, field_error := type_info(data.artifact, canonical)
		if field_error != .None {return {}, field_error}
		if field_info.kind != .Basic || field_info.basic.untyped != .Invalid {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	if field_count > 16 {return {}, retained_uncovered_builtin(input, id, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling, ok := render_member_struct(data.artifact, info, input.description, scratch, 0)
	if !ok {return {}, retained_uncovered_builtin(input, id, report)}
	if len(spelling) > max(int) - 32 || len(name) > max(int) - len(spelling) - 32 {return {}, .Too_Large}
	text := make([]u8, len(name) + len(spelling) + 32, scratch)
	if text == nil {return {}, .Allocation_Failed}
	at := copy(text, "'")
	at += copy(text[at:], name)
	at += copy(text[at:], "' is not a field of type ")
	at += copy(text[at:], spelling)
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = field.provenance.span, message = string(text[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
