package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
Retained_Foreign_Group_Check :: struct {
	declaration: syntax.Node_ID,
	require_results, local_require_results, is_static, is_export, internal_linkage, has_disabled, disabled, valid, uncovered: bool,
	thread_local: Retained_Foreign_Thread_Local,
	deferred_kind: Retained_Foreign_Deferred_Kind,
	deferred_procedure: Symbol_ID,
}

@(private="package", require_results)
retained_foreign_direct_members_collected :: proc(tree: syntax.Tree, child: syntax.Node_ID, block: syntax.Node_Ref, pending: ^Retained_Pending_Foreign) -> (bool, Error) {
	node, error := syntax.node(tree, child)
	if error != .None {return false, .Invalid_Value}
	declaration := child
	if node.kind == .Attributed_Declaration {
		list, list_error := syntax.first_child(tree, child)
		if list_error != .None || list == 0 {return false, .Invalid_Value}
		declaration, error = syntax.next_sibling(tree, list)
		if error != .None || declaration == 0 {return false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return false, .Invalid_Value}
	}
	if node.kind != .Foreign_Value_Declaration {return false, .None}
	_, _, _, count, supported, member_error := retained_foreign_value(tree, declaration)
	if member_error != .None {return false, member_error}
	if !supported {return false, .None}
	for ordinal in 0..<count {
		matches := 0
		for member in pending.members[:pending.member_count] {
			if member.block == block && member.declaration.declaration == declaration &&
			   member.declaration.value_index == ordinal {
				matches += 1
			}
		}
		if matches != 1 {return false, .None}
	}
	return true, .None
}

@(private="package", require_results)
retained_foreign_nonprocedure_diagnostic :: proc(input: Retained_Check_Input, member: Retained_Foreign_Member, report: ^Uncovered_Report) -> Error {
	if member.initializer == 0 {return .Invalid_Value}
	_, initializer, error := retained_builtin_unparen(input.tree, member.initializer)
	if error != .None {return error}
	description := ""
	#partial switch initializer.kind {
	case .Identifier_Expression:
		supported: bool
		description, supported, error = retained_directive_argument_description(input, initializer)
		if error != .None {return error}
		if !supported {description = "identifier"}
	case .Struct_Type:
		description = "struct type"
	case .Union_Type:
		description = "union type"
	case .Enum_Type:
		description = "enum type"
	case .Pointer_Type:
		description = "pointer type"
	case .Multi_Pointer_Type:
		description = "multi pointer type"
	case .Array_Type, .Slice_Type:
		description = "array type"
	case .Dynamic_Array_Type:
		description = "dynamic array type"
	case .Fixed_Dynamic_Array_Type:
		description = "fixed capacity dynamic array type"
	case .Map_Type:
		description = "map type"
	case .Matrix_Type:
		description = "matrix type"
	case .Bit_Set_Type:
		description = "bit set type"
	case .Bit_Field_Type:
		description = "bit field type"
	case .Distinct_Type:
		description = "distinct type"
	case .Helper_Type:
		description = "helper type"
	case .Procedure_Type:
		description = "procedure type"
	case:
		supported: bool
		description, supported, error = retained_directive_argument_description(input, initializer)
		if error != .None {return error}
		if !supported {return retained_uncovered_node(input, report)}
	}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	name, name_error := syntax.node(input.tree, member.name)
	if name_error != .None || name.kind != .Name {return .Invalid_Value}
	prefix := "Only procedures and variables are allowed to be in a foreign block, got "
	if len(description) > max(int) - len(prefix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(description), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], description)
	finding := diagnostic.Message{
		code = "SEM070", severity = .Error, primary = name.span, message = string(message[:at]),
	}
	notes: [1]string
	if initializer.kind == .Procedure_Type {
		notes[0] = "\tDid you forget to append '---' to the procedure?"
		finding.notes = notes[:]
	}
	if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {return diagnostic_error}
	return retained_uncovered_node(input, report)
}

