package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_block_mutable_declaration :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (bool, Error) {
	names, error := syntax.first_child(tree, declaration)
	if error != .None || names == 0 {return false, .Invalid_Value}
	name_list, name_error := syntax.node(tree, names)
	if name_error != .None {return false, .Invalid_Value}
	if name_list.kind != .Name_List {return false, .None}
	colon, colon_error := syntax.next_sibling(tree, names)
	if colon_error != .None || colon == 0 {return false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, colon)
	if part_error != .None || part == 0 {return false, .Invalid_Value}
	node, node_error := syntax.node(tree, part)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind != .Operator {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None {return false, .Invalid_Value}
		if part == 0 {return false, .None}
		node, node_error = syntax.node(tree, part)
		if node_error != .None {return false, .Invalid_Value}
	}
	if node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return false, .None
	}
	token, token_error := syntax.token(tree, node.tokens.start)
	if token_error != .None {return false, .Invalid_Value}
	return token.kind == .Assign, .None
}

@(private="package", require_results)
retained_block_local_options_known :: proc(input: Retained_Check_Input) -> (bool, Error) {
	if input.options.vet != {} || input.options.strict_style {return false, .None}
	child, child_error := syntax.first_child(input.tree, 1)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .File_Tag {return false, .None}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package")
retained_stmt_block :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	local_options_checked := false
	nonempty_count := 0
	only_local := syntax.Node_ID(0)
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Empty_Statement {
			nonempty_count += 1
			if node.kind == .Local_Declaration {only_local = current}
		}
		if node.kind == .Local_Declaration {
			covered, covered_error := retained_block_mutable_declaration(input.tree, current)
			if covered_error != .None {return covered_error}
			if covered && !local_options_checked {
				covered, covered_error = retained_block_local_options_known(input)
				if covered_error != .None {return covered_error}
				local_options_checked = covered
			}
			if !covered {
				uncovered := input
				uncovered.node = current
				return retained_uncovered_node(uncovered, report)
			}
		}
		if node.kind != .Empty_Statement && node.kind != .Block_Statement &&
		   node.kind != .Expression_Statement && node.kind != .If_Statement &&
		   node.kind != .Assignment_Statement && node.kind != .Return_Statement &&
		   node.kind != .Local_Declaration && node.kind != .Defer_Statement &&
		   node.kind != .For_Statement && node.kind != .Range_For_Statement &&
		   node.kind != .Switch_Statement {
			uncovered := input
			uncovered.node = current
			return retained_uncovered_node(uncovered, report)
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	if nonempty_count == 1 && only_local != 0 {
		block, block_error := syntax.node(input.tree, input.node)
		if block_error != .None {return .Invalid_Value}
		parent, parent_error := syntax.node(input.tree, block.parent)
		if parent_error != .None {return .Invalid_Value}
		if parent.kind == .If_Statement || parent.kind == .For_Statement ||
		   parent.kind == .Range_For_Statement || parent.kind == .Unroll_For_Statement ||
		   parent.kind == .Switch_Statement || parent.kind == .Type_Switch_Statement {
			nested := input
			nested.node = only_local
			return retained_uncovered_node(nested, report)
		}
	}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	nested := input
	nested.scope = scope
	nested.expected_type = 0
	in_defer := false
	block, block_error := syntax.node(input.tree, input.node)
	if block_error != .None {return .Invalid_Value}
	for parent := block.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		if ancestor.kind == .Defer_Statement {in_defer = true}
		parent = ancestor.parent
	}
	remaining := nonempty_count
	for current := child; current != 0; {
		nested.node = current
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Empty_Statement {remaining -= 1}
		if node.kind == .Return_Statement && remaining > 0 && !in_defer {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "Statements after this 'return' are never executed",
			}); error != .None {return error}
		}
		if error := check_retained_statement(nested, report); error != .None {return error}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}
