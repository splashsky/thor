package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Program_When_State :: enum {Unresolved, Resolving, Resolved}

@(private="package")
Retained_Program_When_Source :: struct {
	file_index: int,
	node: syntax.Node_ID,
	parent: int,
	state: Retained_Program_When_State,
	selected: syntax.Node_ID,
	reachable: bool,
}

@(private="package")
Retained_Program_When_Name :: struct {
	file_index, source: int,
	name: string,
	file_private: bool,
}

@(private="package")
Retained_Program_When_Graph :: struct {
	input: Retained_Program_Input,
	checker: Retained_Checker,
	files: []Retained_Program_File_State,
	packages: []Scope_ID,
	contexts: []Retained_Declaration_File,
	sink: ^Retained_Diagnostic_Sink,
	foreign_pending: ^Retained_Pending_Foreign,
	name_index: ^Retained_Name_Index,
	capacity, text_capacity: int,
	sources: [dynamic]Retained_Program_When_Source,
	names: [dynamic]Retained_Program_When_Name,
	stopped: bool,
	result: Retained_Program_Result,
}

@(private="package", require_results)
retained_program_when_parent :: proc(graph: ^Retained_Program_When_Graph, file_index: int, id: syntax.Node_ID) -> (int, Error) {
	tree := graph.input.files[file_index].tree
	node, error := syntax.node(tree, id)
	if error != .None {return -1, .Invalid_Value}
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(tree, parent)
		if ancestor_error != .None {return -1, .Invalid_Value}
		if ancestor.kind == .When_Statement {
			for source, index in graph.sources {
				if source.file_index == file_index && source.node == parent {return index, .None}
			}
			return -1, .Invalid_Value
		}
		parent = ancestor.parent
	}
	return -1, .None
}

@(private="package", require_results)
retained_program_when_next :: proc(tree: syntax.Tree, current: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	child, child_error := syntax.first_child(tree, current)
	if child_error != .None {return 0, .Invalid_Value}
	if child != 0 {return child, .None}
	at := current
	for at != 0 {
		sibling, sibling_error := syntax.next_sibling(tree, at)
		if sibling_error != .None {return 0, .Invalid_Value}
		if sibling != 0 {return sibling, .None}
		node, node_error := syntax.node(tree, at)
		if node_error != .None {return 0, .Invalid_Value}
		at = node.parent
	}
	return 0, .None
}

@(private="package", require_results)
retained_program_when_add_name :: proc(graph: ^Retained_Program_When_Graph, file_index, owner: int, id: syntax.Node_ID, file_private: bool) -> Error {
	file := graph.input.files[file_index]
	view, view_error := source.view(file.snapshot)
	node, node_error := syntax.node(file.tree, id)
	if view_error != .None || node_error != .None || node.kind != .Name ||
	   node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return .Invalid_Value}
	name := view.text[int(node.span.start):int(node.span.end)]
	if name != "" && name != "_" {
		if append(&graph.names, Retained_Program_When_Name{file_index, owner, name, file_private}) != 1 {
			return .Allocation_Failed
		}
	}
	return .None
}

