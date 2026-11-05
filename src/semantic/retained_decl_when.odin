package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_when_namespace_item :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (bool, Error) {
	node, error := syntax.node(tree, id)
	if error != .None {return false, .Invalid_Value}
	parent := node.parent
	for parent != 0 {
		node, error = syntax.node(tree, parent)
		if error != .None {return false, .Invalid_Value}
		#partial switch node.kind {
		case .File:
			return true, .None
		case .When_Statement, .Block_Statement, .Region, .Attributed_Declaration,
		     .Foreign_Block_Declaration, .Foreign_Body_Region, .Foreign_Declaration_Block:
			parent = node.parent
		case:
			return false, .None
		}
	}
	return false, .None
}

@(private="package", require_results)
retained_when_other_file_private_value :: proc(file: Retained_Declaration_File, node: syntax.Node, text: string) -> (bool, Error) {
	private, file_private := false, false
	if node.parent != 0 {
		parent, parent_error := syntax.node(file.tree, node.parent)
		if parent_error != .None {return false, .Invalid_Value}
		if parent.kind == .Attributed_Declaration {
			attributes, attribute_error := syntax.first_child(file.tree, node.parent)
			if attribute_error != .None || attributes == 0 {return false, .Invalid_Value}
			supported: bool
			error: Error
			private, file_private, supported, error = retained_attributed_visibility(file.tree, attributes, text, file.text_reader)
			if error != .None || !supported {return false, error}
		}
	}
	if !private {
		supported: bool
		error: Error
		private, file_private, supported, error = retained_file_visibility(file.tree, text)
		if error != .None || !supported {return false, error}
	}
	return private && file_private, .None
}

