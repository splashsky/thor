package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"

Retained_Target_Feature_Mode :: enum {
	Unknown,
	Default,
	Default_Strict,
}

Retained_Procedure_Features :: struct {
	required, enabled: Exact_ID,
	disabled: bool,
}

@(private="package", require_results)
retained_feature_attribute_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, prefix, value, suffix: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if len(prefix) > max(int) - len(value) || len(suffix) > max(int) - len(prefix) - len(value) {return .Too_Large}
	buffer := make([]u8, len(prefix) + len(value) + len(suffix), input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	at := copy(buffer, prefix)
	at += copy(buffer[at:], value)
	at += copy(buffer[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM039", severity = .Error, primary = span, message = string(buffer[:at]),
	})
}

@(private="package", require_results)
retained_feature_attribute_value :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, report: ^Uncovered_Report) -> (Exact_ID, bool, Error) {
	value := syntax.Node_ID(0)
	if !single {
		operator, operator_error := syntax.next_sibling(input.tree, name)
		if operator_error != .None {return 0, false, .Invalid_Value}
		if operator != 0 {
			node, node_error := syntax.node(input.tree, operator)
			value, operator_error = syntax.next_sibling(input.tree, operator)
			if node_error != .None || node.kind != .Operator || operator_error != .None || value == 0 {
				return 0, false, .Invalid_Value
			}
			if u64(node.tokens.end) != u64(node.tokens.start) + 1 {return 0, false, .Invalid_Value}
			token, token_error := syntax.token(input.tree, node.tokens.start)
			if token_error != .None || token.kind != .Assign || token.span != node.span {return 0, false, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, value)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
		}
	}
	if value == 0 {return 0, false, .None}
	region, region_error := syntax.node(input.tree, value)
	expression, expression_error := syntax.first_child(input.tree, value)
	if region_error != .None || region.kind != .Value_Region || expression_error != .None || expression == 0 {
		return 0, false, .Invalid_Value
	}
	next, next_error := syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
	expression_node, node_error := syntax.node(input.tree, expression)
	if node_error != .None {return 0, false, .Invalid_Value}
	if expression_node.kind != .Literal_Expression {return 0, false, retained_uncovered_node(input, report)}
	if u64(expression_node.tokens.end) != u64(expression_node.tokens.start) + 1 {return 0, false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, expression_node.tokens.start)
	if token_error != .None {return 0, false, .Invalid_Value}
	#partial switch token.kind {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
		if input.text_reader.decode == nil {return 0, false, retained_uncovered_node(input, report)}
	case .Integer, .Float, .Imaginary:
		if input.number_reader.decode == nil {return 0, false, retained_uncovered_node(input, report)}
	case: return 0, false, retained_uncovered_node(input, report)
	}
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	nested := input
	nested.node, nested.expected_type = expression, 0
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return 0, false, check_error}
	if input.diagnostics != nil && input.diagnostics.message_count != before {
		return 0, false, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return 0, false, retained_uncovered_node(input, report)
	}
	if data.values[int(operand.exact) - 1].value.kind != .String {return 0, false, .None}
	return operand.exact, true, .None
}

