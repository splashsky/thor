package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:mem"

Retained_Program_File :: struct {
	package_index: int,
	snapshot: source.Snapshot,
	tree: syntax.Tree,
	declaration_capacity, statement_capacity: int,
	number_reader: Number_Literal_Reader,
	text_reader: Text_Literal_Reader,
}

Retained_Program_Import :: struct {
	file_index: int,
	declaration: syntax.Node_ID,
	target_package: int,
	name: string,
	name_span: source.Span,
	intrinsics: bool,
	builtin: bool,
}

Retained_Program_Input :: struct {
	package_count: int,
	initial_package, runtime_package: int,
	files: []Retained_Program_File,
	imports: []Retained_Program_Import,
	foreign_import_paths: []Retained_Foreign_Import_Path,
	description: target.Description,
	options: Check_Options,
	universe_metadata: Retained_Universe_Metadata,
	intrinsics_metadata: Retained_Intrinsics_Metadata,
	file_reader: Retained_File_Reader,
	source_location_policy: Retained_Source_Location_Policy,
	source_location_files: []Retained_Source_Location_File,
	package_inventory: Retained_Package_Inventory,
	error_limit: int,
	scratch: mem.Allocator,
	panic_policy: Retained_Panic_Policy,
	target_features_proven: bool,
}

Retained_Program_Stage :: enum {
	Collection,
	Imports,
	Names,
	When,
	Resolution = 5,
	Directives,
	Bodies,
	Entry,
	Completeness,
}

Retained_Program_Result :: struct {
	stage: Retained_Program_Stage,
	first: source.Span,
	first_kind: syntax.Kind,
	first_builtin: Builtin_ID,
	first_is_builtin: bool,
}

@(private="package")
Retained_Program_File_State :: struct {
	scope: Scope_ID,
	declarations: []Collected_Declaration,
	statements: []syntax.Node_ID,
	count, statement_count: int,
}

@(private="package")
Retained_Program_Body :: struct {
	file_index: int,
	symbol: Symbol_ID,
	expression: syntax.Node_ID,
}

@(private="package")
Retained_Program_When :: struct {
	file_index: int,
	node: syntax.Node_ID,
	complete: bool,
}

@(private="package", require_results)
retained_program_context :: proc(input: Retained_Program_Input, checker: Retained_Checker, scope, runtime_scope: Scope_ID, index: int, contexts: []Retained_Declaration_File, sink: ^Retained_Diagnostic_Sink) -> Retained_Check_Input {
	file := input.files[index]
	return {
		checker = checker, tree = file.tree, scope = scope, snapshot = file.snapshot,
		description = input.description, options = input.options, scratch = input.scratch,
		diagnostics = sink, declaration_files = contexts, runtime_scope = runtime_scope,
		number_reader = file.number_reader, text_reader = file.text_reader,
		file_reader = input.file_reader,
		foreign_import_paths = input.foreign_import_paths,
		source_location_policy = input.source_location_policy,
		source_location_files = input.source_location_files,
		package_inventory = input.package_inventory,
		panic_policy = input.panic_policy,
		target_features_proven = input.target_features_proven,
	}
}

@(private="package", require_results)
retained_program_uncovered :: proc(stage: Retained_Program_Stage, report: ^Uncovered_Report) -> (Retained_Program_Result, Error) {
	if report.node_total == 0 && report.builtin_total == 0 {return {}, .Invalid_Value}
	return {
		stage = stage, first = report.first, first_kind = report.first_kind,
		first_builtin = report.first_builtin, first_is_builtin = report.first_is_builtin,
	}, .Uncovered_Construct
}

@(private="package", require_results)
retained_program_collection_site :: proc(tree: syntax.Tree, first: syntax.Node_Ref, kind: syntax.Kind) -> (syntax.Node_Ref, syntax.Kind, Error) {
	if kind != .Region {return first, kind, .None}
	child, child_error := syntax.first_child(tree, first.id)
	if child_error != .None {return {}, .Invalid, .Invalid_Value}
	if child == 0 {return first, kind, .None}
	next, next_error := syntax.next_sibling(tree, child)
	node, node_error := syntax.node(tree, child)
	if next_error != .None || node_error != .None {return {}, .Invalid, .Invalid_Value}
	if next != 0 || (node.kind != .Foreign_Block_Declaration && node.kind != .Foreign_Import_Declaration) {
		return first, kind, .None
	}
	return {child, node.span}, node.kind, .None
}