@(private="package", require_results)
retained_when_lookup_proven :: proc(input: Retained_Check_Input, name: string, symbol: Symbol_ID) -> (bool, Error) {
	if input.conditional_epoch == 0 {return false, .None}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	scope := artifact.scopes[int(input.scope) - 1]
	if scope.kind != .File || scope.parent == 0 {return false, .None}
	pkg := scope.parent
	if u64(pkg) > u64(len(artifact.scopes)) || artifact.scopes[int(pkg) - 1].kind != .Package {
		return false, .Invalid_Scope
	}
	if symbol == 0 {return false, .None}
	if u64(symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
	is_universe := true
	is_import := false
	declaration := Retained_Declaration{}
	declaration_index := -1
	_, universe_error := retained_universe_operand(input.checker, symbol)
	if universe_error != .None && universe_error != .Unresolved {return false, universe_error}
	if universe_error == .Unresolved && retained_universe_declaration(checker, symbol) == symbol {
		is_universe = false
		binding := artifact.symbols[int(symbol) - 1]
		if binding.kind == .Import_Name && binding.scope == input.scope {
			is_import = true
			for other, i in artifact.symbols {
				if Symbol_ID(i + 1) != symbol && other.scope == input.scope && member_name(artifact, other) == name {
					return false, .None
				}
			}
		} else {
			if binding.kind != .Constant || (binding.scope != pkg && binding.scope != input.scope) {return false, .None}
			found := false
			for entry, index in checker.declarations {
				if entry.collected.symbol != symbol {continue}
				if found || entry.variable || entry.declaring_scope != entry.file_scope {return false, .None}
				declaration, declaration_index, found = entry, index, true
			}
			if !found || declaration.state == .Failed || declaration.state == .Resolving ||
			   (declaration.state == .Resolved && declaration.conditional_epoch != input.conditional_epoch &&
			    (declaration.conditional_epoch == 0 || !declaration.conditional_clean)) {
				return false, .None
			}
		}
	}
	for edge in artifact.usings {
		if edge.scope == pkg || edge.scope == input.scope {return false, .None}
	}
	seen := make([]bool, len(artifact.symbols), input.scratch)
	if len(seen) != len(artifact.symbols) {return false, .Allocation_Failed}
	defer delete(seen, input.scratch)
	state := Retained_Package_Binding_Check{input, artifact, pkg, seen}
	current_seen := false
	file_count := 0
	matched_declaration := false
	for file, index in input.declaration_files {
		if file.scope == 0 || u64(file.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		file_scope := artifact.scopes[int(file.scope) - 1]
		if file_scope.kind != .File || file_scope.parent != pkg {continue}
		for earlier in input.declaration_files[:index] {
			if earlier.scope == file.scope || earlier.file == file.file {return false, .None}
		}
		view, view_error := source.view(file.snapshot)
		root, root_error := syntax.node(file.tree, 1)
		if view_error != .None || root_error != .None || view.file != file.file ||
		   root.kind != .File || root.span != (source.Span{view.file, 0, u64(len(view.text))}) {
			return false, .Invalid_Value
		}
		if file.scope == input.scope {
			if file.snapshot != input.snapshot || file.tree != input.tree {return false, .None}
			current_seen = true
		}
		file_count += 1
		pending, allocation_error := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
		if allocation_error != nil {return false, .Allocation_Failed}
		defer delete(pending)
		if append(&pending, syntax.Node_ID(1)) != 1 {return false, .Allocation_Failed}
		for len(pending) != 0 {
			id := pop(&pending)
			node, node_error := syntax.node(file.tree, id)
			if node_error != .None {return false, .Invalid_Value}
			if node.parent != 0 {
				parent, parent_error := syntax.node(file.tree, node.parent)
				if parent_error != .None {return false, .Invalid_Value}
				if parent.kind == .File || parent.kind == .Block_Statement || parent.kind == .Foreign_Declaration_Block {
					namespace, namespace_error := retained_when_namespace_item(file.tree, id)
					if namespace_error != .None {return false, namespace_error}
					if namespace {
						#partial switch node.kind {
						case .File_Tag, .Package_Clause, .Empty_Statement, .Expression_Statement,
						     .Value_Declaration, .Foreign_Value_Declaration, .When_Statement,
						     .Import_Declaration, .Foreign_Import_Declaration, .Foreign_Block_Declaration:
						case .Attributed_Declaration:
							attributes, attribute_error := syntax.first_child(file.tree, id)
							if attribute_error != .None || attributes == 0 {return false, .Invalid_Value}
							inner, inner_error := syntax.next_sibling(file.tree, attributes)
							if inner_error != .None || inner == 0 {return false, .Invalid_Value}
							inner_node, inner_node_error := syntax.node(file.tree, inner)
							next, next_error := syntax.next_sibling(file.tree, inner)
							if inner_node_error != .None || next_error != .None {return false, .Invalid_Value}
							if next != 0 {return false, .Invalid_Value}
							#partial switch inner_node.kind {
							case .Value_Declaration, .Foreign_Value_Declaration, .Import_Declaration,
							     .Foreign_Import_Declaration, .Foreign_Block_Declaration, .Region:
							case:
								return false, .None
							}
						case .Region:
						case:
							return false, .None
						}
					}
				}
			}
			if node.kind == .Region {
				region_namespace, region_error := retained_when_namespace_item(file.tree, id)
				if region_error != .None {return false, region_error}
				if region_namespace {
					inner, inner_error := syntax.first_child(file.tree, id)
					if inner_error != .None || inner == 0 {return false, .Invalid_Value}
					inner_node, inner_node_error := syntax.node(file.tree, inner)
					next, next_error := syntax.next_sibling(file.tree, inner)
					if inner_node_error != .None || next_error != .None {return false, .Invalid_Value}
					if next != 0 || (inner_node.kind != .Foreign_Import_Declaration &&
					   inner_node.kind != .Foreign_Block_Declaration) {return false, .None}
				}
			}
			if node.kind == .Using_Statement || node.kind == .Value_Declaration ||
			   node.kind == .Foreign_Value_Declaration || node.kind == .Import_Declaration ||
			   node.kind == .Foreign_Import_Declaration {
				namespace, namespace_error := retained_when_namespace_item(file.tree, id)
				if namespace_error != .None {return false, namespace_error}
				if namespace {
					if node.kind == .Using_Statement {return false, .None}
					if node.kind == .Value_Declaration || node.kind == .Foreign_Value_Declaration {
						part, part_error := syntax.first_child(file.tree, id)
						if part_error != .None {return false, .Invalid_Value}
						for part != 0 {
							item, item_error := syntax.node(file.tree, part)
							if item_error != .None {return false, .Invalid_Value}
							if node.kind == .Value_Declaration && item.kind == .Operator {return false, .None}
							if item.kind == .Name {
								if item.span.end < item.span.start || item.span.end > u64(len(view.text)) {return false, .Invalid_Value}
								if view.text[int(item.span.start):int(item.span.end)] == name {
									hidden := false
									if file.scope != input.scope && node.kind == .Value_Declaration {
										private_value, private_error := retained_when_other_file_private_value(file, node, view.text)
										if private_error != .None {return false, private_error}
										hidden = private_value
									}
									if !hidden && input.conditional_sources != nil {
										known, active, active_error := retained_program_when_active(input, file, id)
										if active_error != .None {return false, active_error}
										if !known {return false, .None}
										hidden = !active
									}
									if !hidden {
										if is_universe || is_import || file.file != declaration.collected.file ||
										   id != declaration.collected.declaration ||
										   item.span != artifact.symbols[int(symbol) - 1].span || matched_declaration {
											return false, .None
										}
										ancestor := node.parent
										for ancestor != 0 {
											parent, parent_error := syntax.node(file.tree, ancestor)
											if parent_error != .None {return false, .Invalid_Value}
											if parent.kind == .When_Statement && !declaration.conditional_selected {
												return false, .None
											}
											ancestor = parent.parent
										}
										matched_declaration = true
									}
								}
							}
							if item.kind == .Name_List {
								member, member_error := syntax.first_child(file.tree, part)
								if member_error != .None {return false, .Invalid_Value}
								for member != 0 {
									entry, entry_error := syntax.node(file.tree, member)
									if entry_error != .None || entry.kind != .Name ||
									   entry.span.end < entry.span.start || entry.span.end > u64(len(view.text)) {return false, .Invalid_Value}
									if view.text[int(entry.span.start):int(entry.span.end)] == name {
										if input.conditional_sources == nil {return false, .None}
										known, active, active_error := retained_program_when_active(input, file, id)
										if active_error != .None {return false, active_error}
										if !known || active {return false, .None}
									}
									member, member_error = syntax.next_sibling(file.tree, member)
									if member_error != .None {return false, .Invalid_Value}
								}
							}
							part, part_error = syntax.next_sibling(file.tree, part)
							if part_error != .None {return false, .Invalid_Value}
						}
					}
					if node.kind == .Foreign_Import_Declaration {
						_, _, foreign_name, _, matched, foreign_error := retained_foreign_import(file.tree, id, view.text, input.foreign_import_paths)
						if foreign_error != .None {return false, foreign_error}
						if !matched || foreign_name == name {
							if input.conditional_sources == nil {return false, .None}
							known, active, active_error := retained_program_when_active(input, file, id)
							if active_error != .None {return false, active_error}
							if !known || active {return false, .None}
						}
					}
					if node.kind == .Import_Declaration && file.scope == input.scope {
						if input.conditional_sources != nil {
							known, active, active_error := retained_program_when_active(input, file, id)
							if active_error != .None {return false, active_error}
							if !known {return false, .None}
							if !active {continue}
						}
						if node.parent != 1 {
							parent, parent_error := syntax.node(file.tree, node.parent)
							if parent_error != .None {return false, .Invalid_Value}
							if parent.kind != .Attributed_Declaration || parent.parent != 1 {return false, .None}
						}
						marked, mark_error := retained_scope_mark_import(&state, file, id)
						if mark_error != .None || !marked {return false, mark_error}
					}
				}
			}
			child, child_error := syntax.first_child(file.tree, id)
			if child_error != .None {return false, .Invalid_Value}
			for child != 0 {
				if append(&pending, child) != 1 {return false, .Allocation_Failed}
				child, child_error = syntax.next_sibling(file.tree, child)
				if child_error != .None {return false, .Invalid_Value}
			}
		}
	}
	if !current_seen || file_count == 0 ||
	   (!is_universe && !is_import && !matched_declaration) ||
	   (is_import && !seen[int(symbol) - 1]) {return false, .None}
	actual_files := 0
	for entry in artifact.scopes {
		if entry.kind == .File && entry.parent == pkg {actual_files += 1}
	}
	if actual_files != file_count {return false, .None}
	if !is_universe && !is_import && declaration.state == .Resolved && declaration.conditional_epoch != input.conditional_epoch {
		checker.declarations[declaration_index].state = .Unresolved
		checker.declarations[declaration_index].conditional_epoch = 0
		checker.declarations[declaration_index].conditional_clean = false
	}
	return true, .None
}

