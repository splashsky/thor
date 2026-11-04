package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Package_Binding_Check :: struct {
	input: Retained_Check_Input,
	artifact: ^Artifact_Data,
	package_scope: Scope_ID,
	seen: []bool,
}

@(private="package", require_results)
retained_scope_mark_name :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, scope: Scope_ID, span: source.Span, spelling: string, match_name, private: bool) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None || span.file != view.file || span.end < span.start ||
	   span.end > u64(len(view.text)) {return false, .Invalid_Value}
	found := -1
	for symbol, index in state.artifact.symbols {
		if symbol.scope != scope || symbol.span != span || symbol.private != private {continue}
		if match_name && member_name(state.artifact, symbol) != spelling {continue}
		if found >= 0 {return false, .None}
		found = index
	}
	if found < 0 || state.seen[found] {return false, .None}
	state.seen[found] = true
	return true, .None
}

@(private="package", require_results)
retained_scope_mark_names :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, container: syntax.Node_ID, scope: Scope_ID, private: bool) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	part, part_error := syntax.first_child(file.tree, container)
	if part_error != .None {return false, .Invalid_Value}
	count := 0
	for part != 0 {
		node, node_error := syntax.node(file.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Name {
			if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
			name := view.text[int(node.span.start):int(node.span.end)]
			marked, error := retained_scope_mark_name(state, file, scope, node.span, name, true, private)
			if error != .None || !marked {return false, error}
			count += 1
		} else if node.kind != .Type_Region && node.kind != .Value_Region {
			return false, .None
		}
		part, part_error = syntax.next_sibling(file.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	return count != 0, .None
}

@(private="package", require_results)
retained_scope_mark_import :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, item: syntax.Node_ID) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	part, part_error := syntax.first_child(file.tree, item)
	if part_error != .None {return false, .Invalid_Value}
	alias, path: source.Span
	for part != 0 {
		node, node_error := syntax.node(file.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Name {
			if alias.file != 0 {return false, .None}
			alias = node.span
		} else if node.kind == .Value_Region {
			if path.file != 0 {return false, .None}
			path = node.span
		}
		part, part_error = syntax.next_sibling(file.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if path.file == 0 {return false, .None}
	span := alias if alias.file != 0 else path
	if span.end < span.start || span.end > u64(len(view.text)) {return false, .Invalid_Value}
	name := view.text[int(span.start):int(span.end)] if alias.file != 0 else ""
	marked, error := retained_scope_mark_name(state, file, file.scope, span, name, alias.file != 0, false)
	if error != .None || !marked {return false, error}
	data := (^Retained_Checker_Data)(state.input.checker)
	for imported in data.imports {
		symbol := state.artifact.symbols[int(imported.symbol) - 1]
		if symbol.scope == file.scope && symbol.span == span && symbol.kind == .Import_Name &&
		   imported.target != 0 && u64(imported.target) <= u64(len(state.artifact.scopes)) &&
		   state.artifact.scopes[int(imported.target) - 1].kind == .Package {
			return true, .None
		}
	}
	return false, .None
}

@(private="package", require_results)
retained_scope_mark_foreign :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, item, block: syntax.Node_ID) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	default_private, default_file_private, tag_supported, visibility_error := retained_file_visibility(file.tree, view.text)
	if visibility_error != .None || !tag_supported {return false, visibility_error}
	private, file_private := false, false
	item_node, item_error := syntax.node(file.tree, item)
	if item_error != .None {return false, .Invalid_Value}
	if item_node.kind == .Attributed_Declaration {
		list, list_error := syntax.first_child(file.tree, item)
		if list_error != .None || list == 0 {return false, .Invalid_Value}
		supported: bool
		error: Error
		private, file_private, supported, error = retained_attributed_visibility(file.tree, list, view.text, file.text_reader)
		if error != .None || !supported {return false, error}
	}
	member, member_error := syntax.first_child(file.tree, block)
	if member_error != .None {return false, .Invalid_Value}
	for member != 0 {
		member_node, member_node_error := syntax.node(file.tree, member)
		if member_node_error != .None {return false, .Invalid_Value}
		if member_node.kind == .Empty_Statement {
			member, member_error = syntax.next_sibling(file.tree, member)
			if member_error != .None {return false, .Invalid_Value}
			continue
		}
		declaration := member
		local_private, local_file_private := private, file_private
		if member_node.kind == .Attributed_Declaration {
			list, list_error := syntax.first_child(file.tree, member)
			if list_error != .None || list == 0 {return false, .Invalid_Value}
			declaration, list_error = syntax.next_sibling(file.tree, list)
			if list_error != .None || declaration == 0 {return false, .Invalid_Value}
			p, f, supported, error := retained_attributed_visibility(file.tree, list, view.text, file.text_reader)
			if error != .None || !supported {return false, error}
			local_private, local_file_private = private || p, file_private || f
		}
		if !local_private {
			local_private, local_file_private = default_private, default_file_private
		}
		names, _, _, supported, value_error := retained_foreign_value(file.tree, declaration)
		if value_error != .None || !supported {return false, value_error}
		scope := file.scope if local_file_private else state.package_scope
		marked, mark_error := retained_scope_mark_names(state, file, names, scope, local_private)
		if mark_error != .None || !marked {return false, mark_error}
		member, member_error = syntax.next_sibling(file.tree, member)
		if member_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package", require_results)
retained_scope_items_complete :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, container: syntax.Node_ID) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	default_private, default_file_private, tag_supported, visibility_error := retained_file_visibility(file.tree, view.text)
	if visibility_error != .None || !tag_supported {return false, visibility_error}
	pending, allocation_error := make([dynamic]syntax.Node_ID, 0, 0, state.input.scratch)
	if allocation_error != nil {return false, .Allocation_Failed}
	defer delete(pending)
	item, item_error := syntax.first_child(file.tree, container)
	if item_error != .None {return false, .Invalid_Value}
	for item != 0 || len(pending) != 0 {
		if item == 0 {
			item = pop(&pending)
			continue
		}
		node, node_error := syntax.node(file.tree, item)
		if node_error != .None {return false, .Invalid_Value}
		foreign_block, is_foreign, foreign_error := retained_foreign_block(file.tree, item)
		if foreign_error != .None {return false, foreign_error}
		if is_foreign {
			complete, error := retained_scope_mark_foreign(state, file, item, foreign_block)
			if error != .None || !complete {return false, error}
		} else {
			_, span, name, exported, is_import, import_error := retained_foreign_import(file.tree, item, view.text, state.input.foreign_import_paths)
			if import_error != .None {return false, import_error}
			if is_import {
				scope := state.package_scope if exported else file.scope
				marked, error := retained_scope_mark_name(state, file, scope, span, name, true, default_private)
				if error != .None || !marked {return false, error}
			} else {
				declaration, scope, private := item, state.package_scope, false
				if node.kind == .Attributed_Declaration {
					list, list_error := syntax.first_child(file.tree, item)
					if list_error != .None || list == 0 {return false, .Invalid_Value}
					declaration, list_error = syntax.next_sibling(file.tree, list)
					if list_error != .None || declaration == 0 {return false, .Invalid_Value}
					p, file_private, supported, error := retained_attributed_visibility(file.tree, list, view.text, file.text_reader)
					if error != .None || !supported {return false, error}
					private = p
					if file_private {scope = file.scope}
					node, node_error = syntax.node(file.tree, declaration)
					if node_error != .None {return false, .Invalid_Value}
				}
				if !private {
					private = default_private
					if default_file_private {scope = file.scope}
				}
				#partial switch node.kind {
				case .File_Tag, .Package_Clause, .Empty_Statement, .Expression_Statement:
				case .Value_Declaration:
					marked, error := retained_scope_mark_names(state, file, declaration, scope, private)
					if error != .None || !marked {return false, error}
				case .Import_Declaration:
					item_node, item_node_error := syntax.node(file.tree, item)
					if item_node_error != .None {return false, .Invalid_Value}
					if item_node.parent != 1 {return false, .None}
					marked, error := retained_scope_mark_import(state, file, declaration)
					if error != .None || !marked {return false, error}
				case .When_Statement:
					if declaration != item {return false, .None}
					input := Retained_Check_Input{
						checker = state.input.checker, scope = file.scope, tree = file.tree, snapshot = file.snapshot,
						node = item, description = state.input.description, options = state.input.options,
						scratch = state.input.scratch, text_reader = file.text_reader, number_reader = file.number_reader,
						declaration_files = state.input.declaration_files, foreign_import_paths = state.input.foreign_import_paths,
						conditional_sources_complete = state.input.conditional_sources_complete,
					}
					report: Uncovered_Report
					selected, error := retained_when_branch(input, &report)
					if error == .Uncovered_Construct {return false, .None}
					if error != .None {return false, error}
					if selected != 0 {
						selected_node, selected_error := syntax.node(file.tree, selected)
						if selected_error != .None {return false, .Invalid_Value}
						if selected_node.kind != .Block_Statement {return false, .None}
						next, next_error := syntax.next_sibling(file.tree, item)
						if next_error != .None {return false, .Invalid_Value}
						if next != 0 && append(&pending, next) != 1 {return false, .Allocation_Failed}
						item, item_error = syntax.first_child(file.tree, selected)
						if item_error != .None {return false, .Invalid_Value}
						continue
					}
				case:
					return false, .None
				}
			}
		}
		item, item_error = syntax.next_sibling(file.tree, item)
		if item_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(require_results)
retained_package_bindings_enumerated :: proc(input: Retained_Check_Input) -> (bool, Error) {
	report: Uncovered_Report
	if _, error := retained_check_node(input, &report); error != .None {return false, error}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	current_scope := input.scope
	for current_scope != 0 && artifact.scopes[int(current_scope) - 1].kind != .File {
		current_scope = artifact.scopes[int(current_scope) - 1].parent
	}
	if current_scope == 0 {return false, .None}
	file_scope := artifact.scopes[int(current_scope) - 1]
	if file_scope.parent == 0 ||
	   u64(file_scope.parent) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file_scope.parent) - 1].kind != .Package {return false, .None}
	package_scope := file_scope.parent
	seen := make([]bool, len(artifact.symbols), input.scratch)
	if len(seen) != len(artifact.symbols) {return false, .Allocation_Failed}
	defer delete(seen, input.scratch)
	state := Retained_Package_Binding_Check{input, artifact, package_scope, seen}
	file_count := 0
	current_seen := false
	for file, index in input.declaration_files {
		if file.scope == 0 || u64(file.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		scope := artifact.scopes[int(file.scope) - 1]
		if scope.kind != .File || scope.parent != package_scope {continue}
		for earlier in input.declaration_files[:index] {
			if earlier.scope == file.scope || earlier.file == file.file {return false, .None}
		}
		view, view_error := source.view(file.snapshot)
		root, root_error := syntax.node(file.tree, 1)
		if view_error != .None || root_error != .None || view.file != file.file ||
		   root.kind != .File || root.span != (source.Span{view.file, 0, u64(len(view.text))}) {
			return false, .Invalid_Value
		}
		if file.scope == current_scope {
			if file.snapshot != input.snapshot || file.tree != input.tree {return false, .None}
			current_seen = true
		}
		file_count += 1
		complete, error := retained_scope_items_complete(&state, file, 1)
		if error != .None || !complete {return false, error}
	}
	if !current_seen || file_count == 0 {return false, .None}
	actual_files := 0
	for scope in artifact.scopes {
		if scope.kind == .File && scope.parent == package_scope {actual_files += 1}
	}
	if actual_files != file_count {return false, .None}
	for edge in artifact.usings {
		if edge.scope == package_scope ||
		   (artifact.scopes[int(edge.scope) - 1].kind == .File &&
		    artifact.scopes[int(edge.scope) - 1].parent == package_scope) {return false, .None}
	}
	for symbol, index in artifact.symbols {
		scope := artifact.scopes[int(symbol.scope) - 1]
		if (symbol.scope == package_scope || scope.kind == .File && scope.parent == package_scope) &&
		   !seen[index] {return false, .None}
	}
	return true, .None
}

Retained_Package_Scope_Evidence :: struct {
	selected_graph_complete: bool,
	import_bindings_complete: bool,
	universe_complete: bool,
	universe_names: []string,
}

@(require_results)
retained_package_bindings_complete :: proc(input: Retained_Check_Input, evidence: Retained_Package_Scope_Evidence) -> (bool, Error) {
	report: Uncovered_Report
	if _, error := retained_check_node(input, &report); error != .None {return false, error}
	if !evidence.selected_graph_complete || !evidence.import_bindings_complete ||
	   !evidence.universe_complete || !input.conditional_sources_complete || len(evidence.universe_names) == 0 {
		return false, .None
	}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	if artifact.scopes[int(input.scope) - 1].kind != .File || checker.universe_scope == 0 ||
	   u64(checker.universe_scope) > u64(len(artifact.scopes)) {return false, .None}
	universe := checker.universe_scope
	universe_scope := artifact.scopes[int(universe) - 1]
	pkg := artifact.scopes[int(input.scope) - 1].parent
	if universe_scope.kind != .Universe || universe_scope.parent != 0 ||
	   pkg == 0 || u64(pkg) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(pkg) - 1].kind != .Package ||
	   artifact.scopes[int(pkg) - 1].parent != universe {return false, .None}
	if len(checker.universe) != len(evidence.universe_names) {return false, .None}
	for name, index in evidence.universe_names {
		if name == "" || name == "_" {return false, .None}
		for earlier in evidence.universe_names[:index] {
			if earlier == name {return false, .None}
		}
		matches := 0
		for binding in checker.universe {
			if binding.symbol == 0 || u64(binding.symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
			symbol := artifact.symbols[int(binding.symbol) - 1]
			if symbol.scope != universe || member_name(artifact, symbol) != name {continue}
			if symbol.type != binding.operand.type {return false, .None}
			#partial switch binding.operand.mode {
			case .Type:
				if symbol.kind != .Type_Name || binding.operand.type == 0 {return false, .None}
			case .Constant:
				if symbol.kind != .Constant || binding.operand.type == 0 || binding.operand.exact == 0 {return false, .None}
			case .Builtin:
				if symbol.kind != .Builtin || binding.operand.builtin == 0 {return false, .None}
			case .Value:
				if symbol.kind != .Nil || binding.operand.type == 0 {return false, .None}
			case:
				return false, .None
			}
			matches += 1
		}
		if matches != 1 {return false, .None}
	}
	for edge in artifact.usings {
		if edge.scope == 0 || u64(edge.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		scope := artifact.scopes[int(edge.scope) - 1]
		if scope.kind == .Universe || scope.kind == .Package || scope.kind == .File {return false, .None}
	}
	for imported in checker.imports {
		if imported.symbol == 0 || u64(imported.symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
		if imported.target == 0 || u64(imported.target) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		target_scope := artifact.scopes[int(imported.target) - 1]
		symbol := artifact.symbols[int(imported.symbol) - 1]
		if target_scope.kind != .Package || target_scope.parent != universe || symbol.kind != .Import_Name {
			return false, .None
		}
	}
	for symbol, i in artifact.symbols {
		if symbol.scope == 0 || u64(symbol.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		scope := artifact.scopes[int(symbol.scope) - 1]
		if scope.kind != .Universe && scope.kind != .Package && scope.kind != .File {continue}
		name := member_name(artifact, symbol)
		if name == "" || name == "_" {continue}
		if symbol.scope == universe {
			found := false
			for binding in checker.universe {
				if binding.symbol == Symbol_ID(i + 1) {found = true; break}
			}
			if !found {return false, .None}
		}
		for previous in artifact.symbols[:i] {
			if previous.scope == 0 || u64(previous.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
			other_scope := artifact.scopes[int(previous.scope) - 1]
			same := previous.scope == symbol.scope ||
			        (scope.kind == .File && other_scope.kind == .Package && scope.parent == previous.scope) ||
			        (scope.kind == .Package && other_scope.kind == .File && other_scope.parent == symbol.scope)
			if same && member_name(artifact, previous) == name {return false, .None}
		}
	}
	for scope, index in artifact.scopes {
		if scope.kind != .Package || scope.parent != universe {continue}
		package_scope := Scope_ID(index + 1)
		file_index := -1
		for file, i in input.declaration_files {
			if file.scope == 0 || u64(file.scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
			if artifact.scopes[int(file.scope) - 1].parent == package_scope {
				file_index = i
				break
			}
		}
		if file_index < 0 {return false, .None}
		file := input.declaration_files[file_index]
		file_input := input
		file_input.scope, file_input.tree, file_input.snapshot, file_input.node = file.scope, file.tree, file.snapshot, 1
		file_input.number_reader, file_input.text_reader = file.number_reader, file.text_reader
		complete, error := retained_package_bindings_enumerated(file_input)
		if error != .None || !complete {return false, error}
	}
	return true, .None
}
