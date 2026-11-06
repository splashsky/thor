package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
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
	target_feature_mode: Retained_Target_Feature_Mode,
	dynamic_map_calls: bool,
	body_census: ^Retained_Body_Census,
	published_findings: ^Retained_Diagnostic_Sink,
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
	completed, has_errors: bool,
	stage: Retained_Program_Stage,
	first: source.Span,
	first_kind: syntax.Kind,
	first_builtin: Builtin_ID,
	first_is_builtin: bool,
	obligation_kind: string,
	origin: Retained_Uncovered_Origin,
}

Retained_Body_Census_Record :: struct {
	result: Retained_Program_Result,
	procedure: source.Span,
	diagnostic: bool,
	diagnostic_count: int,
	origin: Retained_Uncovered_Origin,
}

Retained_Body_Census :: struct {
	records: []Retained_Body_Census_Record,
	count: int,
}

@(private="package")
Retained_Program_Obligation :: struct {
	kind: string,
	span: source.Span,
	node_kind: syntax.Kind,
	origin: Retained_Uncovered_Origin,
}

@(private="package", require_results)
retained_program_record_obligation :: proc(checker: Retained_Checker, kind: string, span: source.Span, node_kind: syntax.Kind, origin := #caller_location) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	if !data.program_obligations_enabled {return .None}
	if kind == "" || span.file == 0 || span.end < span.start || node_kind == .Invalid {return .Invalid_Value}
	for obligation in data.program_obligations {
		if obligation.kind == kind && obligation.span == span {return .None}
	}
	if len(data.program_obligations) == max(int) ||
	   reserve(&data.program_obligations, len(data.program_obligations) + 1) != nil {return .Allocation_Failed}
	append(&data.program_obligations, Retained_Program_Obligation{
		kind, span, node_kind, {origin.file_path, origin.procedure, origin.line},
	})
	return .None
}

@(private="package", require_results)
retained_program_stack_obligation :: proc(input: Retained_Check_Input, symbol: Symbol_ID, origin := #caller_location) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	if !data.program_obligations_enabled {return .None}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	entry := artifact.symbols[int(symbol) - 1]
	size, _, extent_error := retained_type_extent(data.artifact, entry.type, input.description)
	if extent_error == .Invalid_Kind || extent_error == .Unresolved || extent_error == .Uncovered_Construct ||
	   extent_error == .None && size > 1 << 18 {
		return retained_program_record_obligation(input.checker, "Stack_Size", entry.span, .Name, origin)
	}
	return extent_error
}

@(private="package", require_results)
retained_program_unsigned_loop :: proc(input: Retained_Check_Input, node: syntax.Node, comparison: Exact_Comparison, left, right: Retained_Operand) -> Error {
	if comparison != .Greater_Equal && comparison != .Less_Equal {return .None}
	unsigned := left if comparison == .Greater_Equal else right
	zero := right if comparison == .Greater_Equal else left
	if zero.mode != .Constant || zero.exact == 0 {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	if u64(zero.exact) > u64(len(data.values)) {return .Invalid_Value}
	value := data.values[int(zero.exact) - 1].value
	if value.kind != .Integer {return .None}
	expected := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
	is_zero, zero_error := exact_compare(.Equal, value, expected, input.scratch)
	if zero_error != .None {return zero_error}
	if !is_zero {return .None}
	base, base_error := retained_underlying_type(data.artifact, unsigned.type)
	if base_error == .Uncovered_Construct || base_error == .Unresolved || base_error == .Invalid_Kind {
		return retained_program_record_obligation(input.checker, "Unsigned_Loop", node.span, .Binary_Expression)
	}
	if base_error != .None {return base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return info_error}
	if info.kind == .Enum {
		base, base_error = retained_underlying_type(data.artifact, info.elem_a)
		if base_error != .None {return base_error}
		info, info_error = type_info(data.artifact, base)
		if info_error != .None {return info_error}
	}
	is_unsigned := info.kind == .Integer && !info.signed
	if info.kind == .Basic {
		#partial switch info.basic.typed {
		case .U8, .Byte, .U16, .U32, .U64, .U128, .Uint, .Uintptr,
		     .U16le, .U32le, .U64le, .U128le, .U16be, .U32be, .U64be, .U128be:
			is_unsigned = true
		}
	}
	if is_unsigned {return retained_program_record_obligation(input.checker, "Unsigned_Loop", node.span, .Binary_Expression)}
	return .None
}

