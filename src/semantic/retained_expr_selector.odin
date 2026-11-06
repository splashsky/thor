package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
retained_expr_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_expr_selector_internal(input, report)
}

@(private="package")
retained_expr_selector_internal :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, allow_generic_procedure := false) -> (Retained_Operand, Error) {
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
	import_symbol, lookup_error := retained_lookup_checked(input, base_name, report)
	if lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if lookup_error != .None {return {}, lookup_error}
	kind, kind_error := symbol_kind(data.artifact, import_symbol)
	if kind_error != .None {return {}, kind_error}
	if kind != .Import_Name {
		if kind != .Constant {return retained_struct_selector(input, report, node, base_id, member_name)}
		base_input := input
		base_input.node = base_id
		base_value, base_error := retained_expr_identifier_internal(base_input, report, true)
		if base_error != .None {return {}, base_error}
		if base_value.mode != .Import_Name {
			return retained_struct_selector_value(input, report, node, base_id, member_name, base_value)
		}
		import_symbol = base_value.symbol
	}
	target_scope, target_error := retained_import_target(input.checker, import_symbol)
	if target_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if target_error != .None {return {}, target_error}
	symbol, exported, member_lookup_error := lookup_package_member(data.artifact, target_scope, member_name)
	if member_lookup_error == .Unresolved {
		return retained_package_selector_error(input, report, node, target_scope, base_name, member_name, false)
	}
	if member_lookup_error != .None {return {}, member_lookup_error}
	if !exported {
		return retained_package_selector_error(input, report, node, target_scope, base_name, member_name, true)
	}
	if deprecated_error := retained_deprecated_use(input, symbol, report); deprecated_error != .None {return {}, deprecated_error}
	if target_scope == data.builtin_package_scope {
		value, builtin_error := retained_builtin_package_operand(input.checker, symbol)
		if builtin_error == .None {
			value.provenance = {input.node, node.span}
			return value, .None
		}
		if builtin_error != .Unresolved {return {}, builtin_error}
	}
	value, intrinsic_error := retained_intrinsics_operand(input.checker, symbol)
	if intrinsic_error == .None {
		value.provenance = {input.node, node.span}
		return value, .None
	}

	if intrinsic_error != .Unresolved {return {}, intrinsic_error}
	entity, entity_error := retained_resolved_entity(input.checker, symbol)
	if entity_error == .None {
		if deprecated_error := retained_deprecated_use(input, entity.symbol, report); deprecated_error != .None {return {}, deprecated_error}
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
	if allow_generic_procedure && kind == .Procedure {
		proven, proof_error := retained_prove_generic_procedure(input, symbol)
		if proof_error != .None {return {}, proof_error}
		if proven {
			if dependency_error := retained_reference_dependency(input, symbol, member.span); dependency_error != .None {
				return {}, dependency_error
			}
			return {mode = .Generic_Procedure, symbol = symbol, provenance = {input.node, node.span}}, .None
		}
	}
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
	if deprecated_error := retained_deprecated_use(input, symbol, report); deprecated_error != .None {return {}, deprecated_error}
	if deprecated_error := retained_deprecated_use(input, resolved.symbol, report); deprecated_error != .None {return {}, deprecated_error}
	if resolved.mode == .Generic_Procedure && !allow_generic_procedure {
		return retained_expr_uncovered(input, report)
	}
	if resolved.mode == .Import_Name {return retained_expr_uncovered(input, report)}
	if resolved.mode != .Invalid {
		if dependency_error := retained_reference_dependency(input, symbol, member.span); dependency_error != .None {
			return {}, dependency_error
		}
	}
	if kind != .Constant || resolved.mode != .Value && resolved.mode != .Generic_Procedure ||
	   resolved.symbol == 0 {resolved.symbol = symbol}
	resolved.provenance = {input.node, node.span}
	return resolved, .None
}

@(private="package")
retained_package_selector_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, scope: Scope_ID, base, member: string, private: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil || input.conditional_lookup_guard {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	if scope == checker.builtin_package_scope || scope == checker.intrinsics_scope {
		return retained_expr_uncovered(input, report)
	}
	data, error := artifact_data(checker.artifact)
	if error != .None {return {}, error}
	source_backed := false
	for file in input.declaration_files {
		if file.scope == 0 || u64(file.scope) > u64(len(data.scopes)) {return {}, .Invalid_Scope}
		info := data.scopes[int(file.scope) - 1]
		if file.file != 0 && info.kind == .File && info.parent == scope {source_backed = true}
	}
	if !source_backed {return retained_expr_uncovered(input, report)}
	for edge in data.usings {
		if edge.scope == scope {return retained_expr_uncovered(input, report)}
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	for byte in member {if byte >= 128 {return retained_expr_uncovered(input, report)}}
	suggestion := ""
	if !private {
		for symbol in data.symbols {
			if symbol.scope != scope || symbol.kind == .Import_Name {continue}
			name := member_name(data, symbol)
			if name == "" || name == "_" {continue}
			for byte in name {if byte >= 128 {return retained_expr_uncovered(input, report)}}
			distance, ok := offset_field_distance(member, name, scratch)
			if !ok {return {}, .Allocation_Failed}
			if distance <= 2 {
				if suggestion != "" {return retained_expr_uncovered(input, report)}
				suggestion = name
			}
		}
	}
	middle := "' is not declared by '"
	if private {middle = "' is not exported by '"}
	fixed := 2 + len(middle)
	if len(member) > max(int) - fixed || len(base) > max(int) - fixed - len(member) {return {}, .Too_Large}
	message := make([]u8, fixed + len(member) + len(base), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "'")
	at += copy(message[at:], member)
	at += copy(message[at:], middle)
	at += copy(message[at:], base)
	at += copy(message[at:], "'")
	finding := diagnostic.Message{code = "SEM011", severity = .Error, primary = node.span, message = string(message[:at])}
	notes: [2]string
	if suggestion != "" {
		if len(suggestion) > max(int) - 2 {return {}, .Too_Large}
		note := make([]u8, len(suggestion) + 2, scratch)
		if note == nil {return {}, .Allocation_Failed}
		copy(note, "\t\t")
		copy(note[2:], suggestion)
		notes = {"\tSuggestion: Did you mean?", string(note)}
		finding.notes = notes[:]
	}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
