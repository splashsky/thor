package semantic

import "../source"
import "../syntax"
import "../target"

@(private="package", require_results)
retained_decl_type_shape :: proc(tree: syntax.Tree, expression: syntax.Node_ID, distinct_node: ^syntax.Node_ID = nil, nested_distinct: ^[dynamic]syntax.Node_ID = nil) -> (syntax.Node_ID, bool, Error) {
	if distinct_node != nil && distinct_node^ != 0 || nested_distinct != nil && len(nested_distinct^) != 0 {return 0, false, .Invalid_Value}
	current := expression
	nominal := false
	helper_seen, distinct_seen := false, false
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return 0, false, .Invalid_Value}
		#partial switch node.kind {
		case .Parenthesized_Expression:
			first, first_error := syntax.first_child(tree, current)
			if first_error != .None || first == 0 {return 0, false, .Invalid_Value}
			next, next_error := syntax.next_sibling(tree, first)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			current = first
		case .Helper_Type:
			helper_seen = true
			hash, hash_error := syntax.first_child(tree, current)
			if hash_error != .None || hash == 0 {return 0, false, .Invalid_Value}
			hash_node, hash_node_error := syntax.node(tree, hash)
			name, name_error := syntax.next_sibling(tree, hash)
			if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {
				return 0, false, .Invalid_Value
			}
			name_node, name_node_error := syntax.node(tree, name)
			child, child_error := syntax.next_sibling(tree, name)
			if name_node_error != .None || name_node.kind != .Name || child_error != .None || child == 0 {
				return 0, false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(tree, child)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			current = child
		case .Distinct_Type:
			if distinct_node != nil && distinct_node^ == 0 {distinct_node^ = current}
			if nested_distinct != nil && (helper_seen || distinct_seen) {
				if append(nested_distinct, current) != 1 {return 0, false, .Allocation_Failed}
			}
			distinct_seen = true
			operator, operator_error := syntax.first_child(tree, current)
			if operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(tree, operator)
			child, child_error := syntax.next_sibling(tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || child_error != .None || child == 0 {
				return 0, false, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(tree, child)
			if next_error != .None || next != 0 {return 0, false, .Invalid_Value}
			nominal = true
			current = child
		case .Struct_Type, .Union_Type, .Enum_Type, .Procedure_Type, .Bit_Field_Type:
			return current, true, .None
		case:
			return current, nominal, .None
		}
	}
}

@(private="package", require_results)
retained_decl_type_allowed :: proc(artifact: Artifact, base: Type_ID) -> (bool, Error) {
	underlying, error := retained_underlying_type(artifact, base)
	if error != .None {return false, error}
	info, info_error := type_info(artifact, underlying)
	if info_error != .None {return false, info_error}
	if info.kind == .Any || info.kind == .Typeid {return false, .None}
	if info.kind == .Basic {
		if info.basic.untyped != .Invalid || info.basic.typed == .Invalid {return false, .Invalid_Kind}
		return info.basic.typed != .Any && info.basic.typed != .Typeid, .None
	}
	if info.kind == .Invalid || info.kind == .Void || info.kind == .Poly {return false, .Invalid_Kind}
	return true, .None
}

@(private="package")
retained_type_constructor :: proc "contextless" (kind: syntax.Kind) -> bool {
	#partial switch kind {
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Dynamic_Array_Type,
	     .Fixed_Dynamic_Array_Type, .Map_Type, .Struct_Type, .Union_Type, .Enum_Type,
	     .Procedure_Type, .Matrix_Type, .Bit_Set_Type, .Bit_Field_Type, .Type_Directive,
	     .Polymorphic_Type, .Typeid_Specialization:
		return true
	}
	return false
}

