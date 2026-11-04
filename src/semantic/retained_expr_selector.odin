package semantic

import "../source"
import "../syntax"

@(private="package")
retained_expr_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	base_id, base_error := syntax.first_child(input.tree, input.node)
	if base_error != .None || base_id == 0 {return {}, .Invalid_Value}
	op_id, op_error := syntax.next_sibling(input.tree, base_id)
	if op_error != .None || op_id == 0 {return {}, .Invalid_Value}
	member_id, member_error := syntax.next_sibling(input.tree, op_id)
	if member_error != .None || member_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, member_id)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	base, base_node_error := syntax.node(input.tree, base_id)
	operator, operator_error := syntax.node(input.tree, op_id)
	member, member_node_error := syntax.node(input.tree, member_id)
	if base_node_error != .None || operator_error != .None || member_node_error != .None ||
	   operator.kind != .Operator || member.kind != .Name ||
	   u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span {return {}, .Invalid_Value}
	if token.kind != .Dot {return retained_expr_uncovered(input, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || base.span.end < base.span.start || member.span.end < member.span.start ||
	   base.span.end > u64(len(view.text)) || member.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	data := (^Retained_Checker_Data)(input.checker)
	member_name := view.text[int(member.span.start):int(member.span.end)]
	if base.kind != .Identifier_Expression {
		return retained_struct_selector(input, report, node, base_id, member_name)
	}
	if u64(base.tokens.end) == u64(base.tokens.start) + 1 {
		base_token, base_token_error := syntax.token(input.tree, base.tokens.start)
		if base_token_error != .None {return {}, .Invalid_Value}
		if base_token.kind == .Kw_Context {
			if base_token.span != base.span {return {}, .Invalid_Value}
			return retained_struct_selector(input, report, node, base_id, member_name)
		}
	}
	base_name := view.text[int(base.span.start):int(base.span.end)]
	if guard_error := retained_when_guard_lookup(input, base_name, report); guard_error != .None {
		return {}, guard_error
	}
	import_symbol, lookup_error := lookup_name(data.artifact, input.scope, base_name)
	if lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if lookup_error != .None {return {}, lookup_error}
	kind, kind_error := symbol_kind(data.artifact, import_symbol)
	if kind_error != .None {return {}, kind_error}
	if kind != .Import_Name {return retained_struct_selector(input, report, node, base_id, member_name)}
	target_scope, target_error := retained_import_target(input.checker, import_symbol)
	if target_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if target_error != .None {return {}, target_error}
	symbol, exported, member_lookup_error := lookup_package_member(data.artifact, target_scope, member_name)
	if member_lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if member_lookup_error != .None {return {}, member_lookup_error}
	if !exported {return retained_expr_uncovered(input, report)}
	value, intrinsic_error := retained_intrinsics_operand(input.checker, symbol)
	if intrinsic_error == .None {
		value.provenance = {input.node, node.span}
		return value, .None
	}
	if intrinsic_error != .Unresolved {return {}, intrinsic_error}
	entity, entity_error := retained_resolved_entity(input.checker, symbol)
	if entity_error == .None {
		if dependency_error := retained_reference_dependency(input, symbol, member.span); dependency_error != .None {
			return {}, dependency_error
		}
		entity.provenance = {input.node, node.span}
		return entity, .None
	}
	if entity_error != .Unresolved {return {}, entity_error}
	if validation_error := retained_validate_entity_kind(input.checker, symbol); validation_error != .None {
		return {}, validation_error
	}
	kind, kind_error = symbol_kind(data.artifact, symbol)
	if kind_error != .None {return {}, kind_error}
	if kind == .Type_Name {
		type, type_error := symbol_type(data.artifact, symbol)
		if type_error != .None {return {}, type_error}
		if type == 0 {return retained_expr_uncovered(input, report)}
		if dependency_error := retained_reference_dependency(input, symbol, member.span); dependency_error != .None {
			return {}, dependency_error
		}
		return {mode = .Type, type = type, symbol = symbol, provenance = {input.node, node.span}}, .None
	}
	resolved, resolve_error := retained_resolve_entity(input, symbol, report)
	if resolve_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if resolve_error != .None {return {}, resolve_error}
	if resolved.mode != .Invalid {
		if dependency_error := retained_reference_dependency(input, symbol, member.span); dependency_error != .None {
			return {}, dependency_error
		}
	}
	resolved.symbol = symbol
	resolved.provenance = {input.node, node.span}
	return resolved, .None
}