@(private="package", require_results)
retained_program_typeid_default :: proc(input: Retained_Check_Input, type: Type_ID, type_node: syntax.Node_ID) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	if !data.program_obligations_enabled || type_node == 0 {return .None}
	basic, basic_error := retained_underlying_basic(data.artifact, type)
	if basic_error == .Invalid_Kind {return .None}
	if basic_error != .None {return basic_error}
	if basic.typed != .Typeid {return .None}
	_, node, node_error := retained_builtin_unparen(input.tree, type_node)
	if node_error != .None {return node_error}
	return retained_program_record_obligation(input.checker, "Typeid_Default", node.span, node.kind)
}

@(private="package", require_results)
retained_program_import_cycle :: proc(input: Retained_Program_Input, checker: Retained_Checker) -> Error {
	remaining := make([]bool, input.package_count, input.scratch)
	positions := make([]int, input.package_count, input.scratch)
	edges := make([]int, input.package_count, input.scratch)
	defer {
		if remaining != nil {delete(remaining, input.scratch)}
		if positions != nil {delete(positions, input.scratch)}
		if edges != nil {delete(edges, input.scratch)}
	}
	if len(remaining) != input.package_count || len(positions) != input.package_count ||
	   len(edges) != input.package_count {return .Allocation_Failed}
	for &value in remaining {value = true}
	for &position in positions {position = -1}
	for {
		changed := false
		for package_index in 0..<input.package_count {
			if !remaining[package_index] {continue}
			dependency := false
			for imp in input.imports {
				if imp.intrinsics || imp.builtin || input.files[imp.file_index].package_index != package_index {continue}
				if remaining[imp.target_package] {dependency = true; break}
			}
			if !dependency {remaining[package_index] = false; changed = true}
		}
		if !changed {break}
	}
	current := -1
	for active, index in remaining {
		if active {current = index; break}
	}
	if current < 0 {return .None}
	count := 0
	for positions[current] < 0 {
		if count >= len(edges) {return .Invalid_Value}
		positions[current] = count
		edge := -1
		for imp, index in input.imports {
			if imp.intrinsics || imp.builtin || input.files[imp.file_index].package_index != current {continue}
			if remaining[imp.target_package] {edge = index; break}
		}
		if edge < 0 {return .Invalid_Value}
		edges[count] = edge
		count += 1
		current = input.imports[edge].target_package
	}
	imp := input.imports[edges[positions[current]]]
	node, node_error := syntax.node(input.files[imp.file_index].tree, imp.declaration)
	if node_error != .None {return .Invalid_Value}
	return retained_program_record_obligation(checker, "Import_Cycle", node.span, node.kind)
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
	signature: Type_ID,
	body: syntax.Node_ID,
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
		target_feature_mode = input.target_feature_mode,
		dynamic_map_calls = input.dynamic_map_calls,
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
		if kind != .Constant && kind != .Type_Name && kind != .Procedure && kind != .Variable {continue}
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
	if input.body_census != nil && input.body_census.count != 0 {return {}, .Invalid_Value}
	if input.published_findings != nil {
		published := input.published_findings
		if published.message_count != 0 || published.label_count != 0 || published.note_count != 0 ||
		   published.text_count != 0 || published.error_count != 0 || published.error_limit != 0 ||
		   published.budget_stopped || published.warnings_as_errors {return {}, .Invalid_Value}
	}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	artifact, artifact_error := create_artifact(input.scratch)
	if artifact_error != .None {return {}, artifact_error}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, input.scratch)
	if checker_error != .None {return {}, checker_error}
	defer destroy_retained_checker(&checker)
	checker_data := (^Retained_Checker_Data)(checker)
	checker_data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, input.scratch)
	checker_data.program_obligations_enabled = true
	checker_data.global_procedures_enabled = true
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
	if cycle_error := retained_program_import_cycle(input, checker); cycle_error != .None {return {}, cycle_error}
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
	contexts := make([]Retained_Declaration_File, len(input.files), input.scratch)
	bodies, bodies_error := make([dynamic]Retained_Program_Body, 0, capacity, input.scratch)
	defer {
		if contexts != nil {delete(contexts, input.scratch)}
		if bodies != nil {delete(bodies)}
	}
	if len(contexts) != len(input.files) || bodies_error != nil {return {}, .Allocation_Failed}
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
	storage := Retained_Diagnostic_Storage{
		backing = input.scratch,
		blocks = make([dynamic][]u8, 0, 0, input.scratch),
	}
	defer retained_diagnostic_storage_destroy(&storage)
	sink := Retained_Diagnostic_Sink{
		error_limit = limit,
		warnings_as_errors = input.options.warnings_as_errors,
		growth_allocator = {retained_diagnostic_storage_allocator, &storage},
	}
	name_index: Retained_Name_Index
	defer retained_name_index_destroy(&name_index)
	if index_error := retained_name_index_init(&name_index, artifact, input.scratch); index_error != .None {
		return {}, index_error
	}
	count, name_error := retained_name_index_initial_validate(&name_index, artifact, nil, nil, nil)
	if name_error == .Exhausted {
		return retained_program_name_findings(artifact, &sink, contexts, capacity, text_capacity, input.scratch)
	}
	if name_error != .None {return {}, name_error}
	if count != 0 {return {}, .Invalid_Value}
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
	when_graph := Retained_Program_When_Graph{
		input = input, checker = checker, files = files, packages = packages, contexts = contexts,
		sink = &sink, foreign_pending = &foreign_pending, name_index = &name_index,
		capacity = capacity, text_capacity = text_capacity,
	}
	defer {
		delete(when_graph.sources)
		delete(when_graph.names)
	}
	if scan_error := retained_program_when_scan(&when_graph, package_order[:package_count]); scan_error != .None {
		return {}, scan_error
	}
	for entry, index in when_graph.sources {
		check := retained_program_context(input, checker, files[entry.file_index].scope, packages[input.runtime_package], entry.file_index, contexts, &sink)
		check.node = entry.node
		check.conditional_sources = rawptr(&when_graph)
		when_error := retained_program_when_resolve(&when_graph, index, check, &report)
		if when_graph.stopped {return when_graph.result, when_error}
		if when_error == .Uncovered_Construct {return retained_program_uncovered(.When, &report)}
		if when_error == .Diagnostic_Limit {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
		if when_error != .None {return {}, when_error}
		if sink.error_count != 0 {return retained_program_recorded(.When, .When_Statement, &sink, contexts)}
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
		if !valid || sink.error_count != 0 {
			if sink.message_count == 0 {return {}, .Invalid_Value}
			return retained_program_recorded(.Resolution, .Foreign_Block_Declaration, &sink, contexts)
		}
	}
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
			if reserved || sink.error_count != 0 {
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
				deferred, generic_error := retained_prove_generic_procedure(check, declaration.symbol)
				if generic_error != .None {return {}, generic_error}
				if deferred {
					name, generic_name_error := symbol_name(artifact, declaration.symbol)
					if generic_name_error != .None {return {}, generic_name_error}
					if name != "main" || input.options.no_entry_point || file.package_index == input.runtime_package {
						continue
					}
				}
				operand, signature_error := retained_resolve_declaration(check, declaration.symbol, &report)
				if signature_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
				if signature_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if signature_error != .None {return {}, signature_error}
				if sink.error_count != 0 {
					return retained_program_recorded(.Resolution, node.kind, &sink, contexts)
				}
				if operand.mode != .Value || operand.type == 0 || operand.symbol != declaration.symbol ||
				   operand.provenance.id == 0 || operand.provenance.span.file != node.span.file {
					return {}, .Invalid_Value
				}
				entry_valid, entry_error := retained_check_entry_signature(
					check, declaration.symbol, operand.type, file.package_index == input.runtime_package,
					input.options.bedrock, &report,
				)
				if entry_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
				if entry_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if entry_error != .None {return {}, entry_error}
				if !entry_valid || sink.error_count != 0 {
					if sink.message_count == 0 {return {}, .Invalid_Value}
					return retained_program_recorded(.Resolution, node.kind, &sink, contexts)
				}
				if append(&bodies, Retained_Program_Body{
					file_index = index, symbol = declaration.symbol, expression = operand.provenance.id,
				}) != 1 {return {}, .Allocation_Failed}
			} else if kind == .Constant || kind == .Type_Name || kind == .Procedure_Group || kind == .Variable {
				operand, resolve_error := retained_resolve_entity(check, declaration.symbol, &report)
				if resolve_error == .Uncovered_Construct {return retained_program_uncovered(.Resolution, &report)}
				if resolve_error == .Diagnostic_Limit {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
				if resolve_error == .Unresolved {
					return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
				}
				if resolve_error != .None {return {}, resolve_error}
				valid_mode := operand.mode == .Variable if kind == .Variable else
				              operand.mode == .Procedure_Group && operand.symbol == declaration.symbol if kind == .Procedure_Group else
				              operand.mode == .Type || kind == .Constant && (operand.mode == .Constant || operand.mode == .Generic_Record ||
				              operand.mode == .Generic_Procedure && operand.symbol != 0 ||
				              operand.mode == .Procedure_Group && operand.symbol != 0 ||
				              operand.mode == .Value && operand.symbol != 0 || operand.mode == .Builtin && operand.builtin != 0 ||
				              operand.mode == .Import_Name && operand.symbol != 0)
				if sink.error_count != 0 || !valid_mode {
					if sink.error_count != 0 {return retained_program_recorded(.Resolution, node.kind, &sink, contexts)}
					return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
				}
				if kind == .Variable {
					for procedure in (^Retained_Checker_Data)(checker).global_procedures {
						if procedure.owner != declaration.symbol {continue}
						if procedure.file != node.span.file {return {}, .Invalid_Value}
						if append(&bodies, Retained_Program_Body{
							file_index = index, symbol = declaration.symbol, expression = procedure.expression,
							signature = procedure.signature, body = procedure.body,
						}) != 1 {return {}, .Allocation_Failed}
					}
				}
			} else {
				return {stage = .Resolution, first = node.span, first_kind = node.kind}, .Uncovered_Construct
			}
		}
	}
	entry_point := Symbol_ID(0)
	if !input.options.no_entry_point && input.initial_package != input.runtime_package {
		artifact_state, state_error := artifact_data(artifact)
		if state_error != .None {return {}, state_error}
		entry_point = scope_member(artifact_state, packages[input.initial_package], "main", false)
		if entry_point != 0 {
			kind, kind_error := symbol_kind(artifact, entry_point)
			if kind_error != .None {return {}, kind_error}
			if kind != .Procedure {return {}, .Invalid_Kind}
			span, span_error := symbol_span(artifact, entry_point)
			if span_error != .None {return {}, span_error}
			if root_error := artifact_record_retention_root(artifact, {symbol = entry_point, reason = .Entry, span = span}); root_error != .None {
				return {}, root_error
			}
		}
	}
	for file, index in input.files {
		check := retained_program_context(input, checker, files[index].scope, packages[input.runtime_package], index, contexts, &sink)
		check.entry_point_known, check.entry_point = true, entry_point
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
			if sink.error_count != 0 {
				return retained_program_recorded(.Directives, .Expression_Statement, &sink, contexts)
			}
		}
	}
	census_first: Retained_Program_Result
	for body in bodies {
		check := retained_program_context(input, checker, files[body.file_index].scope, packages[input.runtime_package], body.file_index, contexts, &sink)
		check.node, check.retention_owner = body.expression, body.symbol
		check.entry_point_known, check.entry_point = true, entry_point
		saved_sink := sink
		saved_obligations := len(checker_data.program_obligations)
		if input.body_census != nil {report = Uncovered_Report{builtins = builtins[:], capture_origin = true}}
		body_error: Error
		if body.signature == 0 {
			body_error = retained_check_procedure_body(check, &report)
		} else {
			known, known_error := retained_block_local_options_known(check)
			if known_error != .None {return {}, known_error}
			if !known {
				body_error = retained_uncovered_node(check, &report)
			} else {
				scope, scope_error := artifact_scope(artifact, check.scope, .Procedure)
				if scope_error != .None {return {}, scope_error}
				if binding_error := retained_body_bind_signature(check, body.signature, scope); binding_error != .None {
					return {}, binding_error
				}
				body_error = retained_check_prepared_body(check, body.signature, body.body, scope, &report, anonymous = true)
			}
		}
		if input.body_census != nil {
			diagnostic_count := sink.message_count - saved_sink.message_count
			is_diagnostic := body_error == .Diagnostic_Limit || body_error == .None && diagnostic_count > 0
			if body_error != .None && body_error != .Uncovered_Construct && body_error != .Diagnostic_Limit {
				return {}, body_error
			}
			if body_error == .Uncovered_Construct || is_diagnostic {
				if input.body_census.count >= len(input.body_census.records) {return {}, .Exhausted}
				result: Retained_Program_Result
				result_error: Error
				if is_diagnostic {
					result, result_error = retained_program_recorded(.Bodies, .Procedure_Expression, &sink, contexts)
				} else {
					result, result_error = retained_program_uncovered(.Bodies, &report)
				}
				if result_error != .Uncovered_Construct {return {}, result_error}
				procedure, span_error := symbol_span(artifact, body.symbol)
				if span_error != .None {return {}, span_error}
				if body.signature != 0 {
					expression, expression_error := syntax.node(check.tree, body.expression)
					if expression_error != .None {return {}, .Invalid_Value}
					procedure = expression.span
				}
				origin := report.first_origin if !is_diagnostic else Retained_Uncovered_Origin{}
				input.body_census.records[input.body_census.count] = {result, procedure, is_diagnostic, diagnostic_count, origin}
				input.body_census.count += 1
				if input.body_census.count == 1 {census_first = result}
			}
			sink = saved_sink
			resize(&checker_data.program_obligations, saved_obligations)
			continue
		}
		if body_error == .Uncovered_Construct {return retained_program_uncovered(.Bodies, &report)}
		if body_error == .Diagnostic_Limit {return retained_program_recorded(.Bodies, .Procedure_Expression, &sink, contexts)}
		if body_error != .None {return {}, body_error}
		if input.published_findings == nil && sink.message_count != saved_sink.message_count {
			return retained_program_recorded(.Bodies, .Procedure_Expression, &sink, contexts)
		}
	}
	if input.body_census != nil && input.body_census.count != 0 {return census_first, .Uncovered_Construct}
	for imp in foreign_pending.imports[:foreign_pending.import_count] {
		index := -1
		for _, file_index in input.files {
			if files[file_index].scope == imp.scope {
				if index != -1 {return {}, .Invalid_Scope}
				index = file_index
			}
		}
		if index < 0 {return {}, .Invalid_Scope}
		check := retained_program_context(input, checker, imp.scope, packages[input.runtime_package], index, contexts, &sink)
		check.node = imp.declaration.declaration
		attributes, valid, attribute_error := retained_check_foreign_import_attributes(check, &report)
		if attribute_error == .Uncovered_Construct {return retained_program_uncovered(.Completeness, &report)}
		if attribute_error == .Diagnostic_Limit {return retained_program_recorded(.Completeness, .Foreign_Import_Declaration, &sink, contexts)}
		if attribute_error != .None {return {}, attribute_error}
		if !valid {return retained_program_recorded(.Completeness, .Foreign_Import_Declaration, &sink, contexts)}
		values_valid, value_error := retained_check_foreign_import_values(check, &report)
		if value_error == .Uncovered_Construct {return retained_program_uncovered(.Completeness, &report)}
		if value_error == .Diagnostic_Limit {return retained_program_recorded(.Completeness, .Foreign_Import_Declaration, &sink, contexts)}
		if value_error != .None {return {}, value_error}
		if !values_valid {return retained_program_recorded(.Completeness, .Foreign_Import_Declaration, &sink, contexts)}
		path := ""
		for fact in input.foreign_import_paths {
			if fact.file == imp.declaration.file && fact.declaration == imp.declaration.declaration {
				if path != "" || fact.path == "" {return {}, .Invalid_Value}
				path = fact.path
			}
		}
		if path == "" || retained_foreign_import_source_extension(path) {
			return {stage = .Completeness, first = imp.item.span, first_kind = .Foreign_Import_Declaration}, .Uncovered_Construct
		}
		if attributes.required {
			if root_error := artifact_record_retention_root(artifact, {symbol = imp.declaration.symbol, reason = .Required, span = imp.item.span}); root_error != .None {
				return {}, root_error
			}
		}
	}
	unproven_link, link_error := retained_unproven_program_link(checker, packages[input.runtime_package], input.description)
	if link_error != .None {return {}, link_error}
	if unproven_link != 0 {
		for entry in (^Retained_Checker_Data)(checker).declarations {
			if entry.collected.symbol != unproven_link {continue}
			for file in input.files {
				view, view_error := source.view(file.snapshot)
				if view_error != .None {return {}, .Invalid_Value}
				if view.file != entry.collected.file {continue}
				node, node_error := syntax.node(file.tree, entry.collected.declaration)
				if node_error != .None {return {}, .Invalid_Value}
				return {stage = .Completeness, first = node.span, first_kind = node.kind}, .Uncovered_Construct
			}
			return {}, .Invalid_Value
		}
		return {}, .Invalid_Symbol
	}
	for file in input.files {
		if file.package_index != input.initial_package {continue}
		first, token_error := syntax.token(file.tree, 0)
		if token_error != .None {return {}, .Invalid_Value}
		before := sink.error_count
		entry_error := retained_check_missing_entry(checker, packages[input.initial_package], first.span, input.options, &sink)
		if entry_error == .Diagnostic_Limit {return retained_program_recorded(.Entry, .File, &sink, contexts)}
		if entry_error != .None {return {}, entry_error}
		if sink.error_count != before {
			return retained_program_recorded(.Entry, .File, &sink, contexts)
		}
		break
	}
	for span in (^Retained_Checker_Data)(checker).entry_point_uses {
		error := retained_record_diagnostic(&sink, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = span,
			message = "usage of intrinsics.__entry_point will be a no-op",
		})
		if error == .Diagnostic_Limit {return retained_program_recorded(.Completeness, .Call_Expression, &sink, contexts)}
		if error != .None {return {}, error}
	}
	if len(checker_data.program_obligations) != 0 {
		first := checker_data.program_obligations[0]
		return {
			stage = .Completeness, first = first.span, first_kind = first.node_kind,
			obligation_kind = first.kind, origin = first.origin,
		}, .Uncovered_Construct
	}
	if sink.message_count != 0 && input.published_findings == nil {
		return retained_program_recorded(.Completeness, .Call_Expression, &sink, contexts)
	}
	if input.published_findings == nil {
		root, root_error := syntax.node(input.files[0].tree, 1)
		if root_error != .None {return {}, .Invalid_Value}
		return {stage = .Completeness, first = root.span, first_kind = root.kind}, .Uncovered_Construct
	}
	if error := retained_program_sort_findings(&sink, contexts); error != .None {return {}, error}
	if input.published_findings != nil {
		published := input.published_findings^
		for message in sink.messages[:sink.message_count] {
			if error := retained_record_diagnostic(&published, message); error != .None {return {}, error}
		}
		input.published_findings^ = published
	}
	root, root_error := syntax.node(input.files[0].tree, 1)
	if root_error != .None {return {}, .Invalid_Value}
	return {completed = true, has_errors = sink.error_count != 0, stage = .Completeness, first = root.span, first_kind = root.kind}, .None
}