@(private="package", require_results)
retained_validate_type_declaration_context :: proc(input: Retained_Check_Input, entry: Retained_Declaration, report: ^Uncovered_Report) -> Error {
	declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
	if declaration_error != .None {return .Invalid_Value}
	if entry.declaring_scope != entry.file_scope {
		if declaration.kind != .Local_Declaration || declaration.parent == 0 ||
		   input.lexical_body == nil || entry.enclosing_procedure == 0 {
			return retained_uncovered_node(input, report)
		}
		parent, parent_error := syntax.node(input.tree, declaration.parent)
		if parent_error != .None {return .Invalid_Value}
		if parent.kind != .Block_Statement {return retained_uncovered_node(input, report)}
		return .None
	}
	if declaration.kind != .Value_Declaration {return retained_uncovered_node(input, report)}
	if declaration.parent == 1 {return .None}
	parent, parent_error := syntax.node(input.tree, declaration.parent)
	if parent_error != .None {return .Invalid_Value}
	if parent.kind == .Attributed_Declaration {
		if parent.parent != 1 && !entry.conditional_selected {return retained_uncovered_node(input, report)}
		view, view_error := source.view(input.snapshot)
		if view_error != .None {return .Invalid_Value}
		file_private := false
		declared, only_private, private_error := private_declaration(input.tree, declaration.parent, view.text, input.text_reader, &file_private)
		if private_error != .None {return private_error}
		if !only_private || declared != entry.collected.declaration {return retained_uncovered_node(input, report)}
		return retained_validate_collected_visibility(input, file_private, report)
	}
	if !entry.conditional_selected || parent.kind != .Block_Statement {return retained_uncovered_node(input, report)}
	return .None
}

@(private="package", require_results)
retained_resolve_constructed_type_declaration :: proc(input: Retained_Check_Input, index: int, root, written, distinct_node: syntax.Node_ID, nested_distinct: []syntax.Node_ID, nominal: bool, report: ^Uncovered_Report, constructing_type: bool) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if index < 0 || index >= len(data.declarations) {return {}, .Invalid_Value}
	entry := data.declarations[index]
	if entry.collected.value_index != 0 {
		return {}, retained_uncovered_node(input, report)
	}
	if context_error := retained_validate_type_declaration_context(input, entry, report); context_error != .None {
		return {}, context_error
	}
	names := 0
	part, part_error := syntax.first_child(input.tree, entry.collected.declaration)
	if part_error != .None {return {}, .Invalid_Value}
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return {}, .Invalid_Value}
		if node.kind == .Name {names += 1}
		if node.kind == .Name_List {
			name, name_error := syntax.first_child(input.tree, part)
			if name_error != .None {return {}, .Invalid_Value}
			for name != 0 {
				name_node, name_node_error := syntax.node(input.tree, name)
				if name_node_error != .None || name_node.kind != .Name {return {}, .Invalid_Value}
				names += 1
				name, name_error = syntax.next_sibling(input.tree, name)
				if name_error != .None {return {}, .Invalid_Value}
			}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return {}, .Invalid_Value}
	}
	if names != 1 {return {}, retained_uncovered_node(input, report)}
	symbol := entry.collected.symbol
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Constant || info.type != 0 || info.no_alias || info.by_ptr ||
	   info.no_capture || info.any_int {return {}, .Invalid_Value}
	for default in artifact.defaults {
		if default.symbol == symbol && default.is_nil {return {}, .Invalid_Value}
	}
	node, node_error := syntax.node(input.tree, root)
	if node_error != .None {return {}, .Invalid_Value}
	owner := entry.named_type_owner
	if nominal && (node.kind == .Struct_Type || node.kind == .Union_Type || node.kind == .Procedure_Type) && owner == 0 {
		reserve_error: Error
		owner, reserve_error = artifact_reserve_named(data.artifact)
		if reserve_error != .None {return {}, reserve_error}
		data.declarations[index].named_type_owner = owner
	}
	type_input := input
	type_input.node = root
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	base, type_error := retained_resolve_type(type_input, report)
	if type_error != .None {return {}, type_error}
	if nominal && distinct_node != 0 && data.program_obligations_enabled {
		base_type, base_error := retained_underlying_type(data.artifact, base)
		if base_error != .None {return {}, base_error}
		base_info, info_error := type_info(data.artifact, base_type)
		if info_error != .None {return {}, info_error}
		_, written_node, written_error := retained_builtin_unparen(input.tree, written)
		if written_error != .None {return {}, written_error}
		if base_info.kind == .SIMD || base_info.kind == .SOA_Pointer {
			kind := "Distinct_SIMD" if base_info.kind == .SIMD else "Distinct_SOA_Pointer"
			if obligation_error := retained_program_record_obligation(input.checker, kind, written_node.span, written_node.kind); obligation_error != .None {
				return {}, obligation_error
			}
		}
		for nested in nested_distinct {
			distinct_part, distinct_error := syntax.node(input.tree, nested)
			if distinct_error != .None {return {}, .Invalid_Value}
			if obligation_error := retained_program_record_obligation(input.checker, "Nested_Distinct_Use", distinct_part.span, distinct_part.kind); obligation_error != .None {
				return {}, obligation_error
			}
		}
	}
	if data.declarations[index].state == .Failed {
		return data.declarations[index].operand, .None
	}
	if retained_type_cycle_starts(data, index) {
		has_emitted_cycle := false
		for cycle in data.type_cycles {
			if !cycle.emitted {continue}
			for member in cycle.path {
				if member == index {has_emitted_cycle = true; break}
			}
			if has_emitted_cycle {break}
		}
		if input.diagnostics == nil || input.diagnostics.message_count != before && !has_emitted_cycle {
			return {}, retained_uncovered_node(type_input, report)
		}
		return retained_type_cycle_emit(type_input, index, report)
	}
	if input.diagnostics != nil && input.diagnostics.message_count != before &&
	   !(constructing_type && retained_type_cycle_includes(data, index)) {
		operand := Retained_Operand{mode = .Invalid, provenance = {root, node.span}}
		data.declarations[index].operand = operand
		data.declarations[index].state = .Failed
		return operand, .None
	}
	result := base
	if nominal {
		allowed, allowed_error := retained_decl_type_allowed(data.artifact, base)
		if allowed_error == .Invalid_Kind || !allowed && allowed_error == .None {
			return {}, retained_uncovered_node(type_input, report)
		}
		if allowed_error != .None {return {}, allowed_error}
		result = owner
		if result == 0 {
			result, type_error = artifact_reserve_named(data.artifact)
			if type_error != .None {return {}, type_error}
		}
		if error := artifact_complete_named(data.artifact, result, base); error != .None {return {}, error}
	}
	operand := Retained_Operand{mode = .Type, type = result, symbol = symbol, provenance = {root, node.span}}
	data.declarations[index].operand = operand
	data.declarations[index].state = .Constructed
	if data.declarations[index].incomplete_type_dependency {
		if !retained_constructed_type_ready(artifact, result, input.description) {
			if constructing_type {return operand, .None}
			return {}, retained_uncovered_node(type_input, report)
		}
	}
	return retained_publish_constructed_type(input, index, report)
}

