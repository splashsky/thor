package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Deferred_Procedure :: struct {
	owner, target: Symbol_ID,
	signature: Type_ID,
	kind: Retained_Foreign_Deferred_Kind,
}

@(private="package", require_results)
retained_deferred_target_operand :: proc(input: Retained_Check_Input, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	value, error := retained_resolved_entity(input.checker, symbol)
	if error != .Unresolved {return value, error}
	data := (^Retained_Checker_Data)(input.checker)
	for entry in data.declarations {
		if entry.collected.symbol != symbol {continue}
		if entry.state != .Resolved || entry.operand.mode != .Value || entry.operand.symbol != symbol {
			return {}, .Unresolved
		}
		kind, kind_error := symbol_kind(data.artifact, symbol)
		type, type_error := symbol_type(data.artifact, symbol)
		if kind_error != .None {return {}, kind_error}
		if type_error != .None {return {}, type_error}
		if kind != .Procedure || type == 0 || type != entry.operand.type {return {}, .Invalid_Value}
		return entry.operand, .None
	}
	return {}, .Unresolved
}

@(private="package", require_results)
retained_record_deferred_procedure :: proc(input: Retained_Check_Input, signature: Type_ID, deferred: Retained_Deferred_Procedure) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	if deferred.owner == 0 || deferred.target == 0 || deferred.kind == .None || signature == 0 {return .Invalid_Value}
	for previous in data.deferred_procedures {
		if previous.owner != deferred.owner {continue}
		if previous.target != deferred.target || previous.kind != deferred.kind {return .Invalid_Value}
		equal, equal_error := types_equal(data.artifact, previous.signature, signature)
		if equal_error != .None {return equal_error}
		return .None if equal else .Invalid_Value
	}
	if data.deferred_procedures == nil {
		entries, allocation_error := make([dynamic]Retained_Deferred_Procedure, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.deferred_procedures = entries
	}
	if len(data.deferred_procedures) == max(int) {return .Too_Large}
	if reserve(&data.deferred_procedures, len(data.deferred_procedures) + 1) != nil {return .Allocation_Failed}
	record := deferred
	record.signature = signature
	append(&data.deferred_procedures, record)
	return .None
}

@(private="package")
retained_conditional_call :: proc(input: Retained_Check_Input) -> (bool, Error) {
	if input.conditional_call_root == 0 || input.tree != input.conditional_call_tree {return false, .None}
	current := input.node
	for current != 0 {
		if current == input.conditional_call_root {return true, .None}
		node, error := syntax.node(input.tree, current)
		if error != .None {return false, .Invalid_Value}
		current = node.parent
	}
	return false, .None
}