@(private="package", require_results)
retained_program_when_scan :: proc(graph: ^Retained_Program_When_Graph, order: []int) -> Error {
	graph.sources = make([dynamic]Retained_Program_When_Source, 0, 0, graph.input.scratch)
	graph.names = make([dynamic]Retained_Program_When_Name, 0, 0, graph.input.scratch)
	for pkg in order {
		for file, index in graph.input.files {
			if file.package_index != pkg {continue}
			for current := syntax.Node_ID(1); current != 0; {
				node, node_error := syntax.node(file.tree, current)
				if node_error != .None {return .Invalid_Value}
				if node.kind == .When_Statement {
					namespace, namespace_error := retained_when_namespace_item(file.tree, current)
					if namespace_error != .None {return namespace_error}
					if namespace {
						parent, parent_error := retained_program_when_parent(graph, index, current)
						if parent_error != .None {return parent_error}
						if append(&graph.sources, Retained_Program_When_Source{file_index = index, node = current, parent = parent}) != 1 {
							return .Allocation_Failed
						}
					}
				}
				next, next_error := retained_program_when_next(file.tree, current)
				if next_error != .None {return next_error}
				current = next
			}
		}
	}
	for file, index in graph.input.files {
		view, view_error := source.view(file.snapshot)
		if view_error != .None {return .Invalid_Value}
		for current := syntax.Node_ID(1); current != 0; {
			node, node_error := syntax.node(file.tree, current)
			if node_error != .None {return .Invalid_Value}
			if node.kind == .Value_Declaration || node.kind == .Foreign_Value_Declaration ||
			   node.kind == .Foreign_Import_Declaration || node.kind == .Import_Declaration {
				namespace, namespace_error := retained_when_namespace_item(file.tree, current)
				if namespace_error != .None {return namespace_error}
				if namespace {
					owner, parent_error := retained_program_when_parent(graph, index, current)
					if parent_error != .None {return parent_error}
					if owner >= 0 {
						if node.kind == .Foreign_Import_Declaration {
							item := current
							if node.parent != 0 {
								parent, parent_node_error := syntax.node(file.tree, node.parent)
								if parent_node_error != .None {return .Invalid_Value}
								if parent.kind == .Attributed_Declaration {item = node.parent}
							}
							_, _, name, exported, matched, import_error := retained_foreign_import(file.tree, item, view.text, graph.input.foreign_import_paths)
							if import_error != .None {return import_error}
							if !matched {name = ""}
							if append(&graph.names, Retained_Program_When_Name{index, owner, name, !exported && matched}) != 1 {return .Allocation_Failed}
						} else if node.kind == .Import_Declaration {
							if append(&graph.names, Retained_Program_When_Name{index, owner, "", true}) != 1 {return .Allocation_Failed}
						} else {
							file_private := false
							if node.kind == .Value_Declaration {
								private, private_error := retained_when_other_file_private_value(graph.contexts[index], node, view.text)
								if private_error != .None {return private_error}
								file_private = private
							}
							part, part_error := syntax.first_child(file.tree, current)
							if part_error != .None {return .Invalid_Value}
							for part != 0 {
								child, child_error := syntax.node(file.tree, part)
								if child_error != .None {return .Invalid_Value}
								if child.kind == .Name {
									if error := retained_program_when_add_name(graph, index, owner, part, file_private); error != .None {return error}
								} else if child.kind == .Name_List {
									name, name_error := syntax.first_child(file.tree, part)
									if name_error != .None {return .Invalid_Value}
									for name != 0 {
										if error := retained_program_when_add_name(graph, index, owner, name, file_private); error != .None {return error}
										name, name_error = syntax.next_sibling(file.tree, name)
										if name_error != .None {return .Invalid_Value}
									}
								}
								part, part_error = syntax.next_sibling(file.tree, part)
								if part_error != .None {return .Invalid_Value}
							}
						}
					}
				}
			}
			next, next_error := retained_program_when_next(file.tree, current)
			if next_error != .None {return next_error}
			current = next
		}
	}
	return .None
}

@(private="package", require_results)
retained_program_when_contains :: proc(tree: syntax.Tree, container, item: syntax.Node_ID) -> (bool, Error) {
	at := item
	for at != 0 {
		if at == container {return true, .None}
		node, error := syntax.node(tree, at)
		if error != .None {return false, .Invalid_Value}
		at = node.parent
	}
	return false, .None
}

@(private="package", require_results)
retained_program_when_active :: proc(input: Retained_Check_Input, file: Retained_Declaration_File, id: syntax.Node_ID) -> (bool, bool, Error) {
	if input.conditional_sources == nil {return false, false, .None}
	graph := (^Retained_Program_When_Graph)(input.conditional_sources)
	file_index := -1
	for entry, index in graph.files {
		if entry.scope == file.scope {file_index = index; break}
	}
	if file_index < 0 {return false, false, .Invalid_Scope}
	node, error := syntax.node(file.tree, id)
	if error != .None {return false, false, .Invalid_Value}
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(file.tree, parent)
		if ancestor_error != .None {return false, false, .Invalid_Value}
		if ancestor.kind == .When_Statement {
			found := false
			for entry in graph.sources {
				if entry.file_index != file_index || entry.node != parent {continue}
				found = true
				if entry.state != .Resolved {return false, false, .None}
				if !entry.reachable || entry.selected == 0 {return true, false, .None}
				inside, contains_error := retained_program_when_contains(file.tree, entry.selected, id)
				if contains_error != .None {return false, false, contains_error}
				if !inside {return true, false, .None}
				break
			}
			if !found {return false, false, .Invalid_Value}
		}
		parent = ancestor.parent
	}
	return true, true, .None
}