@(private="package")
retained_constructed_type_ready :: proc(data: ^Artifact_Data, type: Type_ID, description: target.Description) -> bool {
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return false}
	_, _, error := retained_type_extent(Artifact(data), type, description)
	return error == .None
}

@(private="package", require_results)
retained_publish_constructed_type :: proc(input: Retained_Check_Input, index: int, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if index < 0 || index >= len(data.declarations) {return {}, .Invalid_Value}
	entry := data.declarations[index]
	if entry.state != .Constructed || entry.operand.mode != .Type {return {}, .Invalid_Value}
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return {}, retained_uncovered_node(input, report)}
	declaration_input, input_error := retained_declaration_input(input, entry, input.declaration_files[file_index], report)
	if input_error != .None {return {}, input_error}
	_, nominal, shape_error := retained_decl_type_shape(declaration_input.tree, entry.value_node)
	if shape_error != .None {return {}, shape_error}
	if nominal {
		_, name_error := retained_typeid_bind_package_declaration(declaration_input, entry.operand.type, entry.collected.symbol)
		if name_error != .None {return {}, name_error}
	}
	if error := artifact_assign_symbol_type(data.artifact, entry.collected.symbol, entry.operand.type); error != .None {return {}, error}
	if error := artifact_assign_symbol_kind(data.artifact, entry.collected.symbol, .Type_Name); error != .None {return {}, error}
	if !nominal {
		if error := artifact_mark_symbol_alias(data.artifact, entry.collected.symbol); error != .None {return {}, error}
	}
	data.declarations[index].state = .Resolved
	return entry.operand, .None
}