@(private="package", require_results)
retained_when_guard_lookup :: proc(input: Retained_Check_Input, name: string, symbol: Symbol_ID, report: ^Uncovered_Report) -> Error {
	if !input.conditional_lookup_guard {return .None}
	proven, error := retained_when_lookup_proven(input, name, symbol)
	if error != .None {return error}
	if !proven {return retained_uncovered_node(input, report)}
	return .None
}

@(private="package", require_results)
retained_when_branch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	if node.kind != .When_Statement {return 0, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
	condition, condition_error := syntax.next_sibling(input.tree, operator)
	if condition_error != .None || condition == 0 {return 0, .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, condition)
	if body_error != .None || body == 0 {return 0, .Invalid_Value}
	alternative_operator, alternative_error := syntax.next_sibling(input.tree, body)
	if alternative_error != .None {return 0, .Invalid_Value}
	alternative := syntax.Node_ID(0)
	if alternative_operator != 0 {
		alternative, alternative_error = syntax.next_sibling(input.tree, alternative_operator)
		if alternative_error != .None || alternative == 0 {return 0, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, alternative)
		if next_error != .None || next != 0 {return 0, .Invalid_Value}
		alternative_node, alternative_node_error := syntax.node(input.tree, alternative_operator)
		if alternative_node_error != .None || alternative_node.kind != .Operator ||
		   u64(alternative_node.tokens.end) != u64(alternative_node.tokens.start) + 1 {
			return 0, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, alternative_node.tokens.start)
		if token_error != .None || token.kind != .Kw_Else {return 0, .Invalid_Value}
	}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	condition_node, condition_node_error := syntax.node(input.tree, condition)
	body_node, body_node_error := syntax.node(input.tree, body)
	if operator_node_error != .None || condition_node_error != .None || body_node_error != .None ||
	   operator_node.kind != .Operator || condition_node.kind != .Condition ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_When {return 0, .Invalid_Value}
	if body_node.kind != .Block_Statement {return 0, retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, condition)
	if expression_error != .None || expression == 0 {return 0, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return 0, .Invalid_Value}
	expression_node, expression_node_error := syntax.node(input.tree, expression)
	if expression_node_error != .None {return 0, .Invalid_Value}
	if expression_node.kind == .Value_Region {
		expression, expression_error = syntax.first_child(input.tree, expression)
		if expression_error != .None || expression == 0 {return 0, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, expression)
		if next_error != .None || next != 0 {return 0, .Invalid_Value}
	}
	condition_input := input
	condition_input.node, condition_input.expected_type = expression, 0
	condition_input.conditional_lookup_guard = input.lexical_body == nil
	checker := (^Retained_Checker_Data)(input.checker)
	if checker.conditional_epoch == max(u64) {return 0, .Too_Large}
	checker.conditional_epoch += 1
	condition_input.conditional_epoch = checker.conditional_epoch
	operand, check_error := check_retained_expression(condition_input, report)
	if check_error != .None {return 0, check_error}
	if operand.mode != .Constant {return 0, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return 0, retained_uncovered_node(input, report)}
	if class_error != .None {return 0, class_error}
	if class != .Bool {return 0, retained_uncovered_node(input, report)}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return 0, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Bool {return 0, .Invalid_Value}
	if value.boolean {return body, .None}
	return alternative, .None
}

