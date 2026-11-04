package semantic

import "../syntax"

Retained_Pending_Foreign_Block :: struct {
	scope: Scope_ID,
	block: syntax.Node_Ref,
}

Retained_Pending_Foreign_Member :: struct {
	block: syntax.Node_Ref,
	declaration: Collected_Declaration,
}

Retained_Pending_Foreign_When :: struct {
	scope: Scope_ID,
	block, conditional: syntax.Node_Ref,
	complete: bool,
}

Retained_Pending_Foreign_Import :: struct {
	scope: Scope_ID,
	item: syntax.Node_Ref,
	declaration: Collected_Declaration,
}

Retained_Pending_Foreign :: struct {
	blocks: []Retained_Pending_Foreign_Block,
	members: []Retained_Pending_Foreign_Member,
	whens: []Retained_Pending_Foreign_When,
	imports: []Retained_Pending_Foreign_Import,
	block_count, member_count, when_count, import_count: int,
}

@(private="package", require_results)
retained_pending_foreign_valid :: proc(pending: ^Retained_Pending_Foreign) -> bool {
	return pending != nil &&
		pending.block_count >= 0 && pending.block_count <= len(pending.blocks) &&
		pending.member_count >= 0 && pending.member_count <= len(pending.members) &&
		pending.when_count >= 0 && pending.when_count <= len(pending.whens) &&
		pending.import_count >= 0 && pending.import_count <= len(pending.imports)
}

@(private="package", require_results)
retained_pending_foreign_members :: proc(pending: ^Retained_Pending_Foreign, block: syntax.Node_Ref, declarations: []Collected_Declaration) -> Error {
	if !retained_pending_foreign_valid(pending) {return .Invalid_Value}
	if len(declarations) > len(pending.members) - pending.member_count {return .Exhausted}
	for declaration in declarations {
		if declaration.file != block.span.file || declaration.symbol == 0 {return .Invalid_Value}
		pending.members[pending.member_count] = {block, declaration}
		pending.member_count += 1
	}
	return .None
}

@(private="package", require_results)
retained_pending_foreign_block :: proc(pending: ^Retained_Pending_Foreign, scope: Scope_ID, tree: syntax.Tree, body: syntax.Node_ID, declarations: []Collected_Declaration) -> Error {
	if !retained_pending_foreign_valid(pending) {return .Invalid_Value}
	body_node, body_error := syntax.node(tree, body)
	if body_error != .None || body_node.kind != .Foreign_Declaration_Block {return .Invalid_Value}
	region, region_error := syntax.node(tree, body_node.parent)
	if region_error != .None || region.kind != .Foreign_Body_Region {return .Invalid_Value}
	block_node, block_error := syntax.node(tree, region.parent)
	if block_error != .None || block_node.kind != .Foreign_Block_Declaration {return .Invalid_Value}
	block := syntax.Node_Ref{region.parent, block_node.span}
	if pending.block_count == len(pending.blocks) {return .Exhausted}
	pending.blocks[pending.block_count] = {scope, block}
	pending.block_count += 1
	if error := retained_pending_foreign_members(pending, block, declarations); error != .None {return error}
	child, child_error := syntax.first_child(tree, body)
	if child_error != .None {return .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(tree, child)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .When_Statement {
			if pending.when_count == len(pending.whens) {return .Exhausted}
			pending.whens[pending.when_count] = {scope, block, {child, node.span}, false}
			pending.when_count += 1
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	return .None
}