@(private="package", require_results)
retained_program_foreign_capacity :: proc(tree: syntax.Tree, paths: []Retained_Foreign_Import_Path) -> (blocks, members, whens, imports: int, first_unproven: source.Span, failure: Error) {
	current := syntax.Node_ID(1)
	for current != 0 {
		node, node_error := syntax.node(tree, current)
		if node_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
		if node.kind == .Foreign_Block_Declaration {
			if blocks == max(int) {return 0, 0, 0, 0, {}, .Too_Large}
			blocks += 1
		} else if node.kind == .Foreign_Value_Declaration {
			names, names_error := syntax.first_child(tree, current)
			if names_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			if names != 0 {
				names_node, names_node_error := syntax.node(tree, names)
				if names_node_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
				if names_node.kind == .Name_List {
					name, name_error := syntax.first_child(tree, names)
					if name_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
					for name != 0 {
						if members == max(int) {return 0, 0, 0, 0, {}, .Too_Large}
						members += 1
						name, name_error = syntax.next_sibling(tree, name)
						if name_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
					}
				}
			}
		} else if node.kind == .When_Statement {
			if whens == max(int) {return 0, 0, 0, 0, {}, .Too_Large}
			whens += 1
		} else if node.kind == .Foreign_Import_Declaration {
			if imports == max(int) {return 0, 0, 0, 0, {}, .Too_Large}
			imports += 1
			list := syntax.Node_ID(0)
			part, part_error := syntax.first_child(tree, current)
			if part_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			for part != 0 {
				part_node, part_node_error := syntax.node(tree, part)
				if part_node_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
				if part_node.kind == .Foreign_Path_List {
					if list != 0 {return 0, 0, 0, 0, {}, .Invalid_Value}
					list = part
				}
				part, part_error = syntax.next_sibling(tree, part)
				if part_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			}
			if list == 0 {return 0, 0, 0, 0, {}, .Invalid_Value}
			list_node, list_error := syntax.node(tree, list)
			if list_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			first, token_error := syntax.token(tree, list_node.tokens.start)
			path, path_error := syntax.first_child(tree, list)
			if token_error != .None || path_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			proven := false
			if first.kind == .Open_Brace {
				proven = path != 0
			} else {
				for entry in paths {
					if entry.file != node.span.file || entry.declaration != current {continue}
					if proven || entry.path == "" {return 0, 0, 0, 0, {}, .Invalid_Value}
					proven = true
				}
			}
			if !proven && first_unproven.file == 0 {first_unproven = node.span}
		}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
		if child != 0 {current = child; continue}
		for current != 0 {
			sibling, sibling_error := syntax.next_sibling(tree, current)
			if sibling_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			if sibling != 0 {current = sibling; break}
			parent, parent_error := syntax.node(tree, current)
			if parent_error != .None {return 0, 0, 0, 0, {}, .Invalid_Value}
			current = parent.parent
		}
	}
	return blocks, members, whens, imports, first_unproven, .None
}

@(private="package", require_results)
retained_program_register_declarations :: proc(checker: Retained_Checker, file: Retained_Program_File, scope: Scope_ID, declarations: []Collected_Declaration, runtime: bool, selected := false) -> (syntax.Node_Ref, Error) {
	data := (^Retained_Checker_Data)(checker)
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	for declaration in declarations {
		kind, kind_error := symbol_kind(data.artifact, declaration.symbol)
		if kind_error != .None {return {}, kind_error}
		if kind != .Constant && kind != .Procedure && kind != .Variable {continue}
		if error := retained_register_entity_declaration(checker, scope, declaration); error != .None {return {}, error}
		if selected {
			for &entry in data.declarations {
				if entry.collected.symbol == declaration.symbol {entry.conditional_selected = true; break}
			}
		}
		if !runtime || kind == .Variable {continue}
		builtin, attribute_error := retained_runtime_builtin_attribute(file.tree, declaration.declaration, view.text, file.text_reader)
		if attribute_error != .None {
			node, node_error := syntax.node(file.tree, declaration.declaration)
			if node_error != .None {return {}, .Invalid_Value}
			return {declaration.declaration, node.span}, attribute_error
		}
		if builtin {
			if error := retained_universe_add_declaration(checker, declaration.symbol, file.snapshot); error != .None {
				return {}, error
			}
		}
	}
	return {}, .None
}