@(private="package", require_results)
retained_program_when_resolve :: proc(graph: ^Retained_Program_When_Graph, index: int, input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if index < 0 || index >= len(graph.sources) {return .Invalid_Value}
	if graph.sources[index].state == .Resolved {return .None}
	if graph.sources[index].state == .Resolving {return retained_uncovered_node(input, report)}
	graph.sources[index].state = .Resolving
	defer if graph.sources[index].state == .Resolving {graph.sources[index].state = .Unresolved}
	entry := graph.sources[index]
	if entry.parent >= 0 {
		if error := retained_program_when_resolve(graph, entry.parent, input, report); error != .None {return error}
		parent := graph.sources[entry.parent]
		reachable, error := retained_program_when_contains(graph.input.files[entry.file_index].tree, parent.selected, entry.node)
		if error != .None {return error}
		if !parent.reachable || parent.selected == 0 || !reachable {
			graph.sources[index].state = .Resolved
			return .None
		}
	}
	file := graph.input.files[entry.file_index]
	owner := &graph.files[entry.file_index]
	check := retained_program_context(graph.input, graph.checker, owner.scope, graph.packages[graph.input.runtime_package], entry.file_index, graph.contexts, graph.sink)
	check.node = entry.node
	check.conditional_sources = rawptr(graph)
	selected, branch_error := retained_when_branch(check, report)
	if branch_error != .None {return branch_error}
	start := owner.count
	added, statements, collect_error := retained_collect_when_pending_foreign_selected(
		check, owner.declarations[owner.count:], owner.statements[owner.statement_count:], graph.foreign_pending, report, selected, true, true,
	)
	owner.count += added
	owner.statement_count += statements
	if collect_error != .None {return collect_error}
	site, registration_error := retained_program_register_declarations(
		graph.checker, file, owner.scope, owner.declarations[start:owner.count],
		file.package_index == graph.input.runtime_package, true,
	)
	if registration_error == .Uncovered_Construct {
		graph.result = {stage = .Collection, first = site.span, first_kind = .Attributed_Declaration}
		graph.stopped = true
		return registration_error
	}
	if registration_error != .None {return registration_error}
	count, name_error := retained_name_index_validate(graph.name_index, (^Retained_Checker_Data)(graph.checker).artifact, nil, nil, nil)
	if name_error == .Exhausted {
		graph.result, name_error = retained_program_name_findings((^Retained_Checker_Data)(graph.checker).artifact, graph.sink, graph.contexts, graph.capacity, graph.text_capacity, graph.input.scratch)
		graph.stopped = true
		return name_error
	}
	if name_error != .None {return name_error}
	if count != 0 {return .Invalid_Value}
	graph.sources[index].selected = selected
	graph.sources[index].reachable = true
	graph.sources[index].state = .Resolved
	return .None
}

@(private="package", require_results)
retained_program_when_force :: proc(input: Retained_Check_Input, name: string, report: ^Uncovered_Report) -> Error {
	if input.conditional_sources == nil || report == nil {return .Invalid_Value}
	graph := (^Retained_Program_When_Graph)(input.conditional_sources)
	if graph.checker != input.checker {return retained_uncovered_node(input, report)}
	file_index := -1
	for file, index in graph.files {
		if file.scope == input.scope {file_index = index; break}
	}
	if file_index < 0 {return retained_uncovered_node(input, report)}
	pkg := graph.input.files[file_index].package_index
	for candidate in graph.names {
		if candidate.name != "" && candidate.name != name {continue}
		if graph.input.files[candidate.file_index].package_index != pkg ||
		   candidate.file_private && candidate.file_index != file_index {continue}
		if error := retained_program_when_resolve(graph, candidate.source, input, report); error != .None {return error}
	}
	return .None
}
