package semantic

import "../syntax"

@(private="package", require_results)
retained_resolve_named_enum_declaration :: proc(input: Retained_Check_Input, index: int, root: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	entry := data.declarations[index]
	if entry.declaring_scope != entry.file_scope {return {}, retained_uncovered_node(input, report)}
	declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
	if declaration_error != .None {return {}, .Invalid_Value}
	if declaration.parent != 0 {
		parent, parent_error := syntax.node(input.tree, declaration.parent)
		if parent_error != .None {return {}, .Invalid_Value}
		if parent.kind == .Attributed_Declaration {return {}, retained_uncovered_node(input, report)}
	}
	symbol := entry.collected.symbol
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Constant || info.type != 0 || info.no_alias || info.by_ptr ||
	   info.no_capture || info.any_int {return {}, .Invalid_Value}
	for default in artifact.defaults {
		if default.symbol == symbol && default.is_nil {return {}, .Invalid_Value}
	}
	owner := entry.named_enum_owner
	if owner == 0 {
		reserve_error: Error
		owner, reserve_error = artifact_reserve_named(data.artifact)
		if reserve_error != .None {return {}, reserve_error}
		data.declarations[index].named_enum_owner = owner
	}
	enum_input := input
	enum_input.node = root
	enum_input.named_enum_owner = owner
	enum_input.named_enum_root = root
	base, type_error := retained_resolve_type(enum_input, report)
	if type_error != .None {return {}, type_error}
	_, name_error := retained_typeid_bind_package_declaration(input, owner, symbol)
	if name_error != .None {return {}, name_error}
	if data.declarations[index].state != .Resolving ||
	   artifact.types[int(owner) - 1].elem_a != base {return {}, .Invalid_Value}
	if error := artifact_assign_symbol_type(data.artifact, symbol, owner); error != .None {return {}, error}
	if error := artifact_assign_symbol_kind(data.artifact, symbol, .Type_Name); error != .None {return {}, error}
	node, node_error := syntax.node(input.tree, root)
	if node_error != .None {return {}, .Invalid_Value}
	operand := Retained_Operand{mode = .Type, type = owner, symbol = symbol, provenance = {root, node.span}}
	data.declarations[index].operand = operand
	data.declarations[index].state = .Resolved
	return operand, .None
}