@(require_results)
retained_check_foreign_block :: proc(input: Retained_Check_Input, pending: ^Retained_Pending_Foreign, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	if node.kind != .Foreign_Block_Declaration || !retained_pending_foreign_valid(pending) {
		return false, .Invalid_Value
	}
	block := syntax.Node_Ref{input.node, node.span}
	found := false
	for entry in pending.blocks[:pending.block_count] {
		if entry.block != block || entry.scope != input.scope {continue}
		if found {return false, .Invalid_Value}
		found = true
	}
	if !found {return false, retained_uncovered_node(input, report)}
	body, matched, body_error := retained_foreign_block(input.tree, input.node)
	if body_error != .None {return false, body_error}
	if !matched {return false, .Invalid_Value}
	for conditional in pending.whens[:pending.when_count] {
		if conditional.block != block {continue}
		if conditional.scope != input.scope {return false, .Invalid_Scope}
		if !conditional.complete {
			uncovered := input
			uncovered.node = conditional.conditional.id
			return false, retained_uncovered_node(uncovered, report)
		}
	}
	child, child_error := syntax.first_child(input.tree, body)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(input.tree, child)
		if part_error != .None {return false, .Invalid_Value}
		if part.kind == .When_Statement {
			conditional := syntax.Node_Ref{child, part.span}
			matched_when := false
			for entry in pending.whens[:pending.when_count] {
				if entry.scope != input.scope || entry.block != block || entry.conditional != conditional {continue}
				if matched_when {return false, .Invalid_Value}
				matched_when = true
				if !entry.complete {
					uncovered := input
					uncovered.node = child
					return false, retained_uncovered_node(uncovered, report)
				}
			}
			if !matched_when {
				uncovered := input
				uncovered.node = child
				return false, retained_uncovered_node(uncovered, report)
			}
		} else if part.kind != .Empty_Statement {
			collected, collected_error := retained_foreign_direct_members_collected(input.tree, child, block, pending)
			if collected_error != .None {return false, collected_error}
			if !collected {
				uncovered := input
				uncovered.node = child
				return false, retained_uncovered_node(uncovered, report)
			}
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	attributes, valid, attributes_error := retained_check_foreign_block_attributes(input, report)
	if attributes_error != .None {return false, attributes_error}
	block_valid := valid
	groups := make([]Retained_Foreign_Group_Check, pending.member_count, input.scratch)
	if len(groups) != pending.member_count {return false, .Allocation_Failed}
	defer if groups != nil {delete(groups, input.scratch)}
	group_count := 0
	library_checked, library_valid := false, true
	library_symbol := Symbol_ID(0)
	uncovered := false
	data := (^Retained_Checker_Data)(input.checker)
	for record in pending.members[:pending.member_count] {
		if record.block != block {continue}
		diagnostic_start := 0
		if input.diagnostics != nil {diagnostic_start = input.diagnostics.message_count}
		member_input := input
		member_input.node = record.declaration.declaration
		member, member_error := retained_foreign_registered_member(member_input, record.declaration.symbol, report)
		if member_error == .Uncovered_Construct {uncovered = true; continue}
		if member_error != .None {return false, member_error}
		if member.block != block.id || member.declaration.collected != record.declaration {return false, .Invalid_Value}
		if member.kind == .Constant || member.kind == .Type_Name {
			diagnostic_error := retained_foreign_nonprocedure_diagnostic(member_input, member, report)
			if diagnostic_error == .Uncovered_Construct {uncovered = true; continue}
			return false, diagnostic_error
		}
		if !library_checked {
			library, library_error := retained_check_foreign_member_library(member_input, record.declaration.symbol, report)
			if library_error != .None {return false, library_error}
			library_checked, library_valid = true, library.valid
			library_symbol = library.library
			if !library_valid {valid = false}
		}
		group_index := -1
		for group, index in groups[:group_count] {
			if group.declaration == member_input.node {group_index = index; break}
		}
		if group_index < 0 {
			if record.declaration.value_index != 0 {
				declaration, declaration_error := syntax.node(input.tree, member_input.node)
				if declaration_error != .None {return false, .Invalid_Value}
				parent, parent_error := syntax.node(input.tree, declaration.parent)
				if parent_error != .None {return false, .Invalid_Value}
				if parent.kind == .Attributed_Declaration {uncovered = true; continue}
			}
			group_index = group_count
			group_count += 1
			group := &groups[group_index]
			group.declaration = member_input.node
			group.require_results, group.valid, member_error = retained_foreign_member_attributes(
				member_input, member, attributes, group, report,
			)
			if member_error == .Uncovered_Construct {group.uncovered, uncovered = true, true; continue}
			if member_error != .None {return false, member_error}
			if member.kind == .Variable {
				model, thread_valid, thread_error := retained_check_foreign_variable_thread_local(member_input, record.declaration.symbol, report)
				if thread_error == .Uncovered_Construct {group.uncovered, uncovered = true, true; continue}
				if thread_error != .None {return false, thread_error}
				group.thread_local = model
				group.valid = group.valid && thread_valid
			}
			if !group.valid {valid = false}
		}
		group := groups[group_index]
		if group.uncovered {uncovered = true; continue}
		member_valid := group.valid && library_valid && block_valid
		if group.is_static {
			name, name_error := syntax.node(input.tree, member.name)
			if name_error != .None || name.kind != .Name {return false, .Invalid_Value}
			if input.diagnostics == nil {return false, retained_uncovered_node(member_input, report)}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM070", severity = .Error, primary = name.span,
				message = "@(static) is not supported for global variables, nor required",
			}); diagnostic_error != .None {return false, diagnostic_error}
			valid, member_valid = false, false
		}
		member_type := Type_ID(0)
		if member.kind == .Procedure {
			body_valid, member_body_error := retained_check_foreign_procedure_body(member_input, record.declaration.symbol, report)
			if member_body_error == .Uncovered_Construct {uncovered = true; continue}
			if member_body_error != .None {return false, member_body_error}
			if !body_valid {valid, member_valid = false, false}
			if group.internal_linkage {
				name, name_error := syntax.node(input.tree, member.name)
				if name_error != .None || name.kind != .Name {return false, .Invalid_Value}
				if input.diagnostics == nil {return false, retained_uncovered_node(member_input, report)}
				if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM070", severity = .Error, primary = name.span,
					message = "A foreign procedure may not have an \"internal\" linkage",
				}); diagnostic_error != .None {return false, diagnostic_error}
				valid, member_valid = false, false
			}
			if group.is_export {
				signature, signature_error := retained_foreign_procedure_signature(member_input, member, report)
				if signature_error == .Uncovered_Construct {uncovered = true; continue}
				if signature_error != .None {return false, signature_error}
				signature_node, signature_node_error := syntax.node(input.tree, signature)
				if signature_node_error != .None {return false, .Invalid_Value}
				if input.diagnostics == nil {return false, retained_uncovered_node(member_input, report)}
				if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM070", severity = .Error, primary = signature_node.span,
					message = "A foreign procedure cannot have an 'export' tag",
				}); diagnostic_error != .None {return false, diagnostic_error}
				valid, member_valid = false, false
			}
			member_type, member_error = retained_prepare_foreign_procedure(member_input, record.declaration.symbol, attributes, report)
			if member_error == .Uncovered_Construct {uncovered = true; continue}
			if member_error != .None {return false, member_error}
			if group.has_disabled {
				result, result_error := procedure_result_type(data.artifact, member_type)
				if result_error != .None {return false, result_error}
				if result != 0 {
					name, name_error := syntax.node(input.tree, member.name)
					if name_error != .None || name.kind != .Name {return false, .Invalid_Value}
					if input.diagnostics == nil {return false, retained_uncovered_node(member_input, report)}
					if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
						code = "SEM070", severity = .Error, primary = name.span,
						message = "Procedure with the 'disabled' attribute may not have any return values",
					}); diagnostic_error != .None {return false, diagnostic_error}
					valid, member_valid = false, false
				}
				if group.disabled {
					uncovered_error := retained_uncovered_node(member_input, report)
					if uncovered_error != .Uncovered_Construct {return false, uncovered_error}
					uncovered = true
					continue
				}
			}
			if group.local_require_results {
				result, result_error := procedure_result_type(data.artifact, member_type)
				if result_error != .None {return false, result_error}
				if result == 0 {
					signature, signature_error := retained_foreign_procedure_signature(member_input, member, report)
					if signature_error == .Uncovered_Construct {uncovered = true; continue}
					if signature_error != .None {return false, signature_error}
					signature_node, signature_node_error := syntax.node(input.tree, signature)
					if signature_node_error != .None {return false, .Invalid_Value}
					if input.diagnostics == nil {return false, retained_uncovered_node(member_input, report)}
					if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
						code = "SEM070", severity = .Error, primary = signature_node.span,
						message = "'require_results' is not needed on a procedure with no results",
					}); diagnostic_error != .None {return false, diagnostic_error}
					valid, member_valid = false, false
				}
			}
		} else if member.kind == .Variable {
			initializer_valid, initializer_error := retained_check_foreign_variable_initializer(member_input, record.declaration.symbol, report)
			if initializer_error == .Uncovered_Construct {uncovered = true; continue}
			if initializer_error != .None {return false, initializer_error}
			if !initializer_valid {valid, member_valid = false, false}
			member_type, member_error = retained_prepare_foreign_variable_type(member_input, record.declaration.symbol, report)
			if member_error == .Uncovered_Construct {uncovered = true; continue}
			if member_error != .None {return false, member_error}
		} else {
			return false, .Invalid_Kind
		}
		name, link_valid, link_error := retained_check_foreign_member_link_name(member_input, record.declaration.symbol, attributes, report)
		if link_error == .Uncovered_Construct {uncovered = true; continue}
		if link_error != .None {return false, link_error}
		if !link_valid {valid, member_valid = false, false}
		if input.diagnostics != nil && input.diagnostics.message_count != diagnostic_start {
			valid, member_valid = false, false
		}
		if member_valid {
			deferred_error := retained_check_foreign_deferred(member_input, record.declaration.symbol, member_type, group.deferred_procedure, group.deferred_kind, report)
			if deferred_error == .Uncovered_Construct {uncovered = true; continue}
			if deferred_error != .None {return false, deferred_error}
			facts := Retained_Foreign_Entity_Attributes{
				link_name = name, library = library_symbol, require_results = group.require_results, thread_local = group.thread_local,
				deferred_kind = group.deferred_kind, deferred_procedure = group.deferred_procedure,
			}
			if registration_error := retained_register_foreign_entity(input.checker, record.declaration.symbol, member_type, facts); registration_error != .None {
				return false, registration_error
			}
		}
	}
	if uncovered {return false, .Uncovered_Construct}
	return valid, .None
}