@(require_results)
retained_check_procedure_feature_attributes :: proc(input: Retained_Check_Input, mode: Retained_Target_Feature_Mode, report: ^Uncovered_Report) -> (result: Retained_Procedure_Features, valid: bool, error: Error) {
	node, node_error := retained_check_node(input, report)
	if node_error != .None {return {}, false, node_error}
	if node.kind != .Attributed_Declaration || input.retention_owner == 0 {return {}, false, .Invalid_Value}
	if input.enclosing_procedure != 0 || input.foreign_syntax {return {}, false, retained_uncovered_node(input, report)}
	if mode != .Unknown && mode != .Default && mode != .Default_Strict {return {}, false, .Invalid_Value}
	if mode != .Unknown && !target.valid_description(input.description) {return {}, false, retained_uncovered_node(input, report)}
	if mode != .Unknown && input.description.feature_overrides != "" {return {}, false, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	entry: Retained_Declaration
	found := false
	for candidate in data.declarations {
		if candidate.collected.symbol != input.retention_owner {continue}
		if found {return {}, false, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.file_scope != input.scope || entry.declaring_scope != input.scope ||
	   entry.collected.file != node.span.file || entry.collected.value_index != 0 || node.parent != 1 {
		return {}, false, retained_uncovered_node(input, report)
	}
	kind, kind_error := symbol_kind(data.artifact, input.retention_owner)
	if kind_error != .None {return {}, false, kind_error}
	if kind != .Procedure {return {}, false, retained_uncovered_node(input, report)}
	matching_file := false
	for file in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if matching_file {return {}, false, .Invalid_Value}
		if file.scope != input.scope || file.tree != input.tree || file.snapshot != input.snapshot {
			return {}, false, retained_uncovered_node(input, report)
		}
		matching_file = true
	}
	if !matching_file {return {}, false, retained_uncovered_node(input, report)}
	list, list_error := syntax.first_child(input.tree, input.node)
	if list_error != .None || list == 0 {return {}, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	declaration, declaration_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   declaration_error != .None || declaration != entry.collected.declaration {return {}, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, declaration)
	if next_error != .None || next != 0 {return {}, false, .Invalid_Value}
	first, first_error := syntax.first_child(input.tree, declaration)
	if first_error != .None || first == 0 {return {}, false, .Invalid_Value}
	name_node, name_error := syntax.node(input.tree, first)
	region, region_error := syntax.next_sibling(input.tree, first)
	if name_error != .None || name_node.kind != .Name || region_error != .None || region == 0 {
		return {}, false, .Invalid_Value
	}
	region_node, region_node_error := syntax.node(input.tree, region)
	after, after_error := syntax.next_sibling(input.tree, region)
	if region_node_error != .None || after_error != .None {return {}, false, .Invalid_Value}
	if region_node.kind != .Value_Region || after != 0 {return {}, false, retained_uncovered_node(input, report)}
	owner, owner_error := symbol_info(data.artifact, input.retention_owner)
	if owner_error != .None {return {}, false, owner_error}
	if owner.span != name_node.span {return {}, false, retained_uncovered_node(input, report)}
	type_node := syntax.Node_ID(0)
	value_node, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
	if value_error != .None {return {}, false, value_error}
	value, value_node_error := syntax.node(input.tree, value_node)
	if value_node_error != .None {return {}, false, .Invalid_Value}
	if type_node != 0 || value.kind != .Procedure_Expression {return {}, false, retained_uncovered_node(input, report)}

	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, false, .Invalid_Value}
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := 0, 0, 0, 0
	if sink != nil {
		message_count, label_count, note_count, text_count = sink.message_count, sink.label_count, sink.note_count, sink.text_count
	}
	completed := false
	defer if !completed && sink != nil {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
	}
	seen_required, seen_enabled := false, false
	valid = true
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return {}, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group || operator_error != .None || operator == 0 {
			return {}, false, .Invalid_Value
		}
		group_operator, group_operator_error := syntax.node(input.tree, operator)
		if group_operator_error != .None || group_operator.kind != .Operator ||
		   u64(group_operator.tokens.end) != u64(group_operator.tokens.start) + 1 {return {}, false, .Invalid_Value}
		group_token, group_token_error := syntax.token(input.tree, group_operator.tokens.start)
		if group_token_error != .None || group_token.kind != .At || group_token.span != group_operator.span {
			return {}, false, .Invalid_Value
		}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return {}, false, .Invalid_Value}
		after_group, after_group_error := syntax.next_sibling(input.tree, contents)
		if after_group_error != .None || after_group != 0 {return {}, false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return {}, false, .Invalid_Value}
		single := contents_node.kind == .Name
		element := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return {}, false, retained_uncovered_node(input, report)}
			element, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return {}, false, .Invalid_Value}
		}
		for element != 0 {
			element_node, element_error := syntax.node(input.tree, element)
			if element_error != .None {return {}, false, .Invalid_Value}
			name := element
			if !single {
				if element_node.kind != .Attribute_Entry {return {}, false, .Invalid_Value}
				name, element_error = syntax.first_child(input.tree, element)
				if element_error != .None || name == 0 {return {}, false, .Invalid_Value}
			}
			attribute, attribute_error := syntax.node(input.tree, name)
			if attribute_error != .None || attribute.kind != .Name || attribute.span.file != view.file ||
			   attribute.span.end < attribute.span.start || attribute.span.end > u64(len(view.text)) {
				return {}, false, .Invalid_Value
			}
			if u64(attribute.tokens.end) != u64(attribute.tokens.start) + 1 {return {}, false, .Invalid_Value}
			name_token, name_token_error := syntax.token(input.tree, attribute.tokens.start)
			if name_token_error != .None || name_token.kind != .Identifier || name_token.span != attribute.span {
				return {}, false, .Invalid_Value
			}
			spelling := view.text[int(attribute.span.start):int(attribute.span.end)]
			required := spelling == "require_target_feature"
			if !required && spelling != "enable_target_feature" {return {}, false, retained_uncovered_node(input, report)}
			duplicate := seen_required if required else seen_enabled
			if required {seen_required = true} else {seen_enabled = true}
			if duplicate {
				if diagnostic_error := retained_attribute_diagnostic(input, element_node.span, spelling, true, false); diagnostic_error != .None {
					return {}, false, retained_uncovered_node(input, report) if diagnostic_error == .Uncovered_Construct else diagnostic_error
				}
				valid = false
			} else {
				exact, is_string, exact_error := retained_feature_attribute_value(input, name, single, report)
				if exact_error != .None {return {}, false, exact_error}
				if !is_string {
					if diagnostic_error := retained_feature_attribute_error(input, report, element_node.span, "Expected a string value for '", spelling, "'"); diagnostic_error != .None {
						return {}, false, diagnostic_error
					}
					valid = false
				} else if required {
					result.required = exact
				} else {
					result.enabled = exact
				}
			}
			if single {break}
			element, element_error = syntax.next_sibling(input.tree, element)
			if element_error != .None {return {}, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return {}, false, .Invalid_Value}
	}
	required_text, enabled_text := "", ""
	if result.required != 0 {required_text = data.values[int(result.required) - 1].value.string_value}
	if result.enabled != 0 {enabled_text = data.values[int(result.enabled) - 1].value.string_value}
	if len(required_text) == 0 {result.required = 0}
	if len(enabled_text) == 0 {result.enabled = 0}
	if len(required_text) != 0 || len(enabled_text) != 0 {
		if mode == .Unknown {return {}, false, retained_uncovered_node(input, report)}
		if len(required_text) != 0 && len(enabled_text) != 0 {
			span := name_node.span
			span.end = span.start
			if diagnostic_error := retained_feature_attribute_error(input, report, span, "A procedure cannot have both @(require_target_feature=\"...\") and @(enable_target_feature=\"...\")", "", ""); diagnostic_error != .None {
				return {}, false, diagnostic_error
			}
			valid = false
		}
		if mode == .Default_Strict && len(enabled_text) != 0 {
			result.required, result.enabled = result.enabled, 0
			required_text, enabled_text = enabled_text, ""
		}
		text := required_text if len(required_text) != 0 else enabled_text
		ok, invalid := target.target_feature_valid_globally(text)
		if !ok {
			for byte, i in invalid {
				if byte == 0 {invalid = invalid[:i]; break}
			}
			prefix := "Required target feature '" if len(required_text) != 0 else "Procedure enabled target feature '"
			span := name_node.span
			span.end = span.start
			if diagnostic_error := retained_feature_attribute_error(input, report, span, prefix, invalid, "' is not a valid target feature"); diagnostic_error != .None {
				return {}, false, diagnostic_error
			}
			valid = false
		} else if len(required_text) != 0 {
			result.disabled = !target.target_feature_enabled(input.description, required_text)
		}
	}
	if !valid {result = {}}
	completed = true
	return result, valid, .None
}