@(require_results)
retained_collect_when :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, report: ^Uncovered_Report) -> (int, Error) {
	count, _, error := retained_collect_when_impl(input, declarations, nil, false, report)
	return count, error
}

@(require_results)
retained_collect_when_pending :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, statements: []syntax.Node_ID, report: ^Uncovered_Report) -> (int, int, Error) {
	return retained_collect_when_impl(input, declarations, statements, true, report)
}

@(require_results)
retained_collect_when_pending_foreign :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, statements: []syntax.Node_ID, pending: ^Retained_Pending_Foreign, report: ^Uncovered_Report) -> (int, int, Error) {
	return retained_collect_when_pending_foreign_selected(input, declarations, statements, pending, report, 0, false)
}

@(private="package", require_results)
retained_collect_when_pending_foreign_selected :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, statements: []syntax.Node_ID, pending: ^Retained_Pending_Foreign, report: ^Uncovered_Report, root_selected: syntax.Node_ID, root_preselected: bool, shallow := false) -> (int, int, Error) {
	if !retained_pending_foreign_valid(pending) {return 0, 0, .Invalid_Value}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return 0, 0, .Invalid_Value}
	conditional := syntax.Node_Ref{input.node, node.span}
	index := -1
	for entry, i in pending.whens[:pending.when_count] {
		if entry.scope != input.scope || entry.conditional != conditional {continue}
		if index >= 0 || entry.complete {return 0, 0, .Invalid_Value}
		index = i
	}
	count, statements_count, error := retained_collect_when_impl(input, declarations, statements, true, report, pending, root_selected, root_preselected, shallow)
	if error == .None && index >= 0 {pending.whens[index].complete = true}
	return count, statements_count, error
}