@(require_results)
retained_check_program :: proc(input: Retained_Program_Input) -> (Retained_Program_Result, Error) {
	if input.package_count <= 0 || len(input.files) == 0 ||
	   input.initial_package < 0 || input.initial_package >= input.package_count ||
	   input.runtime_package < 0 || input.runtime_package >= input.package_count ||
	   input.error_limit < 0 {return {}, .Invalid_Value}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	artifact, artifact_error := create_artifact(input.scratch)
	if artifact_error != .None {return {}, artifact_error}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, input.scratch)
	if checker_error != .None {return {}, checker_error}
	defer destroy_retained_checker(&checker)
	universe, universe_error := artifact_scope(artifact, 0, .Universe)
	if universe_error != .None {return {}, universe_error}
	if error := retained_initialize_universe(checker, universe, input.description, input.options, input.universe_metadata); error != .None {
		return {}, error
	}
	packages := make([]Scope_ID, input.package_count, input.scratch)
	files := make([]Retained_Program_File_State, len(input.files), input.scratch)
	defer {
		for file in files {
			if file.declarations != nil {delete(file.declarations, input.scratch)}
			if file.statements != nil {delete(file.statements, input.scratch)}
		}
		if files != nil {delete(files, input.scratch)}
		if packages != nil {delete(packages, input.scratch)}
	}
	if len(packages) != input.package_count || len(files) != len(input.files) {return {}, .Allocation_Failed}
	for &scope in packages {
		scope_error: Error
		scope, scope_error = artifact_scope(artifact, universe, .Package)
		if scope_error != .None {return {}, scope_error}
	}
	for file, index in input.files {
		if file.package_index < 0 || file.package_index >= len(packages) ||
		   file.declaration_capacity < 0 || file.statement_capacity < 0 {
			return {}, .Invalid_Value
		}
		file_scope, scope_error := artifact_scope(artifact, packages[file.package_index], .File)
		if scope_error != .None {return {}, scope_error}
		files[index].scope = file_scope
		files[index].declarations = make([]Collected_Declaration, file.declaration_capacity, input.scratch)
		files[index].statements = make([]syntax.Node_ID, file.statement_capacity, input.scratch)
		if len(files[index].declarations) != file.declaration_capacity {return {}, .Allocation_Failed}
		if len(files[index].statements) != file.statement_capacity {return {}, .Allocation_Failed}
	}
	foreign_member_capacity, foreign_block_capacity, foreign_when_capacity, foreign_import_capacity := 0, 0, 0, 0
	first_unproven_foreign_path: source.Span
	for file in input.files {
		blocks, members, whens, imports, first_unproven, capacity_error := retained_program_foreign_capacity(file.tree, input.foreign_import_paths)
		if capacity_error != .None {return {}, capacity_error}
		if first_unproven_foreign_path.file == 0 {first_unproven_foreign_path = first_unproven}
		if members > max(int) - foreign_member_capacity || imports > max(int) - foreign_import_capacity ||
		   blocks > max(int) - foreign_block_capacity || whens > max(int) - foreign_when_capacity {
			return {}, .Too_Large
		}
		foreign_member_capacity += members
		foreign_block_capacity += blocks
		foreign_when_capacity += whens
		foreign_import_capacity += imports
	}
	foreign_blocks := make([]Retained_Pending_Foreign_Block, foreign_block_capacity, input.scratch)
	foreign_members := make([]Retained_Pending_Foreign_Member, foreign_member_capacity, input.scratch)
	foreign_whens := make([]Retained_Pending_Foreign_When, foreign_when_capacity, input.scratch)
	foreign_imports := make([]Retained_Pending_Foreign_Import, foreign_import_capacity, input.scratch)
	defer {
		if foreign_blocks != nil {delete(foreign_blocks, input.scratch)}
		if foreign_members != nil {delete(foreign_members, input.scratch)}
		if foreign_whens != nil {delete(foreign_whens, input.scratch)}
		if foreign_imports != nil {delete(foreign_imports, input.scratch)}
	}
	if len(foreign_blocks) != foreign_block_capacity || len(foreign_members) != foreign_member_capacity ||
	   len(foreign_whens) != foreign_when_capacity || len(foreign_imports) != foreign_import_capacity {
		return {}, .Allocation_Failed
	}
	foreign_pending := Retained_Pending_Foreign{
		blocks = foreign_blocks, members = foreign_members, whens = foreign_whens, imports = foreign_imports,
	}
	for file, index in input.files {
		owner := &files[index]
		collected, collection_error := collect_retained_pending_file_foreign_declarations(
			artifact, packages[file.package_index], owner.scope, file.snapshot, file.tree, owner.declarations,
			&foreign_pending, file.text_reader, input.foreign_import_paths,
		)
		if collection_error != .None {return {}, collection_error}
		owner.count = collected.count
		first: syntax.Node_Ref
		first_kind: syntax.Kind
		for count, kind in collected.uncovered_kinds {
			if count == 0 || syntax.Kind(kind) == .Expression_Statement {continue}
			candidate := collected.uncovered_first[kind]
			if first.id == 0 || candidate.span.start < first.span.start {
				first = candidate
				first_kind = syntax.Kind(kind)
			}
		}
		if first.id != 0 {
			site, site_kind, site_error := retained_program_collection_site(file.tree, first, first_kind)
			if site_error != .None {return {}, site_error}
			return {stage = .Collection, first = site.span, first_kind = site_kind}, .Uncovered_Construct
		}
	}
	for file, index in input.files {
		owner := &files[index]
		site, error := retained_program_register_declarations(checker, file, owner.scope, owner.declarations[:owner.count], file.package_index == input.runtime_package)
		if error == .Uncovered_Construct {
			return {stage = .Collection, first = site.span, first_kind = .Attributed_Declaration}, error
		}
		if error != .None {return {}, error}
	}
	intrinsics, builtin := Scope_ID(0), Scope_ID(0)
	for imp, index in input.imports {
		if imp.file_index < 0 || imp.file_index >= len(files) {return {}, .Invalid_Value}
		file := input.files[imp.file_index]
		node, node_error := syntax.node(file.tree, imp.declaration)
		if node_error != .None || node.kind != .Import_Declaration ||
		   imp.name_span.file != node.span.file || imp.name_span.start < node.span.start ||
		   imp.name_span.end > node.span.end || imp.name_span.end < imp.name_span.start {
			return {}, .Invalid_Value
		}
		required, attributes_supported, attributes_error := retained_import_attributes(file.tree, imp.declaration, file.snapshot)
		if attributes_error != .None {return {}, attributes_error}
		if !attributes_supported {return {stage = .Imports, first = node.span, first_kind = node.kind}, .Uncovered_Construct}
		for previous in input.imports[:index] {
			if previous.file_index == imp.file_index && previous.declaration == imp.declaration {return {}, .Invalid_Value}
		}
		target_scope: Scope_ID
		if imp.intrinsics && imp.builtin {return {}, .Invalid_Value}
		if imp.builtin {
			if builtin == 0 {
				scope_error: Error
				builtin, scope_error = artifact_scope(artifact, universe, .Package)
				if scope_error != .None {return {}, scope_error}
				if error := retained_initialize_builtin_package(checker, builtin); error != .None {return {}, error}
			}
			target_scope = builtin
		} else if imp.intrinsics {
			if intrinsics == 0 {
				if input.intrinsics_metadata.target_known && input.intrinsics_metadata.description != input.description {
					return {}, .Invalid_Value
				}
				scope_error: Error
				intrinsics, scope_error = artifact_scope(artifact, universe, .Package)
				if scope_error != .None {return {}, scope_error}
				if error := retained_initialize_intrinsics(checker, intrinsics, input.intrinsics_metadata); error != .None {return {}, error}
			}
			target_scope = intrinsics
		} else {
			if imp.target_package < 0 || imp.target_package >= len(packages) {
				return {stage = .Imports, first = node.span, first_kind = node.kind}, .Uncovered_Construct
			}
			target_scope = packages[imp.target_package]
		}
		symbol, import_error := collect_retained_import(checker, files[imp.file_index].scope, target_scope, imp.name, imp.name_span)
		if import_error != .None {return {}, import_error}
		if required {
			data := (^Retained_Checker_Data)(checker)
			if len(data.imports) == 0 || data.imports[len(data.imports) - 1].symbol != symbol {return {}, .Invalid_Value}
			data.imports[len(data.imports) - 1].required_by_attribute = true
		}
	}
	for file, file_index in input.files {
		item, item_error := syntax.first_child(file.tree, 1)
		if item_error != .None {return {}, .Invalid_Value}
		for item != 0 {
			node, node_error := syntax.node(file.tree, item)
			if node_error != .None {return {}, .Invalid_Value}
			declaration := item
			if node.kind == .Attributed_Declaration {
				list, list_error := syntax.first_child(file.tree, item)
				if list_error != .None || list == 0 {return {}, .Invalid_Value}
				candidate, candidate_error := syntax.next_sibling(file.tree, list)
				if candidate_error != .None || candidate == 0 {return {}, .Invalid_Value}
				inner, inner_error := syntax.node(file.tree, candidate)
				if inner_error != .None {return {}, .Invalid_Value}
				if inner.kind == .Import_Declaration {declaration = candidate}
			}
			import_node, import_node_error := syntax.node(file.tree, declaration)
			if import_node_error != .None {return {}, .Invalid_Value}
			if import_node.kind == .Import_Declaration {
				found := false
				for imp in input.imports {
					if imp.file_index == file_index && imp.declaration == declaration {found = true; break}
				}
				if !found {return {stage = .Imports, first = import_node.span, first_kind = import_node.kind}, .Uncovered_Construct}
			}
			item, item_error = syntax.next_sibling(file.tree, item)
			if item_error != .None {return {}, .Invalid_Value}
		}
	}
	if first_unproven_foreign_path.file != 0 {
		return {
			stage = .Imports, first = first_unproven_foreign_path, first_kind = .Foreign_Import_Declaration,
		}, .Uncovered_Construct
	}
	capacity, text_capacity := 0, 0
	for file in input.files {
		view, view_error := source.view(file.snapshot)
		if view_error != .None {return {}, .Invalid_Value}
		if file.declaration_capacity > max(int) - capacity || len(view.text) > max(int) - text_capacity {
			return {}, .Too_Large
		}
		capacity += file.declaration_capacity
		text_capacity += len(view.text)
	}
	if capacity > (max(int) - text_capacity) / 256 {return {}, .Too_Large}
	text_capacity += capacity * 256
	messages := make([]diagnostic.Message, capacity, input.scratch)
	labels := make([]diagnostic.Label, capacity, input.scratch)
	notes := make([]string, capacity, input.scratch)
	text := make([]u8, text_capacity, input.scratch)
	name_messages := make([]diagnostic.Message, capacity, input.scratch)
	name_labels := make([]diagnostic.Label, capacity, input.scratch)
	name_text := make([]u8, text_capacity, input.scratch)
	contexts := make([]Retained_Declaration_File, len(input.files), input.scratch)
	bodies := make([]Retained_Program_Body, capacity, input.scratch)
	defer {
		if messages != nil {delete(messages, input.scratch)}
		if labels != nil {delete(labels, input.scratch)}
		if notes != nil {delete(notes, input.scratch)}
		if text != nil {delete(text, input.scratch)}
		if name_messages != nil {delete(name_messages, input.scratch)}
		if name_labels != nil {delete(name_labels, input.scratch)}
		if name_text != nil {delete(name_text, input.scratch)}
		if contexts != nil {delete(contexts, input.scratch)}
		if bodies != nil {delete(bodies, input.scratch)}
	}
	if len(messages) != capacity || len(labels) != capacity || len(notes) != capacity ||
	   len(text) != text_capacity || len(name_messages) != capacity ||
	   len(name_labels) != capacity || len(name_text) != text_capacity ||
	   len(contexts) != len(input.files) || len(bodies) != capacity {return {}, .Allocation_Failed}
	for file, index in input.files {
		view, view_error := source.view(file.snapshot)
		if view_error != .None {return {}, .Invalid_Value}
		for previous in contexts[:index] {
			if previous.file == view.file {return {}, .Invalid_Value}
		}
		contexts[index] = {
			file = view.file, scope = files[index].scope, snapshot = file.snapshot, tree = file.tree,
			number_reader = file.number_reader, text_reader = file.text_reader,
		}
	}
	limit := input.error_limit if input.error_limit > 0 else 36
	sink := Retained_Diagnostic_Sink{
		messages = messages, labels = labels, notes = notes, text = text, error_limit = limit,
		warnings_as_errors = input.options.warnings_as_errors,
	}
	name_index: Retained_Name_Index
	defer retained_name_index_destroy(&name_index)
	if index_error := retained_name_index_init(&name_index, artifact, input.scratch); index_error != .None {
		return {}, index_error
	}
	count, name_error := retained_name_index_initial_validate(&name_index, artifact, name_messages, name_labels, name_text)
	if name_error != .None {return {}, name_error}
	if count != 0 {
		held_error := retained_program_release_held(&sink, name_messages[:count])
		if held_error != .None && held_error != .Diagnostic_Limit {return {}, held_error}
		return retained_program_recorded(.Names, .Name, &sink, contexts)
	}
	builtins: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = builtins[:]}
	package_order := make([]int, input.package_count, input.scratch)
	if len(package_order) != input.package_count {return {}, .Allocation_Failed}
	defer delete(package_order, input.scratch)
	package_order[0] = input.runtime_package
	package_count := 1
	for file in input.files {
		found := false
		for earlier in package_order[:package_count] {
			if earlier == file.package_index {found = true; break}
		}
		if !found {
			package_order[package_count] = file.package_index
			package_count += 1
		}
	}
	whens, whens_error := make([dynamic]Retained_Program_When, 0, 0, input.scratch)
	if whens_error != nil {return {}, .Allocation_Failed}
	defer delete(whens)
	for pkg in package_order[:package_count] {
		for file, index in input.files {
			if file.package_index != pkg {continue}
			item, item_error := syntax.first_child(file.tree, 1)
			if item_error != .None {return {}, .Invalid_Value}
			for item != 0 {
				node, node_error := syntax.node(file.tree, item)
				if node_error != .None {return {}, .Invalid_Value}
				if node.kind == .When_Statement {
					if append(&whens, Retained_Program_When{file_index = index, node = item}) != 1 {
						return {}, .Allocation_Failed
					}
				}
				item, item_error = syntax.next_sibling(file.tree, item)
				if item_error != .None {return {}, .Invalid_Value}
			}
		}
	}
	group_start := 0
	for group_start < len(whens) {
		pkg := input.files[whens[group_start].file_index].package_index
		group_end := group_start + 1
		for group_end < len(whens) && input.files[whens[group_end].file_index].package_index == pkg {
			group_end += 1
		}
		remaining := group_end - group_start
		for remaining > 0 {
			progress := false
			deferred: Retained_Program_Result
			have_deferred := false
			for &entry in whens[group_start:group_end] {
				if entry.complete {continue}
				index := entry.file_index
				file := input.files[index]
				check := retained_program_context(input, checker, files[index].scope, packages[input.runtime_package], index, contexts, &sink)
				check.node = entry.node
				trial_builtins: [1]Builtin_Uncovered
				trial := Uncovered_Report{builtins = trial_builtins[:]}
				saved_sink := sink
				selected, trial_error := retained_when_branch(check, &trial)
				if trial_error == .Uncovered_Construct {
					if sink.message_count != saved_sink.message_count || sink.error_count != saved_sink.error_count ||
					   sink.budget_stopped != saved_sink.budget_stopped {
						return retained_program_uncovered(.When, &trial)
					}
					sink = saved_sink
					if !have_deferred {
						result, error := retained_program_uncovered(.When, &trial)
						if error != .Uncovered_Construct {return {}, error}
						deferred, have_deferred = result, true
					}
					continue
				}
				if trial_error == .Diagnostic_Limit {
					return retained_program_recorded(.When, .When_Statement, &sink, contexts)
				}
				if trial_error != .None {return {}, trial_error}
				owner := &files[index]
				start := owner.count
				added, pending, when_error := retained_collect_when_pending_foreign_selected(
					check, owner.declarations[owner.count:], owner.statements[owner.statement_count:], &foreign_pending, &report, selected, true,
				)
				owner.count += added
				owner.statement_count += pending
				if when_error == .Uncovered_Construct {return retained_program_uncovered(.When, &report)}
				if when_error == .Diagnostic_Limit {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
				if when_error != .None {return {}, when_error}
				site, registration_error := retained_program_register_declarations(checker, file, owner.scope, owner.declarations[start:owner.count], pkg == input.runtime_package, true)
				if registration_error == .Uncovered_Construct {
					return {stage = .Collection, first = site.span, first_kind = .Attributed_Declaration}, registration_error
				}
				if registration_error != .None {return {}, registration_error}
				if sink.message_count != 0 {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
				count, name_error = retained_name_index_validate(&name_index, artifact, name_messages, name_labels, name_text)
				if name_error != .None {return {}, name_error}
				if count != 0 {
					held_error := retained_program_release_held(&sink, name_messages[:count])
					if held_error != .None && held_error != .Diagnostic_Limit {return {}, held_error}
					return retained_program_recorded(.Names, .Name, &sink, contexts)
				}
				entry.complete = true
				remaining -= 1
				progress = true
			}
			if !progress {
				if !have_deferred {return {}, .Invalid_Value}
				return deferred, .Uncovered_Construct
			}
		}
		group_start = group_end
	}
	foreign_when_index := 0
	for foreign_when_index < foreign_pending.when_count {
		entry := foreign_pending.whens[foreign_when_index]
		foreign_when_index += 1
		if entry.complete {continue}
		index := -1
		for file, file_index in input.files {
			if files[file_index].scope == entry.scope {
				if index != -1 {return {}, .Invalid_Scope}
				view, view_error := source.view(file.snapshot)
				if view_error != .None || view.file != entry.conditional.span.file {return {}, .Invalid_Value}
				index = file_index
			}
		}
		if index < 0 {return {}, .Invalid_Scope}
		owner := &files[index]
		check := retained_program_context(input, checker, owner.scope, packages[input.runtime_package], index, contexts, &sink)
		check.node = entry.conditional.id
		start := owner.count
		added, statements, when_error := retained_collect_when_pending_foreign(
			check, owner.declarations[owner.count:], owner.statements[owner.statement_count:], &foreign_pending, &report,
		)
		owner.count += added
		owner.statement_count += statements
		if when_error == .Uncovered_Construct {return retained_program_uncovered(.When, &report)}
		if when_error == .Diagnostic_Limit {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
		if when_error != .None {return {}, when_error}
		file := input.files[index]
		site, registration_error := retained_program_register_declarations(checker, file, owner.scope, owner.declarations[start:owner.count], file.package_index == input.runtime_package, true)
		if registration_error == .Uncovered_Construct {
			return {stage = .Collection, first = site.span, first_kind = .Attributed_Declaration}, registration_error
		}
		if registration_error != .None {return {}, registration_error}
		if sink.message_count != 0 {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
		count, name_error = retained_name_index_validate(&name_index, artifact, name_messages, name_labels, name_text)
		if name_error != .None {return {}, name_error}
		if count != 0 {
			held_error := retained_program_release_held(&sink, name_messages[:count])
			if held_error != .None && held_error != .Diagnostic_Limit {return {}, held_error}
			return retained_program_recorded(.Names, .Name, &sink, contexts)
		}
	}
	for block in foreign_pending.blocks[:foreign_pending.block_count] {
		index := -1
		for _, file_index in input.files {
			if files[file_index].scope == block.scope {
				if index != -1 {return {}, .Invalid_Scope}
				index = file_index
			}
		}
		if index < 0 {return {}, .Invalid_Scope}
		check := retained_program_context(input, checker, block.scope, packages[input.runtime_package], index, contexts, &sink)
		check.node = block.block.id
		valid, block_error := retained_check_foreign_block(check, &foreign_pending, &report)
		if block_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
		if block_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, .Foreign_Block_Declaration, &sink, contexts)}
		if block_error != .None {return {}, block_error}
		if !valid || sink.message_count != 0 {
			if sink.message_count == 0 {return {}, .Invalid_Value}
			return retained_program_recorded(.Resolution, .Foreign_Block_Declaration, &sink, contexts)
		}
	}
	body_count := 0
	for file, index in input.files {
		owner := &files[index]
		for i in 1..<owner.count {
			current := owner.declarations[i]
			node, node_error := syntax.node(file.tree, current.declaration)
			if node_error != .None {return {}, .Invalid_Value}
			at := i
			for at > 0 {
				previous, previous_error := syntax.node(file.tree, owner.declarations[at - 1].declaration)
				if previous_error != .None {return {}, .Invalid_Value}
				if previous.span.start <= node.span.start {break}
				owner.declarations[at] = owner.declarations[at - 1]
				at -= 1
			}
			owner.declarations[at] = current
		}
		for declaration in owner.declarations[:owner.count] {
			node, node_error := syntax.node(file.tree, declaration.declaration)
			if node_error != .None {return {}, .Invalid_Value}
			reserved, reserved_error := retained_check_reserved_entry(checker, packages[input.initial_package], declaration.symbol, &sink)
			if reserved_error == .Uncovered_Construct {
				return {stage = .Resolution, first = node.span, first_kind = node.kind}, reserved_error
			}
			if reserved_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
			if reserved_error != .None {return {}, reserved_error}
			if reserved || sink.message_count != 0 {
				if sink.message_count == 0 {return {}, .Invalid_Value}
				return retained_program_recorded(.Resolution, node.kind, &sink, contexts)
			}
			if node.kind == .Foreign_Value_Declaration || node.kind == .Foreign_Import_Declaration {continue}
			kind, kind_error := symbol_kind(artifact, declaration.symbol)
			if kind_error != .None {return {}, kind_error}
			check := retained_program_context(input, checker, owner.scope, packages[input.runtime_package], index, contexts, &sink)
			check.node, check.retention_owner = declaration.declaration, declaration.symbol
			if kind == .Procedure {
				header_reported, header_error := retained_check_generic_header(check, declaration.symbol, &report)
				if header_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if header_error != .None {return {}, header_error}
				if header_reported {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				operand, signature_error := retained_resolve_declaration(check, declaration.symbol, &report)
				if signature_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
				if signature_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if signature_error != .None {return {}, signature_error}
				if sink.message_count != 0 {
					return retained_program_recorded(.Resolution, node.kind, &sink, contexts)
				}
				if operand.mode != .Value || operand.type == 0 || operand.symbol != declaration.symbol ||
				   operand.provenance.id == 0 || operand.provenance.span.file != node.span.file ||
				   body_count >= len(bodies) {
					return {}, .Invalid_Value
				}
				bodies[body_count] = {index, declaration.symbol, operand.provenance.id}
				body_count += 1
			} else if kind == .Constant || kind == .Variable {
				operand, resolve_error := retained_resolve_entity(check, declaration.symbol, &report)
				if resolve_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
				if resolve_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if resolve_error == .Unresolved {
					return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
				}
				if resolve_error != .None {return {}, resolve_error}
				valid_mode := operand.mode == .Constant || operand.mode == .Type if kind == .Constant else operand.mode == .Variable
				if sink.message_count != 0 || !valid_mode {
					if sink.message_count != 0 {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
					return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
				}
			} else {
				return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
			}
		}
	}
	for file, index in input.files {
		check := retained_program_context(input, checker, files[index].scope, packages[input.runtime_package], index, contexts, &sink)
		owner := &files[index]
		item, item_error := syntax.first_child(file.tree, 1)
		if item_error != .None {return {}, .Invalid_Value}
		for item != 0 {
			node, node_error := syntax.node(file.tree, item)
			if node_error != .None {return {}, .Invalid_Value}
			if node.kind == .Expression_Statement {
				if owner.statement_count == len(owner.statements) {return {}, .Exhausted}
				owner.statements[owner.statement_count] = item
				owner.statement_count += 1
			}
			item, item_error = syntax.next_sibling(file.tree, item)
			if item_error != .None {return {}, .Invalid_Value}
		}
		for i in 1..<owner.statement_count {
			current := owner.statements[i]
			at := i
			for at > 0 && owner.statements[at - 1] > current {
				owner.statements[at] = owner.statements[at - 1]
				at -= 1
			}
			owner.statements[at] = current
		}
		for statement in owner.statements[:owner.statement_count] {
			check.node = statement
			directive_error := check_retained_statement(check, &report)
			if directive_error == .Uncovered_Construct {return retained_program_uncovered(.Directives, &report)}
			if directive_error == .Diagnostic_Limit {return retained_program_recorded(.Directives, .Expression_Statement, &sink, contexts)}
			if directive_error != .None {return {}, directive_error}
			if sink.message_count != 0 {
				return retained_program_recorded(.Directives, .Expression_Statement, &sink, contexts)
			}
		}
	}
	for body in bodies[:body_count] {
		check := retained_program_context(input, checker, files[body.file_index].scope, packages[input.runtime_package], body.file_index, contexts, &sink)
		check.node, check.retention_owner = body.expression, body.symbol
		body_error := retained_check_procedure_body(check, &report)
		if body_error == .Uncovered_Construct {return retained_program_uncovered(.Bodies, &report)}
		if body_error == .Diagnostic_Limit {return retained_program_recorded(.Bodies, .Procedure_Expression, &sink, contexts)}
		if body_error != .None {return {}, body_error}
		if sink.message_count != 0 {
			return retained_program_recorded(.Bodies, .Procedure_Expression, &sink, contexts)
		}
		if foreign_pending.import_count != 0 {
			first := foreign_pending.imports[0]
			return {stage = .Completeness, first = first.item.span, first_kind = .Foreign_Import_Declaration}, .Uncovered_Construct
		}
	}
	for file in input.files {
		if file.package_index != input.initial_package {continue}
		first, token_error := syntax.token(file.tree, 0)
		if token_error != .None {return {}, .Invalid_Value}
		entry_error := retained_check_missing_entry(checker, packages[input.initial_package], first.span, input.options, &sink)
		if entry_error == .Diagnostic_Limit {return retained_program_recorded(.Entry, .File, &sink, contexts)}
		if entry_error != .None {return {}, entry_error}
		if sink.message_count != 0 {
			return retained_program_recorded(.Entry, .File, &sink, contexts)
		}
		break
	}
	root, root_error := syntax.node(input.files[0].tree, 1)
	if root_error != .None {return {}, .Invalid_Value}
	return {stage = .Completeness, first = root.span, first_kind = root.kind}, .Uncovered_Construct
}