@(private="package")
retained_deferred_free_call :: proc(input: Retained_Check_Input, callee: Retained_Operand) -> (bool, Error) {
	if callee.symbol == 0 || callee.mode != .Value {return false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	kind, kind_error := symbol_kind(data.artifact, callee.symbol)
	if kind_error != .None {return false, kind_error}
	if kind != .Procedure {return false, .None}
	registered, registered_error := retained_deferred_target_operand(input, callee.symbol)
	if registered_error == .Unresolved {return false, .None}
	if registered_error != .None {return false, registered_error}
	if registered.mode != callee.mode || registered.type != callee.type {return false, .None}
	facts, foreign_error := retained_foreign_entity_attributes(input.checker, callee.symbol)
	if foreign_error == .None {return facts.deferred_kind == .None, .None}
	if foreign_error != .Unresolved && foreign_error != .Invalid_Kind {return false, foreign_error}
	entry: Retained_Declaration
	found := false
	for candidate in data.declarations {
		if candidate.collected.symbol != callee.symbol {continue}
		if found {return false, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.variable {return false, .None}
	file: Retained_Declaration_File
	found = false
	for candidate in input.declaration_files {
		if candidate.file != entry.collected.file {continue}
		if found {return false, .Invalid_Value}
		file, found = candidate, true
	}
	if !found || file.scope != entry.file_scope || entry.declaring_scope != file.scope {return false, .None}
	view, view_error := source.view(file.snapshot)
	if view_error != .None || view.file != file.file {return false, .Invalid_Value}
	nested := input
	nested.tree, nested.snapshot, nested.scope = file.tree, file.snapshot, file.scope
	nested.node = entry.collected.declaration
	proof_report: Uncovered_Report
	type_node: syntax.Node_ID
	value, value_error := retained_declaration_value_node(nested, entry.collected, &type_node, &proof_report)
	if value_error == .Uncovered_Construct {return false, .None}
	if value_error != .None {return false, value_error}
	if type_node != 0 {return false, .None}
	_, _, procedure_error := retained_procedure_value(nested, value, &proof_report)
	if procedure_error == .Uncovered_Construct {return false, .None}
	if procedure_error != .None {return false, procedure_error}
	declaration, declaration_error := syntax.node(file.tree, entry.collected.declaration)
	if declaration_error != .None || declaration.span.file != file.file {return false, .Invalid_Value}
	name, name_error := syntax.first_child(file.tree, entry.collected.declaration)
	if name_error != .None || name == 0 {return false, .Invalid_Value}
	name_node, name_node_error := syntax.node(file.tree, name)
	if name_node_error != .None || name_node.span.file != file.file ||
	   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
		return false, .Invalid_Value
	}
	name_text, symbol_error := symbol_name(data.artifact, callee.symbol)
	if symbol_error != .None {return false, symbol_error}
	if name_text != view.text[int(name_node.span.start):int(name_node.span.end)] {return false, .None}
	if declaration.parent == 1 {return true, .None}
	parent, parent_error := syntax.node(file.tree, declaration.parent)
	if parent_error != .None {return false, .Invalid_Value}
	if entry.conditional_selected && parent.kind == .Block_Statement {return true, .None}
	if parent.kind != .Attributed_Declaration || parent.parent != 1 && !entry.conditional_selected {return false, .None}
	list, list_error := syntax.first_child(file.tree, declaration.parent)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, list_node_error := syntax.node(file.tree, list)
	after_list, after_list_error := syntax.next_sibling(file.tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   after_list_error != .None || after_list != entry.collected.declaration {return false, .None}
	after_declaration, after_declaration_error := syntax.next_sibling(file.tree, after_list)
	if after_declaration_error != .None || after_declaration != 0 {return false, .Invalid_Value}
	group, group_error := syntax.first_child(file.tree, list)
	if group_error != .None {return false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(file.tree, group)
		operator, operator_error := syntax.first_child(file.tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group || operator_error != .None || operator == 0 {
			return false, .Invalid_Value
		}
		contents, contents_error := syntax.next_sibling(file.tree, operator)
		if contents_error != .None || contents == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(file.tree, contents)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(file.tree, contents)
		if contents_node_error != .None {return false, .Invalid_Value}
		single := contents_node.kind == .Name
		element := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, .None}
			element, contents_error = syntax.first_child(file.tree, contents)
			if contents_error != .None {return false, .Invalid_Value}
		}
		for element != 0 {
			attribute_name := element
			if !single {
				element_node, element_error := syntax.node(file.tree, element)
				if element_error != .None || element_node.kind != .Attribute_Entry {return false, .Invalid_Value}
				attribute_name, element_error = syntax.first_child(file.tree, element)
				if element_error != .None || attribute_name == 0 {return false, .Invalid_Value}
			}
			attribute, attribute_error := syntax.node(file.tree, attribute_name)
			if attribute_error != .None || attribute.kind != .Name || attribute.span.file != file.file ||
			   attribute.span.end < attribute.span.start || attribute.span.end > u64(len(view.text)) {
				return false, .Invalid_Value
			}
			spelling := view.text[int(attribute.span.start):int(attribute.span.end)]
			if spelling == "deferred" || len(spelling) >= 9 && spelling[:9] == "deferred_" {return false, .None}
			if single {break}
			element, contents_error = syntax.next_sibling(file.tree, element)
			if contents_error != .None {return false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(file.tree, group)
		if group_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}