@(private="package", require_results)
retained_collect_when_impl :: proc(input: Retained_Check_Input, declarations: []Collected_Declaration, statements: []syntax.Node_ID, defer_statements: bool, report: ^Uncovered_Report, pending_foreign: ^Retained_Pending_Foreign = nil, root_selected: syntax.Node_ID = 0, root_preselected := false, shallow := false) -> (int, int, Error) {
	_, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	foreign_context, foreign_error := retained_foreign_when_context(input)
	if foreign_error == .Uncovered_Construct {return 0, 0, retained_uncovered_node(input, report)}
	if foreign_error != .None {return 0, 0, foreign_error}
	if pending_foreign != nil {
		node, node_error := syntax.node(input.tree, input.node)
		if node_error != .None {return 0, 0, .Invalid_Value}
		if foreign_context.active {
			found := false
			conditional := syntax.Node_Ref{input.node, node.span}
			for entry in pending_foreign.whens[:pending_foreign.when_count] {
				if entry.scope == input.scope && entry.block == foreign_context.block &&
				   entry.conditional == conditional {
					if found {return 0, 0, .Invalid_Value}
					found = true
				}
			}
			if !found && shallow {
				for block in pending_foreign.blocks[:pending_foreign.block_count] {
					if block.scope == input.scope && block.block == foreign_context.block {found = true; break}
				}
			}
			if !found {return 0, 0, retained_uncovered_node(input, report)}
		} else if node.parent != 1 && !shallow {
			return 0, 0, retained_uncovered_node(input, report)
		}
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, 0, artifact_error}
	file := artifact.scopes[int(input.scope) - 1]
	if file.kind != .File || file.parent == 0 || u64(file.parent) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file.parent) - 1].kind != .Package {return 0, 0, .Invalid_Scope}
	pending, allocation_error := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	if allocation_error != nil {return 0, 0, .Allocation_Failed}
	defer delete(pending)
	if append(&pending, input.node) != 1 {return 0, 0, .Allocation_Failed}
	count := 0
	statement_count := 0
	preselected := root_preselected
	for len(pending) > 0 {
		current := pop(&pending)
		when_input := input
		when_input.node = current
		selected := root_selected
		if preselected {
			preselected = false
		} else {
			branch_error: Error
			selected, branch_error = retained_when_branch(when_input, report)
			if branch_error != .None {return count, statement_count, branch_error}
		}
		if selected == 0 {continue}
		selected_node, selected_error := syntax.node(input.tree, selected)
		if selected_error != .None {return count, statement_count, .Invalid_Value}
		if selected_node.kind == .When_Statement {
			if !shallow && append(&pending, selected) != 1 {return count, statement_count, .Allocation_Failed}
			continue
		}
		if selected_node.kind != .Block_Statement {return count, statement_count, retained_uncovered_node(when_input, report)}
		if defer_statements {
			child, child_error := syntax.first_child(input.tree, selected)
			if child_error != .None {return count, statement_count, .Invalid_Value}
			for child != 0 {
				child_node, child_node_error := syntax.node(input.tree, child)
				if child_node_error != .None {return count, statement_count, .Invalid_Value}
				if child_node.kind == .Expression_Statement {
					if statement_count == len(statements) {return count, statement_count, .Exhausted}
					statements[statement_count] = child
					statement_count += 1
				}
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return count, statement_count, .Invalid_Value}
			}
		}
		collected: Collection_Result
		collect_error: Error
		if foreign_context.active {
			view, view_error := source.view(input.snapshot)
			if view_error != .None {return count, statement_count, .Invalid_Value}
			collected.count, _, collect_error = retained_collect_foreign_block(
				data.artifact, file.parent, input.scope, input.tree, view.text, input.text_reader, view.file, selected,
				foreign_context.private, foreign_context.file_private, foreign_context.default_private, foreign_context.default_file_private,
				declarations[count:], &collected, true,
			)
		} else {
			collected, collect_error = collect_declaration_items(data.artifact, file.parent, input.scope, input.snapshot, input.tree,
				declarations[count:], input.text_reader, input.foreign_import_paths, selected, true, true, false, defer_statements, pending_foreign)
		}
		start := count
		count += collected.count
		if collect_error != .None {return count, statement_count, collect_error}
		if pending_foreign != nil && foreign_context.active {
			if pending_error := retained_pending_foreign_members(pending_foreign, foreign_context.block, declarations[start:count]); pending_error != .None {
				return count, statement_count, pending_error
			}
		}
		for declaration in declarations[start:count] {
			kind, kind_error := symbol_kind(data.artifact, declaration.symbol)
			if kind_error != .None {return count, statement_count, kind_error}
			if kind == .Constant || kind == .Procedure || kind == .Type_Name {
				if register_error := retained_register_entity_declaration(input.checker, input.scope, declaration); register_error != .None {
					return count, statement_count, register_error
				}
				for &entry in data.declarations {
					if entry.collected.symbol == declaration.symbol {
						entry.conditional_selected = true
						break
					}
				}
			}
		}
		if collected.uncovered != 0 {
			uncovered_input := input
			uncovered_input.node = collected.first.id
			return count, statement_count, retained_uncovered_node(uncovered_input, report)
		}
		if shallow {continue}
		first := len(pending)
		child, child_error := syntax.first_child(input.tree, selected)
		if child_error != .None {return count, statement_count, .Invalid_Value}
		for child != 0 {
			child_node, child_node_error := syntax.node(input.tree, child)
			if child_node_error != .None {return count, statement_count, .Invalid_Value}
			if child_node.kind == .When_Statement {
				if append(&pending, child) != 1 {return count, statement_count, .Allocation_Failed}
			}
			child, child_error = syntax.next_sibling(input.tree, child)
			if child_error != .None {return count, statement_count, .Invalid_Value}
		}
		for left, right := first, len(pending) - 1; left < right; left, right = left + 1, right - 1 {
			pending[left], pending[right] = pending[right], pending[left]
		}
	}
	for index in 1..<statement_count {
		current := statements[index]
		at := index
		for at > 0 && statements[at - 1] > current {
			statements[at] = statements[at - 1]
			at -= 1
		}
		statements[at] = current
	}
	return count, statement_count, .None
}
