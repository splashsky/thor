package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:os"
import "core:testing"

@(private="package")
Retained_Graph_Stage :: enum {
	Collection,
	Imports,
	Names,
	When,
	Resolution,
	Directives,
	Entry,
	Completeness,
}

@(private="package")
Retained_Graph_Probe :: struct {
	stage: Retained_Graph_Stage,
	files, declarations, imports, direct_imports, links, whens, resolved: int,
	directives_attempted, directives_checked: int,
	group_benchmark_total, group_benchmark_peak: i64,
	group_benchmark_error: semantic.Error,
	pending_collection_complete: bool,
	uncovered: u64,
	first: source.Span,
	first_kind: syntax.Kind,
}

@(private="package")
Retained_Graph_File :: struct {
	tree: syntax.Tree,
	declarations: []semantic.Collected_Declaration,
	count: int,
	pending_statements: []syntax.Node_ID,
	pending_count: int,
}

@(private="package")
Retained_Graph_Package_Coverage :: struct {
	walk_rank, files, declarations: int,
	syntax_kinds: [int(syntax.Kind.Invalid) + 1]u64,
	syntax_first: [int(syntax.Kind.Invalid) + 1]source.Span,
	collection_kinds: [int(syntax.Kind.Invalid) + 1]u64,
	collection_first: [int(syntax.Kind.Invalid) + 1]source.Span,
	signature_kinds: [int(syntax.Kind.Invalid) + 1]u64,
	signature_first: [int(syntax.Kind.Invalid) + 1]source.Span,
	body_kinds: [int(syntax.Kind.Invalid) + 1]u64,
	body_first: [int(syntax.Kind.Invalid) + 1]source.Span,
	attributed_imports, nested_imports, source_procedures, blocked_bodies: u64,
	signatures_attempted, signatures_prepared: u64,
	bodies_attempted, bodies_checked, bodies_deferred: u64,
	whens_attempted, whens_checked, resolution_attempted, resolution_checked: u64,
	resolution_attempted_kinds, resolution_checked_kinds: [int(semantic.Symbol_Kind.Label) + 1]u64,
	directives_attempted, directives_checked: u64,
	first_collection, first_attributed_import, first_nested_import, first_source_procedure, first_blocked_body: source.Span,
	first_collection_kind: syntax.Kind,
}

@(private="package", require_results)
graph_retained_syntax_owner :: proc(kind: syntax.Kind) -> string {
	#partial switch kind {
	case .Procedure_Expression: return "declaration_or_expression"
	case .Call_Expression: return "expression_or_builtin"
	case .When_Statement, .Expression_Statement: return "declaration_or_statement"
	case .Import_Declaration, .Value_Declaration, .Attributed_Declaration,
	     .Foreign_Import_Declaration, .Foreign_Block_Declaration, .Foreign_Value_Declaration:
		return "declaration"
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Array_Type, .Dynamic_Array_Type,
	     .Fixed_Dynamic_Array_Type, .Map_Type, .Distinct_Type, .Struct_Type, .Union_Type,
	     .Enum_Type, .Procedure_Type, .Variadic_Type, .Matrix_Type, .Bit_Set_Type,
	     .Bit_Field_Type, .Polymorphic_Type, .Typeid_Specialization, .Type_Directive,
	     .Helper_Type:
		return "type"
	}
	if semantic.retained_is_expression(kind) {return "expression"}
	if semantic.retained_is_statement(kind) {return "statement"}
	return "syntax_structure"
}

@(private="package", require_results)
graph_retained_names :: proc(artifact: semantic.Artifact, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (source.Span, bool, semantic.Error) {
	count, error := semantic.validate_names(artifact, messages, labels, text)
	if error != .None {return {}, false, error}
	if count != 0 {return messages[0].primary, true, .None}
	return {}, false, .None
}

@(private="package", require_results)
graph_retained_package_order :: proc(graph: ^Package_Graph, order: []int, allocator: mem.Allocator) -> semantic.Error {
	if graph == nil || len(order) != graph.package_count || graph.runtime_index < 0 ||
	   graph.runtime_index >= graph.package_count || graph.file_count < 0 || graph.file_count > len(graph.files) ||
	   graph.link_count < 0 || graph.link_count > len(graph.links) || graph.package_count > len(graph.packages) {
		return .Invalid_Value
	}
	if allocator.procedure == nil {return .Invalid_Allocator}
	dependencies := make([]int, graph.package_count, allocator)
	unique := make([]bool, graph.link_count, allocator)
	defer {
		if dependencies != nil {delete(dependencies, allocator)}
		if unique != nil {delete(unique, allocator)}
	}
	if len(dependencies) != graph.package_count || len(unique) != graph.link_count {return .Allocation_Failed}
	for link, i in graph.links[:graph.link_count] {
		if link.file_index < 0 || link.file_index >= graph.file_count ||
		   link.package_index < 0 || link.package_index >= graph.package_count {return .Invalid_Value}
		parent := graph.files[link.file_index].package_index
		if parent < 0 || parent >= graph.package_count {return .Invalid_Value}
		unique[i] = true
		for earlier, j in graph.links[:i] {
			if unique[j] && earlier.package_index == link.package_index &&
			   graph.files[earlier.file_index].package_index == parent {
				unique[i] = false
				break
			}
		}
		if unique[i] {dependencies[parent] += 1}
	}
	for i in 0..<graph.package_count {
		best := -1
		for count, candidate in dependencies {
			if count < 0 {continue}
			if best < 0 || candidate == graph.runtime_index ||
			   best != graph.runtime_index && (count < dependencies[best] ||
			   count == dependencies[best] && graph.packages[candidate].path < graph.packages[best].path) {
				best = candidate
			}
		}
		if best < 0 {return .Invalid_Value}
		order[i] = best
		dependencies[best] = -1
		for link, j in graph.links[:graph.link_count] {
			if !unique[j] || link.package_index != best {continue}
			parent := graph.files[link.file_index].package_index
			if dependencies[parent] > 0 {dependencies[parent] -= 1}
		}
	}
	return .None
}

@(private="package", require_results)
graph_retained_inventory :: proc(graph: ^Package_Graph, names: []string) -> semantic.Retained_Package_Inventory {
	if graph == nil || graph.tool_failure || graph_retained_has_error(graph) ||
	   graph.package_count <= 0 || graph.package_count > len(graph.packages) ||
	   len(names) < graph.package_count {return {}}
	for pkg, index in graph.packages[:graph.package_count] {
		if pkg.status != .Loaded || pkg.name == "" {return {}}
		names[index] = pkg.name
	}
	return {selected_graph_complete = true, names = names[:graph.package_count]}
}

@(test)
graph_retained_inventory_uses_selected_package_names :: proc(t: ^testing.T) {
	graph := graph_create(graph_test_fs(), context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/explicit", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	names := make([]string, graph.package_count, context.allocator)
	defer delete(names)
	inventory := graph_retained_inventory(&graph, names)
	if !testing.expect(t, inventory.selected_graph_complete) {return}
	testing.expect_value(t, len(inventory.names), 2)
	testing.expect_value(t, inventory.names[0], "main")
	testing.expect_value(t, inventory.names[1], "runtime")
	graph.packages[0].name = ""
	testing.expect(t, !graph_retained_inventory(&graph, names).selected_graph_complete)
}

@(private="package", require_results)
graph_retained_program :: proc(graph: ^Package_Graph, description: target.Description, allocator: mem.Allocator, location: semantic.Retained_Source_Location_Policy = .Unknown, metadata := semantic.Retained_Universe_Metadata{}, panic_policy := semantic.Retained_Panic_Policy.Unknown, intrinsics := semantic.Retained_Intrinsics_Metadata{}, target_features_proven := false, target_feature_mode := semantic.Retained_Target_Feature_Mode.Unknown, census: ^semantic.Retained_Body_Census = nil, published: ^semantic.Retained_Diagnostic_Sink = nil) -> (semantic.Retained_Program_Result, semantic.Error) {
	if graph == nil || graph.tool_failure || graph_retained_has_error(graph) || graph.root_files == 0 ||
	   graph.package_count <= 0 || graph.package_count > len(graph.packages) ||
	   graph.file_count <= 0 || graph.file_count > len(graph.files) ||
	   graph.link_count < 0 || graph.link_count > len(graph.links) ||
	   graph.budget != nil && graph.budget.stopped {
		return {}, .Invalid_Value
	}
	for pkg in graph.packages[:graph.package_count] {
		if pkg.status != .Loaded {return {}, .Invalid_Value}
	}
	import_capacity, foreign_capacity := 0, 0
	for file in graph.files[:graph.file_count] {
		if len(file.unit.imports) > max(int) - import_capacity {return {}, .Too_Large}
		import_capacity += len(file.unit.imports)
		if file.unit.excluded {continue}
		if !file.unit.complete && !file.unit.has_errors {
			for node in file.unit.outline_copy {
				if node.kind == .Asm_Group || node.kind == .Asm_Body_Region {
					return {stage = .Completeness, first = node.span, first_kind = node.kind}, .Uncovered_Construct
				}
			}
		}
		if file.unit.front_parsed == nil || !file.unit.complete || file.unit.has_errors {return {}, .Invalid_Value}
		for node in (^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes {
			if node.kind != .Foreign_Import_Declaration {continue}
			if foreign_capacity == max(int) {return {}, .Too_Large}
			foreign_capacity += 1
		}
	}
	order := make([]int, graph.package_count, allocator)
	names := make([]string, graph.package_count, allocator)
	files := make([]semantic.Retained_Program_File, graph.file_count, allocator)
	imports := make([]semantic.Retained_Program_Import, import_capacity, allocator)
	foreign_paths := make([]semantic.Retained_Foreign_Import_Path, foreign_capacity, allocator)
	defer {
		for file in files {
			if file.tree != nil {
				tree := file.tree
				syntax.destroy_tree(&tree)
			}
		}
		if order != nil {delete(order, allocator)}
		if names != nil {delete(names, allocator)}
		if files != nil {delete(files, allocator)}
		if imports != nil {delete(imports, allocator)}
		if foreign_paths != nil {delete(foreign_paths, allocator)}
	}
	if len(order) != graph.package_count || len(names) != graph.package_count || len(files) != graph.file_count ||
	   len(imports) != import_capacity || len(foreign_paths) != foreign_capacity {return {}, .Allocation_Failed}
	if error := graph_retained_package_order(graph, order, allocator); error != .None {return {}, error}
	count, import_count, foreign_count := 0, 0, 0
	for package_index in order {
		for file_index := graph.file_count - 1; file_index >= 0; file_index -= 1 {
			file := &graph.files[file_index]
			if file.package_index != package_index || file.unit.excluded {continue}
			unit := &file.unit
			if unit.front_parsed == nil || !unit.complete || unit.has_errors {return {}, .Invalid_Value}
			nodes := (^Parsed_Unit_Data)(unit.front_parsed).file_nodes
			tree, error := syntax.create_tree(unit.snapshot, unit.front_input[:unit.front_input_count], nodes, allocator)
			if error == .Allocation_Failed {return {}, .Allocation_Failed}
			if error == .Too_Large {return {}, .Too_Large}
			if error != .None {return {}, .Invalid_Value}
			files[count] = {
				package_index = package_index, snapshot = unit.snapshot, tree = tree,
				declaration_capacity = len(nodes), statement_capacity = len(nodes),
				number_reader = {user_data = unit, decode = graph_decode_number_literal},
				text_reader = {user_data = unit, decode = graph_decode_text_literal},
			}
			resolved, path_error := graph_resolve_foreign_paths(
				graph, file_index, tree, description, foreign_paths[foreign_count:],
			)
			if path_error != .None {return {}, path_error}
			foreign_count += resolved
			for node, node_index in nodes {
				if node.kind != .Import_Declaration {continue}
				if node.parent != 1 {
					parent, parent_error := syntax.node(tree, node.parent)
					if parent_error != .None {return {}, .Invalid_Value}
					if parent.kind != .Attributed_Declaration || parent.parent != 1 {continue}
				}
				import_index := -1
				for start, i in unit.import_starts {
					if start.file == node.span.file && start.start == node.span.start {import_index = i; break}
				}
				if import_index < 0 || import_index >= len(unit.imports) || import_count >= len(imports) {
					return {}, .Invalid_Value
				}
				imp := unit.imports[import_index]
				span, span_ok := graph_import_span(unit, import_index)
				if !span_ok {return {}, .Invalid_Value}
				target, intrinsic, builtin := -1, false, false
				name := imp.alias
				for link in graph.links[:graph.link_count] {
					if link.file_index != file_index || link.import_index != import_index {continue}
					if target != -1 || link.package_index < 0 || link.package_index >= graph.package_count {
						return {}, .Invalid_Value
					}
					target = link.package_index
					if !imp.has_alias {
						name = search_last_segment(graph.packages[target].path)
						if !graph_import_implicit_name_supported(name) {target = -1}
					}
				}
				if target == -1 && (imp.path == "base:intrinsics" || imp.path == "core:intrinsics") {
					intrinsic = true
					if !imp.has_alias {name = "intrinsics"}
				}
				if target == -1 && (imp.path == "base:builtin" || imp.path == "core:builtin") {
					builtin = true
					if !imp.has_alias {name = "builtin"}
				}
				imports[import_count] = {
					file_index = count, declaration = syntax.Node_ID(node_index + 1), target_package = target,
					name = name, name_span = span, intrinsics = intrinsic, builtin = builtin,
				}
				import_count += 1
			}
			count += 1
		}
	}
	limit := 0
	if graph.budget != nil {limit = graph.budget.limit}
	reader := Graph_File_Read_Context{graph = graph}
	defer graph_file_reader_destroy(&reader)
	intrinsic_metadata := intrinsics
	va_fields: [5]semantic.Retained_Intrinsics_Field
	if intrinsic_metadata.c_va_list_fields == nil && intrinsic_metadata.target_known && target_features_proven {
		va_count := graph_retained_va_list_profile(description, va_fields[:])
		if va_count != 0 {intrinsic_metadata.c_va_list_fields = va_fields[:va_count]}
	}
	return semantic.retained_check_program({
		package_count = graph.package_count, initial_package = 0, runtime_package = graph.runtime_index,
		files = files[:count], imports = imports[:import_count], description = description,
		foreign_import_paths = foreign_paths[:foreign_count],
		options = graph.options, universe_metadata = metadata, intrinsics_metadata = intrinsic_metadata, source_location_policy = location,
		package_inventory = graph_retained_inventory(graph, names),
		file_reader = {user_data = &reader, read = graph_file_read},
		error_limit = limit, scratch = allocator,
		panic_policy = panic_policy,
		target_features_proven = target_features_proven,
		target_feature_mode = target_feature_mode,
		body_census = census,
		published_findings = published,
	})
}

@(private="package", require_results)
graph_retained_va_list_profile :: proc(description: target.Description, fields: []semantic.Retained_Intrinsics_Field) -> int {
	if len(fields) < 5 || !target.valid_description(description) {return 0}
	if description.architecture == "amd64" && description.operating_system == "freestanding" {
		fields[0] = {"gp_offset", .U32}
		fields[1] = {"fp_offset", .U32}
		fields[2] = {"overflow_arg_area", .Rawptr}
		fields[3] = {"reg_save_area", .Rawptr}
		return 4
	}
	if description.architecture == "arm64" && description.operating_system == "linux" {
		fields[0] = {"__stack", .Rawptr}
		fields[1] = {"__gr_top", .Rawptr}
		fields[2] = {"__vr_top", .Rawptr}
		fields[3] = {"__gr_offs", .I32}
		fields[4] = {"__vr_offs", .I32}
		return 5
	}
	if description.architecture == "amd64" && description.operating_system == "windows" ||
	   description.architecture == "wasm32" && description.operating_system == "js" {
		fields[0] = {"_", .Rawptr}
		return 1
	}
	return 0
}

@(private="package", require_results)
graph_retained_intrinsics_profile :: proc(encoded: string, description: target.Description) -> (semantic.Retained_Intrinsics_Metadata, bool) {
	if len(encoded) != 2 || (encoded[0] != '0' && encoded[0] != '1') ||
	   (encoded[1] != '0' && encoded[1] != '1') {return {}, false}
	return {
		target_known = true, description = description,
		atomic_memory_order_known = encoded[0] == '1', fast_math_known = encoded[1] == '1',
	}, true
}

@(private="package", require_results)
graph_retained_feature_profile :: proc(description: target.Description, reference_sha256: string) -> bool {
	return target.valid_description(description) && reference_sha256 == target.TARGET_FEATURE_REFERENCE_SHA256
}

@(test)
graph_retained_feature_profile_requires_matching_reference :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	description.feature_overrides = "-sse2,+avx"
	testing.expect(t, graph_retained_feature_profile(description, target.TARGET_FEATURE_REFERENCE_SHA256))
	testing.expect(t, !graph_retained_feature_profile(description, ""))
	testing.expect(t, !graph_retained_feature_profile(description, "different"))
	fields: [5]semantic.Retained_Intrinsics_Field
	count := graph_retained_va_list_profile(description, fields[:])
	testing.expect_value(t, count, 1)
	testing.expect_value(t, fields[0].name, "_")
	testing.expect_value(t, fields[0].type, target.Basic_Kind.Rawptr)
	description.feature_overrides = "neon"
	testing.expect(t, !graph_retained_feature_profile(description, target.TARGET_FEATURE_REFERENCE_SHA256))
	testing.expect_value(t, graph_retained_va_list_profile(description, fields[:]), 0)
}

@(private="package", require_results)
graph_retained_has_error :: proc(graph: ^Package_Graph) -> bool {
	for finding in graph.findings[:graph.finding_count] {
		if finding.message.severity == .Error {return true}
	}
	return false
}

@(private="package", require_results)
graph_retained_write_errors :: proc(path: string, graph: ^Package_Graph, json, unix_positions: bool, semantic_errors := false) -> bool {
	if graph.tool_failure || !package_sort_findings(graph) {return false}
	records := make([]diagnostic.Reference_Record, graph.finding_count, context.allocator)
	if len(records) != graph.finding_count {return false}
	defer delete(records)
	for finding, index in graph.findings[:graph.finding_count] {
		records[index] = {finding.message, finding.snapshot, finding.eof_point}
	}
	size := 0
	if json && len(records) != 0 {
		error: diagnostic.Render_Error
		size, error = diagnostic.measure_reference_json(records)
		if error != .None {return false}
	} else {
		for record in records {
			length, error := diagnostic.measure_reference_text(record.message, record.snapshot, record.eof_point, false, unix_positions)
			if error != .None || length > max(int) - size {return false}
			size += length
		}
	}
	if size > max(int) - 37 {return false}
	bytes := make([]u8, 37 + size, context.allocator)
	if len(bytes) != 37 + size {return false}
	defer delete(bytes)
	bytes[0] = 3
	if semantic_errors || graph_retained_has_error(graph) {bytes[29] = 1}
	if json && len(records) != 0 {
		written, error := diagnostic.render_reference_json(records, bytes[37:])
		if error != .None || written != size {return false}
	} else {
		offset := 37
		for record in records {
			written, error := diagnostic.render_reference_text(record.message, record.snapshot, record.eof_point, false, bytes[offset:], unix_positions)
			if error != .None || written > len(bytes) - offset {return false}
			offset += written
		}
		if offset != len(bytes) {return false}
	}
	return os.write_entire_file(path, bytes) == nil
}

@(private="package", require_results)
graph_retained_write_result :: proc(path: string, graph: ^Package_Graph, status: u8, result: semantic.Retained_Program_Result) -> bool {
	name := ""
	if result.first.file != 0 {
		index := int(result.first.file) - 1
		if index < 0 || index >= graph.file_count {return false}
		view, error := source.view(graph.files[index].unit.snapshot)
		if error != .None {return false}
		name = view.name
	}
	obligation := result.obligation_kind != ""
	if obligation && (status != 0 || name == "" || result.origin.file == "" ||
	                  result.origin.procedure == "" || result.origin.line <= 0 ||
	                  result.first_builtin != 0 || result.first_is_builtin) {return false}
	if !obligation && result.origin != (semantic.Retained_Uncovered_Origin{}) {return false}
	size := 29
	wire_status := status
	if obligation {size += 20; wire_status = 5}
	for text in ([?]string{name, result.obligation_kind, result.origin.file, result.origin.procedure}) {
		if len(text) > max(int) - size || u64(len(text)) > u64(max(u32)) {return false}
		size += len(text)
	}
	bytes := make([]u8, size, context.allocator)
	if len(bytes) != size {return false}
	defer delete(bytes)
	bytes[0], bytes[1] = wire_status, u8(result.stage)
	kind := u16(result.first_kind)
	bytes[2], bytes[3] = u8(kind & 255), u8(kind >> 8)
	for i in 0..<8 {
		bytes[4 + i] = u8((result.first.start >> uint(i * 8)) & 255)
		bytes[12 + i] = u8((result.first.end >> uint(i * 8)) & 255)
	}
	file := u32(result.first.file)
	for i in 0..<4 {bytes[20 + i] = u8((file >> uint(i * 8)) & 255)}
	builtin := u32(result.first_builtin)
	for i in 0..<4 {bytes[24 + i] = u8((builtin >> uint(i * 8)) & 255)}
	if result.first_is_builtin {bytes[28] = 1}
	offset := 29
	if obligation {
		for length in ([?]int{len(name), len(result.obligation_kind), len(result.origin.file), len(result.origin.procedure)}) {
			graph_retained_census_uint(bytes, &offset, u64(length), 4)
		}
		graph_retained_census_uint(bytes, &offset, u64(result.origin.line), 4)
	}
	for text in ([?]string{name, result.obligation_kind, result.origin.file, result.origin.procedure}) {
		offset += copy(bytes[offset:], transmute([]u8)text)
	}
	if offset != len(bytes) {return false}
	return os.write_entire_file(path, bytes) == nil
}

@(private="package")
graph_retained_census_uint :: proc(bytes: []u8, offset: ^int, value: u64, size: int) {
	for i in 0..<size {bytes[offset^ + i] = u8((value >> uint(i * 8)) & 255)}
	offset^ += size
}

@(private="package", require_results)
graph_retained_write_body_census :: proc(path: string, graph: ^Package_Graph, census: semantic.Retained_Body_Census) -> bool {
	if census.count < 0 || census.count > len(census.records) || u64(census.count) > u64(max(u32)) {return false}
	size := 9
	for record in census.records[:census.count] {
		index, owner := int(record.result.first.file) - 1, int(record.procedure.file) - 1
		if index < 0 || index >= graph.file_count || owner < 0 || owner >= graph.file_count {return false}
		view, view_error := source.view(graph.files[index].unit.snapshot)
		_, owner_error := source.view(graph.files[owner].unit.snapshot)
		if view_error != .None || owner_error != .None ||
		   source.validate_span(graph.files[index].unit.snapshot, record.result.first) != .None ||
		   source.validate_span(graph.files[owner].unit.snapshot, record.procedure) != .None ||
		   record.diagnostic_count < 0 || u64(record.diagnostic_count) > u64(max(u32)) {return false}
		name_size := int(record.procedure.end - record.procedure.start)
		if u64(len(view.name)) > u64(max(u32)) || u64(name_size) > u64(max(u32)) ||
		   u64(len(record.origin.file)) > u64(max(u32)) || u64(len(record.origin.procedure)) > u64(max(u32)) ||
		   record.origin.line < 0 {return false}
		if record.diagnostic {
			if record.origin.file != "" || record.origin.procedure != "" || record.origin.line != 0 {return false}
		} else if record.origin.file == "" || record.origin.procedure == "" || record.origin.line == 0 {
			return false
		}
		extra := 70
		for length in ([?]int{len(view.name), name_size, len(record.origin.file), len(record.origin.procedure)}) {
			if length > max(int) - extra {return false}
			extra += length
		}
		if extra > max(int) - size {return false}
		size += extra
	}
	bytes := make([]u8, size, context.allocator)
	if len(bytes) != size {return false}
	defer delete(bytes)
	copy(bytes, "THBC2")
	offset := 5
	graph_retained_census_uint(bytes, &offset, u64(census.count), 4)
	for record in census.records[:census.count] {
		snapshot := graph.files[int(record.result.first.file) - 1].unit.snapshot
		view, _ := source.view(snapshot)
		position, error := source.locate(snapshot, record.result.first.start)
		owner_view, _ := source.view(graph.files[int(record.procedure.file) - 1].unit.snapshot)
		if error != .None {return false}
		name := owner_view.text[int(record.procedure.start):int(record.procedure.end)]
		status := u64(1) if record.diagnostic else 0
		builtin := u64(1) if record.result.first_is_builtin else 0
		graph_retained_census_uint(bytes, &offset, status, 1)
		graph_retained_census_uint(bytes, &offset, u64(record.result.stage), 1)
		graph_retained_census_uint(bytes, &offset, u64(record.result.first_kind), 2)
		graph_retained_census_uint(bytes, &offset, record.result.first.start, 8)
		graph_retained_census_uint(bytes, &offset, record.result.first.end, 8)
		graph_retained_census_uint(bytes, &offset, u64(record.result.first.file), 4)
		graph_retained_census_uint(bytes, &offset, u64(record.result.first_builtin), 4)
		graph_retained_census_uint(bytes, &offset, builtin, 1)
		graph_retained_census_uint(bytes, &offset, position.line, 8)
		graph_retained_census_uint(bytes, &offset, position.column, 8)
		graph_retained_census_uint(bytes, &offset, u64(record.diagnostic_count), 4)
		graph_retained_census_uint(bytes, &offset, u64(len(view.name)), 4)
		graph_retained_census_uint(bytes, &offset, u64(len(name)), 4)
		graph_retained_census_uint(bytes, &offset, 2 if record.result.first_is_builtin else 1, 1)
		graph_retained_census_uint(bytes, &offset, u64(len(record.origin.file)), 4)
		graph_retained_census_uint(bytes, &offset, u64(len(record.origin.procedure)), 4)
		graph_retained_census_uint(bytes, &offset, u64(record.origin.line), 4)
		copy(bytes[offset:], transmute([]u8)view.name)
		offset += len(view.name)
		copy(bytes[offset:], transmute([]u8)name)
		offset += len(name)
		copy(bytes[offset:], transmute([]u8)record.origin.file)
		offset += len(record.origin.file)
		copy(bytes[offset:], transmute([]u8)record.origin.procedure)
		offset += len(record.origin.procedure)
	}
	return offset == len(bytes) && os.write_entire_file(path, bytes) == nil
}

@(test)
graph_retained_errors_stop_before_checking :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "bad", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	message := diagnostic.Message{"PAR001", .Error, {1, 0, 1}, "Syntax Error", nil, nil, ""}
	messages := [?]diagnostic.Message{message}
	files := [?]Graph_File{{
		unit = {snapshot = snapshot, messages = messages[:], finding_count = 1, parse_phase = true, complete = true},
		package_index = 0,
	}}
	packages := [?]Graph_Package{{status = .Loaded}}
	findings := [?]Package_Finding{{message, snapshot, false}}
	budget := diagnostic.Budget{limit = 36}
	graph := Package_Graph{
		packages = packages[:], package_count = 1, files = files[:], file_count = 1,
		findings = findings[:], finding_count = 1, root_files = 1, budget = &budget,
	}
	testing.expect(t, graph_retained_has_error(&graph))
	findings[0].message.severity = .Warning
	testing.expect(t, !graph_retained_has_error(&graph))
	findings[0].message.severity = .Error
	findings[0].snapshot = nil
	testing.expect(t, graph_retained_has_error(&graph))
}

@(test)
graph_retained_warnings_do_not_prevent_program_check :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0 && graph.file_count > 0) {return}
	snapshot := graph.files[0].unit.snapshot
	view, view_error := source.view(snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	graph_add_finding(&graph, diagnostic.Message{code = "PAR091", severity = .Warning, primary = {view.file, 0, 0}, message = "warning"}, snapshot)
	if !testing.expect(t, graph.finding_count == 1) {return}
	testing.expect(t, !graph_retained_has_error(&graph))
	_, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, graph.finding_count, 1)
	graph.findings[0].message.severity = .Error
	_, rejected := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, rejected, semantic.Error.Invalid_Value)
}

@(test)
graph_retained_stack_obligation_blocks_completion :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-stack-obligation", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	published: semantic.Retained_Diagnostic_Sink
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	testing.expect_value(t, result.obligation_kind, "Stack_Size")
	testing.expect_value(t, result.first_kind, syntax.Kind.Name)
	testing.expect_value(t, result.origin.procedure, "retained_stmt_record_local_storage")
	if !testing.expect(t, result.first.file != 0 && int(result.first.file) <= graph.file_count) {return}
	view, view_error := source.view(graph.files[int(result.first.file) - 1].unit.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	testing.expect_value(t, view.text[int(result.first.start):int(result.first.end)], "x")
}

@(test)
graph_retained_named_result_stack_blocks_completion :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-result-stack", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	published: semantic.Retained_Diagnostic_Sink
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.obligation_kind, "Stack_Size")
	testing.expect_value(t, result.origin.procedure, "retained_body_bind_signature")
}

@(test)
graph_retained_unsigned_loop_obligation_uses_checked_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {path, kind: string}{
		{"/retained-loop-obligation", "Unsigned_Loop"},
		{"/retained-loop-reverse", "Unsigned_Loop"},
		{"/retained-loop-signed", ""},
		{"/retained-loop-nonzero", ""},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {
			graph_free(&graph)
			return
		}
		published: semantic.Retained_Diagnostic_Sink
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct if example.kind != "" else semantic.Error.None)
		testing.expect_value(t, result.obligation_kind, example.kind)
		if example.kind != "" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Binary_Expression)
		} else {
			testing.expect(t, result.completed && !result.has_errors)
		}
		graph_free(&graph)
	}
}

@(test)
graph_retained_typeid_default_records_obligation :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-typeid-default", "/retained-typeid-default-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {
			graph_free(&graph)
			return
		}
		published: semantic.Retained_Diagnostic_Sink
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.obligation_kind, "Typeid_Default")
		graph_free(&graph)
	}
}

@(test)
graph_retained_completed_body_publishes_error :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-body-diagnostic", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	sink := semantic.Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena)}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &sink)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect(t, result.completed && result.has_errors)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, sink.messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, sink.messages[0].message, "Compile time assertion: false")
}

@(test)
graph_retained_completed_body_publishes_warning :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-body-warning", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	sink := semantic.Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena)}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &sink)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect(t, result.completed && !result.has_errors)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, sink.messages[0].severity, diagnostic.Severity.Warning)
	testing.expect_value(t, sink.messages[0].message, "'size_of(&x)' returns the size of a pointer, not the size of x")
}

@(test)
graph_retained_return_before_constant_completes :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-return-constant", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	published: semantic.Retained_Diagnostic_Sink
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect(t, result.completed && !result.has_errors)
	testing.expect_value(t, published.message_count, 0)
}

@(test)
graph_retained_branch_returns_before_constants_complete :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-branch-constants", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	published: semantic.Retained_Diagnostic_Sink
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, published = &published)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect(t, result.completed && !result.has_errors)
	testing.expect_value(t, published.message_count, 0)
}

@(test)
graph_retained_program_forwards_intrinsics_profile :: proc(t: ^testing.T) {
	description := default_check_description()
	description.feature_overrides = "-sse2,+avx"
	_, valid := graph_retained_intrinsics_profile("1", description)
	testing.expect(t, !valid)
	_, valid = graph_retained_intrinsics_profile("1x", description)
	testing.expect(t, !valid)
	profile, ok := graph_retained_intrinsics_profile("01", description)
	if !testing.expect(t, ok && profile.target_known && !profile.atomic_memory_order_known && profile.fast_math_known) {return}
	testing.expect_value(t, profile.description.feature_overrides, description.feature_overrides)
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-intrinsic-fast", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	missing, missing_error := graph_retained_program(&graph, description, context.allocator)
	testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, missing.stage, semantic.Retained_Program_Stage.Resolution)
	known, known_error := graph_retained_program(&graph, description, context.allocator, intrinsics = profile)
	testing.expect_value(t, known_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, known.stage, semantic.Retained_Program_Stage.Completeness)
}

@(test)
graph_retained_opaque_assembly_is_uncovered :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-asm", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	testing.expect(t, result.first_kind == .Asm_Group || result.first_kind == .Asm_Body_Region)
	testing.expect(t, result.first.file != 0)
}

// Reference: m3compose_imaginary_magnitude and m3compose_imaginary_magnitude_wrapped.
@(test)
graph_retained_invalid_imaginary_magnitude_reaches_semantics :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-imaginary", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect(t, result.stage != .Completeness)
}

// Reference: m3directive_panic_constant and m3directive_panic_ignored.
@(test)
graph_retained_forwards_panic_policy :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph.options.no_entry_point = true
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-panic", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	for policy in ([?]semantic.Retained_Panic_Policy{.Unknown, .Report, .Ignore}) {
		messages: [8]diagnostic.Message
		text: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		report: semantic.Uncovered_Report
		coverage := make([]Retained_Graph_Package_Coverage, graph.package_count, context.allocator)
		defer delete(coverage)
		result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator, coverage, panic_policy = policy)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := Retained_Graph_Stage.Completeness if policy == .Ignore else Retained_Graph_Stage.Directives
		testing.expect_value(t, result.stage, expected)
		testing.expect_value(t, sink.message_count, 1 if policy == .Report else 0)
		if policy == .Report && sink.message_count == 1 {
			testing.expect_value(t, messages[0].message, "Compile time panic: message")
		}
	}
}

@(private="package", require_results)
graph_retained_census_metadata :: proc(description: target.Description, flags: ^[10]semantic.Retained_Universe_Flag_Value, policy := semantic.Retained_Universe_Metadata{}) -> semantic.Retained_Universe_Metadata {
	f16_supported := graph_retained_f16_supported(description)
	flags^ = {
		{.Debug, false}, {.Disable_Assert, false}, {.No_Bounds_Check, false}, {.No_Type_Assert, false},
		{.No_CRT, false}, {.Use_Separate_Modules, description.architecture != "wasm32" && description.architecture != "wasm64p32"}, {.Test, false},
		{.Foreign_Error_Procedures, false}, {.Valgrind_Support, false}, {.LLVM_F16_Supported, f16_supported},
	}
	subsystem := semantic.Retained_Windows_Subsystem.Unknown
	if description.operating_system == "windows" {subsystem = .Console}
	metadata := semantic.Retained_Universe_Metadata{
		bedrock_known = true, nil_allocator_known = true, panic_allocator_known = true, build_mode = .Executable,
		subtarget = .Default, error_pos_style = .Default, optimization = .Minimal, windows_subsystem = subsystem,
		flags = flags[:], sanitizer_known = true, minimum_os_known = true,
	}
	if policy.error_pos_style != .Unknown {metadata.error_pos_style = policy.error_pos_style}
	for selected in policy.flags {
		for &flag in flags {
			if flag.flag == selected.flag {flag.value = selected.value; break}
		}
	}
	if len(policy.flags) != 0 {
		metadata.nil_allocator_known, metadata.nil_allocator = policy.nil_allocator_known, policy.nil_allocator
		metadata.panic_allocator_known, metadata.panic_allocator = policy.panic_allocator_known, policy.panic_allocator
	}
	return metadata
}

@(test)
graph_retained_census_preserves_error_position_style :: proc(t: ^testing.T) {
	flags: [10]semantic.Retained_Universe_Flag_Value
	default := graph_retained_census_metadata(default_check_description(), &flags)
	testing.expect_value(t, default.error_pos_style, semantic.Retained_Error_Pos_Style.Default)
	selected := graph_retained_census_metadata(default_check_description(), &flags, {error_pos_style = .Unix})
	testing.expect_value(t, selected.error_pos_style, semantic.Retained_Error_Pos_Style.Unix)
}

@(private="package", require_results)
graph_retained_probe :: proc(graph: ^Package_Graph, description: target.Description, diagnostics: ^semantic.Retained_Diagnostic_Sink, report: ^semantic.Uncovered_Report, allocator: mem.Allocator, coverage: []Retained_Graph_Package_Coverage = nil, atomic_order_known := false, supplied_universe: ^semantic.Retained_Universe_Metadata = nil, fast_math_known := false, panic_policy := semantic.Retained_Panic_Policy.Unknown, target_features_proven := false) -> (result: Retained_Graph_Probe, error: semantic.Error) {
	if graph == nil || graph.tool_failure || graph.finding_count != 0 ||
	   graph.package_count == 0 || graph.runtime_index < 0 || graph.runtime_index >= graph.package_count ||
	   diagnostics == nil || diagnostics.message_count != 0 || diagnostics.label_count != 0 ||
	   diagnostics.note_count != 0 || diagnostics.text_count != 0 ||
	   report == nil || report.node_total != 0 || report.builtin_total != 0 || report.builtin_count != 0 ||
	   allocator.procedure == nil {
		return {}, .Invalid_Value
	}
	if coverage != nil && len(coverage) != graph.package_count {return {}, .Invalid_Value}
	for stats in coverage {
		if stats.walk_rank != 0 || stats.files != 0 || stats.declarations != 0 ||
		   stats.attributed_imports != 0 ||
		   stats.nested_imports != 0 || stats.source_procedures != 0 || stats.blocked_bodies != 0 ||
		   stats.signatures_attempted != 0 || stats.signatures_prepared != 0 ||
		   stats.bodies_attempted != 0 || stats.bodies_checked != 0 || stats.bodies_deferred != 0 ||
		   stats.whens_attempted != 0 || stats.whens_checked != 0 ||
		   stats.resolution_attempted != 0 || stats.resolution_checked != 0 ||
		   stats.directives_attempted != 0 || stats.directives_checked != 0 ||
		   stats.first_collection.file != 0 || stats.first_source_procedure.file != 0 ||
		   stats.first_attributed_import.file != 0 || stats.first_nested_import.file != 0 ||
		   stats.first_blocked_body.file != 0 {return {}, .Invalid_Value}
		for count, i in stats.collection_kinds {
			if count != 0 || stats.collection_first[i].file != 0 ||
			   stats.syntax_kinds[i] != 0 || stats.syntax_first[i].file != 0 ||
			   stats.signature_kinds[i] != 0 || stats.signature_first[i].file != 0 ||
			   stats.body_kinds[i] != 0 || stats.body_first[i].file != 0 {return {}, .Invalid_Value}
		}
		for count, i in stats.resolution_attempted_kinds {
			if count != 0 || stats.resolution_checked_kinds[i] != 0 {return {}, .Invalid_Value}
		}
	}
	defer if error == .Uncovered_Construct {
		if report.node_total > max(u64) - result.uncovered ||
		   report.builtin_total > max(u64) - result.uncovered - report.node_total {
			error = .Too_Large
		} else {
			result.uncovered += report.node_total + report.builtin_total
			if result.uncovered == 0 {result.uncovered = 1}
		}
	}
	messages := diagnostics.messages
	defer diagnostics.messages = messages
	if graph.budget != nil {
		if graph.budget.stopped || graph.budget.limit < graph.budget.errors {return result, .Invalid_Value}
		diagnostics.messages = messages[:min(len(messages), graph.budget.limit - graph.budget.errors)]
	}
	artifact, artifact_error := semantic.create_artifact(allocator)
	if artifact_error != .None {return result, artifact_error}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, allocator)
	if checker_error != .None {return result, checker_error}
	defer semantic.destroy_retained_checker(&checker)
	universe, universe_error := semantic.artifact_scope(artifact, 0, .Universe)
	if universe_error != .None {return result, universe_error}
	flags: [10]semantic.Retained_Universe_Flag_Value
	metadata := graph_retained_census_metadata(description, &flags)
	if supplied_universe != nil {metadata = supplied_universe^}
	if init_error := semantic.retained_initialize_universe(checker, universe, description, graph.options, metadata); init_error != .None {
		return result, init_error
	}
	packages := make([]semantic.Scope_ID, graph.package_count, allocator)
	files := make([]semantic.Scope_ID, graph.file_count, allocator)
	retained := make([]Retained_Graph_File, graph.file_count, allocator)
	contexts := make([]semantic.Retained_Declaration_File, graph.file_count, allocator)
	order := make([]int, graph.file_count, allocator)
	package_order := make([]int, graph.package_count, allocator)
	defer {
		for &file in retained {
			if file.tree != nil {syntax.destroy_tree(&file.tree)}
			if file.declarations != nil {delete(file.declarations, allocator)}
			if file.pending_statements != nil {delete(file.pending_statements, allocator)}
		}
		if packages != nil {delete(packages, allocator)}
		if files != nil {delete(files, allocator)}
		if retained != nil {delete(retained, allocator)}
		if contexts != nil {delete(contexts, allocator)}
		if order != nil {delete(order, allocator)}
		if package_order != nil {delete(package_order, allocator)}
	}
	if len(packages) != graph.package_count || len(files) != graph.file_count ||
	   len(retained) != graph.file_count || len(contexts) != graph.file_count || len(order) != graph.file_count ||
	   len(package_order) != graph.package_count {
		return result, .Allocation_Failed
	}
	for &pkg in packages {
		scope_error: semantic.Error
		pkg, scope_error = semantic.artifact_scope(artifact, universe, .Package)
		if scope_error != .None {return result, scope_error}
	}
	for file in graph.files[:graph.file_count] {
		if file.package_index < 0 || file.package_index >= graph.package_count {return result, .Invalid_Value}
	}
	if order_error := graph_retained_package_order(graph, package_order, allocator); order_error != .None {
		return result, order_error
	}
	if coverage != nil {
		for package_index, rank in package_order {coverage[package_index].walk_rank = rank + 1}
	}
	order_count, context_count, node_count, text_count, direct_imports := 0, 0, 0, 0, 0
	first_import: source.Span
	unsupported_import: source.Span
	for package_index in package_order {
		for file_index := graph.file_count - 1; file_index >= 0; file_index -= 1 {
			file := &graph.files[file_index]
			if file.package_index != package_index || file.unit.excluded {continue}
			unit := &file.unit
			if unit.front_parsed == nil || !unit.complete || unit.has_errors {return result, .Invalid_Value}
			order[order_count] = file_index
			order_count += 1
			files[file_index], error = semantic.artifact_scope(artifact, packages[package_index], .File)
			if error != .None {return result, error}
			nodes := (^Parsed_Unit_Data)(unit.front_parsed).file_nodes
			if len(nodes) > max(int) - node_count {return result, .Too_Large}
			node_count += len(nodes)
			view, view_error := source.view(unit.snapshot)
			if view_error != .None {return result, .Invalid_Value}
			if len(view.text) > max(int) - text_count {return result, .Too_Large}
			text_count += len(view.text)
			tree, tree_error := syntax.create_tree(unit.snapshot, unit.front_input[:unit.front_input_count], nodes, allocator)
			if tree_error == .Allocation_Failed {return result, .Allocation_Failed}
			if tree_error == .Too_Large {return result, .Too_Large}
			if tree_error != .None {return result, .Invalid_Value}
			retained[file_index].tree = tree
			retained[file_index].declarations = make([]semantic.Collected_Declaration, len(nodes), allocator)
			if len(retained[file_index].declarations) != len(nodes) {return result, .Allocation_Failed}
			retained[file_index].pending_statements = make([]syntax.Node_ID, len(nodes), allocator)
			if len(retained[file_index].pending_statements) != len(nodes) {return result, .Allocation_Failed}
			contexts[context_count] = {
				file = view.file, scope = files[file_index], snapshot = unit.snapshot, tree = tree,
				number_reader = {user_data = unit, decode = graph_decode_number_literal},
				text_reader = {user_data = unit, decode = graph_decode_text_literal},
			}
			context_count += 1
			if coverage != nil {coverage[package_index].files += 1}
			for node in nodes {
				if coverage != nil {
					entry := &coverage[package_index]
					index := int(node.kind)
					if index < 0 || index >= len(entry.syntax_kinds) {return result, .Invalid_Value}
					if entry.syntax_kinds[index] == max(u64) {return result, .Too_Large}
					if entry.syntax_kinds[index] == 0 {entry.syntax_first[index] = node.span}
					entry.syntax_kinds[index] += 1
				}
				if coverage != nil && node.kind == .Block_Statement && node.parent != 0 && int(node.parent) <= len(nodes) {
					region := nodes[int(node.parent) - 1]
					if region.kind == .Region && region.parent != 0 && int(region.parent) <= len(nodes) &&
					   nodes[int(region.parent) - 1].kind == .Procedure_Expression {
						entry := &coverage[package_index]
						if entry.blocked_bodies == max(u64) {return result, .Too_Large}
						entry.blocked_bodies += 1
						if entry.first_blocked_body.file == 0 {entry.first_blocked_body = node.span}
					}
				}
				if node.kind != .Import_Declaration {continue}
				if node.parent != 1 {
					if coverage == nil {
						result.stage, result.first, result.first_kind = .Imports, node.span, node.kind
						return result, .Uncovered_Construct
					}
					if node.parent == 0 || int(node.parent) > len(nodes) {return result, .Invalid_Value}
					parent := nodes[int(node.parent) - 1]
					entry := &coverage[package_index]
					if parent.kind == .Attributed_Declaration && parent.parent == 1 {
						if entry.attributed_imports == max(u64) {return result, .Too_Large}
						entry.attributed_imports += 1
						if entry.first_attributed_import.file == 0 {entry.first_attributed_import = node.span}
					} else {
						if entry.nested_imports == max(u64) {return result, .Too_Large}
						entry.nested_imports += 1
						if entry.first_nested_import.file == 0 {entry.first_nested_import = node.span}
						if unsupported_import.file == 0 {unsupported_import = node.span}
						continue
					}
				}
				if first_import.file == 0 {first_import = node.span}
				direct_imports += 1
			}
		}
	}
	result.files = order_count
	result.direct_imports, result.links = direct_imports, graph.link_count
	if order_count == 0 {return result, .Invalid_Value}
	foreign_paths := make([]semantic.Retained_Foreign_Import_Path, node_count, allocator)
	defer delete(foreign_paths, allocator)
	if len(foreign_paths) != node_count {return result, .Allocation_Failed}
	foreign_path_count := 0
	for file_index in order[:order_count] {
		count, path_error := graph_resolve_foreign_paths(graph, file_index, retained[file_index].tree, description, foreign_paths[foreign_path_count:])
		foreign_path_count += count
		if path_error != .None {return result, path_error}
	}
	bindings_incomplete := false
	binding_first: source.Span
	binding_first_kind := syntax.Kind.Invalid
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		collected, collect_error := semantic.collect_retained_pending_file_declarations(
			artifact, packages[file.package_index], files[file_index], file.unit.snapshot,
			owner.tree, owner.declarations, {user_data = &file.unit, decode = graph_decode_text_literal},
			foreign_paths[:foreign_path_count],
		)
		owner.count = collected.count
		result.declarations += collected.count
		if collect_error != .None {return result, collect_error}
		if collected.binding_uncovered != 0 {
			bindings_incomplete = true
			if binding_first.file == 0 {
				binding_first, binding_first_kind = collected.binding_first.span, collected.binding_first_kind
			}
		}
		if coverage != nil {
			entry := &coverage[file.package_index]
			entry.declarations += collected.count
			if collected.uncovered != 0 && entry.first_collection.file == 0 {
				entry.first_collection, entry.first_collection_kind = collected.first.span, collected.first_kind
			}
			for count, i in collected.uncovered_kinds {
				if count > max(u64) - entry.collection_kinds[i] {return result, .Too_Large}
				if count != 0 && entry.collection_kinds[i] == 0 {
					entry.collection_first[i] = collected.uncovered_first[i].span
				}
				entry.collection_kinds[i] += count
			}
		}
		if u64(collected.uncovered) > max(u64) - result.uncovered {return result, .Too_Large}
		result.uncovered += u64(collected.uncovered)
		if collected.uncovered != 0 && result.first.file == 0 {
			result.stage, result.first, result.first_kind = .Collection, collected.first.span, collected.first_kind
		}
		for declaration in owner.declarations[:owner.count] {
			kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
			if kind_error != .None {return result, kind_error}
			if kind != .Constant && kind != .Procedure {continue}
			register_error := semantic.retained_register_declaration(checker, files[file_index], declaration)
			if register_error != .None {return result, register_error}
			if coverage != nil && kind == .Procedure {
				node, node_error := syntax.node(owner.tree, declaration.declaration)
				if node_error != .None {return result, .Invalid_Value}
				if node.kind == .Value_Declaration && node.parent == 1 {
					entry := &coverage[file.package_index]
					if entry.source_procedures == max(u64) {return result, .Too_Large}
					entry.source_procedures += 1
					if entry.first_source_procedure.file == 0 {entry.first_source_procedure = node.span}
					if entry.signatures_attempted == max(u64) {return result, .Too_Large}
					entry.signatures_attempted += 1
					signature_sink: semantic.Retained_Diagnostic_Sink
					input := semantic.Retained_Check_Input{
						checker = checker, tree = owner.tree, scope = files[file_index], node = declaration.declaration,
						snapshot = file.unit.snapshot, description = description, options = graph.options,
						scratch = allocator, diagnostics = &signature_sink, declaration_files = contexts[:context_count],
						foreign_import_paths = foreign_paths[:foreign_path_count],
						panic_policy = panic_policy,
						target_features_proven = target_features_proven,
						retention_owner = declaration.symbol,
						number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
						text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
					}
					signature_report: semantic.Uncovered_Report
					signature, body, signature_error := semantic.retained_prepare_scope_independent_procedure(input, &signature_report)
					if signature_error == .Uncovered_Construct {
						if signature_report.node_total == 0 || signature_report.builtin_total != 0 {return result, .Invalid_Value}
						for count, i in signature_report.node_counts {
							if count > max(u64) - entry.signature_kinds[i] {return result, .Too_Large}
							if count != 0 && entry.signature_kinds[i] == 0 {entry.signature_first[i] = signature_report.node_first[i]}
							entry.signature_kinds[i] += count
						}
					} else if signature_error != .None {
						return result, signature_error
					} else {
						if signature == 0 || body == 0 || signature_sink.message_count != 0 {return result, .Invalid_Value}
						if entry.signatures_prepared == max(u64) {return result, .Too_Large}
						entry.signatures_prepared += 1
						body_node, body_node_error := syntax.node(owner.tree, body)
						if body_node_error != .None || body_node.kind != .Block_Statement {return result, .Invalid_Value}
						current, current_error := syntax.first_child(owner.tree, body)
						if current_error != .None {return result, .Invalid_Value}
						safe_body := true
						for current != 0 {
							statement, statement_error := syntax.node(owner.tree, current)
							if statement_error != .None {return result, .Invalid_Value}
							if statement.kind == .Return_Statement {
								operator, operator_error := syntax.first_child(owner.tree, current)
								if operator_error != .None || operator == 0 {return result, .Invalid_Value}
								value, value_error := syntax.next_sibling(owner.tree, operator)
								if value_error != .None {return result, .Invalid_Value}
								if value != 0 {safe_body = false}
							} else if statement.kind != .Empty_Statement {
								safe_body = false
							}
							current, current_error = syntax.next_sibling(owner.tree, current)
							if current_error != .None {return result, .Invalid_Value}
						}
						if !safe_body {
							if entry.bodies_deferred == max(u64) {return result, .Too_Large}
							entry.bodies_deferred += 1
							continue
						}
						parent, parent_error := syntax.node(owner.tree, body_node.parent)
						if parent_error != .None {return result, .Invalid_Value}
						procedure := body_node.parent
						if parent.kind == .Region {
							procedure = parent.parent
							parent, parent_error = syntax.node(owner.tree, procedure)
							if parent_error != .None {return result, .Invalid_Value}
						}
						if parent.kind != .Procedure_Expression {return result, .Invalid_Value}
						if entry.bodies_attempted == max(u64) {return result, .Too_Large}
						entry.bodies_attempted += 1
						input.node = procedure
						body_report: semantic.Uncovered_Report
						body_error := semantic.retained_check_procedure_body(input, &body_report)
						if body_error == .Uncovered_Construct {
							if body_report.node_total == 0 || body_report.builtin_total != 0 {return result, .Invalid_Value}
							for count, i in body_report.node_counts {
								if count > max(u64) - entry.body_kinds[i] {return result, .Too_Large}
								if count != 0 && entry.body_kinds[i] == 0 {entry.body_first[i] = body_report.node_first[i]}
								entry.body_kinds[i] += count
							}
						} else if body_error != .None {
							return result, body_error
						} else {
							if signature_sink.message_count != 0 {return result, .Invalid_Value}
							if entry.bodies_checked == max(u64) {return result, .Too_Large}
							entry.bodies_checked += 1
						}
					}
				}
			}
		}
	}
	result.pending_collection_complete = true
	when #config(THOR_M3_GROUP_BENCH, false) {
		result.group_benchmark_total, result.group_benchmark_peak, result.group_benchmark_error =
			graph_generic_group_benchmark(graph, checker, artifact, files, retained, contexts[:context_count], description)
	}
	if coverage != nil && (unsupported_import.file != 0 || result.first.file != 0 && bindings_incomplete) {
		has_nested_import := false
		for stats in coverage {
			if stats.nested_imports != 0 {has_nested_import = true; break}
		}
		if !has_nested_import {
			result.imports, error = graph_collect_imports(graph, checker, packages, files)
			if error != .None {return result, error}
		}
	}
	if unsupported_import.file != 0 {
		if result.uncovered == max(u64) {return result, .Too_Large}
		result.uncovered += 1
		result.stage, result.first, result.first_kind = .Imports, unsupported_import, .Import_Declaration
		return result, .Uncovered_Construct
	}
	if result.first.file != 0 {
		if coverage == nil {return result, .Uncovered_Construct}
		if bindings_incomplete {
			result.first, result.first_kind = binding_first, binding_first_kind
			return result, .Uncovered_Construct
		}
		result.first = {}
		result.first_kind = .Invalid
	}
	result.stage = .Imports
	result.imports, error = graph_collect_imports(graph, checker, packages, files)
	if error != .None {return result, error}
	intrinsics, builtin := semantic.Scope_ID(0), semantic.Scope_ID(0)
	for file_index in order[:order_count] {
		unit := &graph.files[file_index].unit
		for imp, import_index in unit.imports {
			linked := false
			for link in graph.links[:graph.link_count] {
				if link.file_index == file_index && link.import_index == import_index {linked = true; break}
			}
			if linked {continue}
			span, span_ok := graph_import_span(unit, import_index)
			if !span_ok {return result, .Invalid_Value}
			is_intrinsics := imp.path == "base:intrinsics" || imp.path == "core:intrinsics"
			is_builtin := imp.path == "base:builtin" || imp.path == "core:builtin"
			if !is_intrinsics && !is_builtin {
				result.first, result.first_kind = span, .Import_Declaration
				return result, .Uncovered_Construct
			}
			if is_intrinsics && intrinsics == 0 {
				intrinsics, error = semantic.artifact_scope(artifact, universe, .Package)
				if error != .None {return result, error}
				if init_error := semantic.retained_initialize_intrinsics(checker, intrinsics, {
					target_known = true, description = description, atomic_memory_order_known = atomic_order_known,
					fast_math_known = fast_math_known,
				}); init_error != .None {return result, init_error}
			}
			if is_builtin && builtin == 0 {
				builtin, error = semantic.artifact_scope(artifact, universe, .Package)
				if error != .None {return result, error}
			}
			target := intrinsics if is_intrinsics else builtin
			name := "intrinsics" if is_intrinsics else "builtin"
			if imp.has_alias {name = imp.alias}
			_, import_error := semantic.collect_retained_import(checker, files[file_index], target, name, span)
			if import_error != .None {return result, import_error}
			result.imports += 1
		}
	}
	if result.imports != direct_imports {
		result.first, result.first_kind = first_import, .Import_Declaration
		return result, .Uncovered_Construct
	}
	if node_count > (max(int) - text_count) / 128 {return result, .Too_Large}
	name_messages := make([]diagnostic.Message, node_count, allocator)
	name_labels := make([]diagnostic.Label, node_count, allocator)
	name_text := make([]u8, text_count + 128 * node_count, allocator)
	defer {
		if name_messages != nil {delete(name_messages, allocator)}
		if name_labels != nil {delete(name_labels, allocator)}
		if name_text != nil {delete(name_text, allocator)}
	}
	if len(name_messages) != node_count || len(name_labels) != node_count ||
	   len(name_text) != text_count + 128 * node_count {return result, .Allocation_Failed}
	result.stage = .Names
	first, duplicate, name_error := graph_retained_names(artifact, name_messages, name_labels, name_text)
	if name_error != .None {return result, name_error}
	if duplicate {result.first, result.first_kind = first, .Name; return result, .Uncovered_Construct}
	when_nodes := make([]syntax.Node_ID, node_count, allocator)
	defer delete(when_nodes, allocator)
	if len(when_nodes) != node_count {return result, .Allocation_Failed}
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		input := semantic.Retained_Check_Input{
			checker = checker, tree = owner.tree, scope = files[file_index], snapshot = file.unit.snapshot,
			description = description, options = graph.options, scratch = allocator,
			diagnostics = diagnostics, declaration_files = contexts[:context_count],
			foreign_import_paths = foreign_paths[:foreign_path_count],
			panic_policy = panic_policy,
			target_features_proven = target_features_proven,
			number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
			text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
		}
		nodes := (^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes
		when_count := 0
		for node, index in nodes {
			if node.kind != .When_Statement || node.parent == 0 || int(node.parent) > len(nodes) {continue}
			parent := nodes[int(node.parent) - 1]
			deferred := parent.kind == .File
			if parent.kind == .Foreign_Declaration_Block {
				current := parent.parent
				for current != 0 {
					if int(current) > len(nodes) {return result, .Invalid_Value}
					ancestor := nodes[int(current) - 1]
					if ancestor.kind == .File {deferred = true; break}
					#partial switch ancestor.kind {
					case .Foreign_Body_Region, .Foreign_Block_Declaration, .Region, .Attributed_Declaration:
						current = ancestor.parent
					case:
						current = 0
					}
				}
			}
			if !deferred {continue}
			at := when_count
			for at > 0 && nodes[int(when_nodes[at - 1]) - 1].span.start > node.span.start {
				when_nodes[at] = when_nodes[at - 1]
				at -= 1
			}
			when_nodes[at] = syntax.Node_ID(index + 1)
			when_count += 1
		}
		for item in when_nodes[:when_count] {
			node := nodes[int(item) - 1]
			result.stage = .When
			input.node = item
			if coverage != nil {
				entry := &coverage[file.package_index]
				if entry.whens_attempted == max(u64) {return result, .Too_Large}
				entry.whens_attempted += 1
			}
			count, pending_count, when_error := semantic.retained_collect_when_pending(
				input, owner.declarations[owner.count:], owner.pending_statements[owner.pending_count:], report,
			)
			owner.count += count
			owner.pending_count += pending_count
			result.declarations += count
			result.whens += 1
			if when_error != .None {result.first, result.first_kind = node.span, node.kind; return result, when_error}
			if diagnostics.message_count != 0 {
				result.first, result.first_kind = diagnostics.messages[0].primary, node.kind
				return result, .Uncovered_Construct
			}
			if coverage != nil {
				entry := &coverage[file.package_index]
				if entry.whens_checked == max(u64) {return result, .Too_Large}
				entry.whens_checked += 1
			}
			first, duplicate, name_error = graph_retained_names(artifact, name_messages, name_labels, name_text)
			if name_error != .None {return result, name_error}
			if duplicate {result.stage, result.first, result.first_kind = .Names, first, .Name; return result, .Uncovered_Construct}
		}
	}
	result.stage = .Resolution
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		for i in 1..<owner.count {
			current := owner.declarations[i]
			node, node_error := syntax.node(owner.tree, current.declaration)
			if node_error != .None {return result, .Invalid_Value}
			at := i
			for at > 0 {
				previous, previous_error := syntax.node(owner.tree, owner.declarations[at - 1].declaration)
				if previous_error != .None {return result, .Invalid_Value}
				if previous.span.start <= node.span.start {break}
				owner.declarations[at] = owner.declarations[at - 1]
				at -= 1
			}
			owner.declarations[at] = current
		}
		for declaration in owner.declarations[:owner.count] {
			input := semantic.Retained_Check_Input{
				checker = checker, tree = owner.tree, scope = files[file_index], node = declaration.declaration,
				snapshot = file.unit.snapshot, description = description, options = graph.options, scratch = allocator,
				diagnostics = diagnostics, declaration_files = contexts[:context_count],
				foreign_import_paths = foreign_paths[:foreign_path_count],
				panic_policy = panic_policy,
				target_features_proven = target_features_proven,
				number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
				text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
			}
			node, node_error := syntax.node(owner.tree, declaration.declaration)
			if node_error != .None {return result, .Invalid_Value}
			reserved, reserved_error := semantic.retained_check_reserved_entry(checker, packages[0], declaration.symbol, diagnostics)
			if reserved_error != .None {result.first, result.first_kind = node.span, node.kind; return result, reserved_error}
			if reserved {
				result.first, result.first_kind = diagnostics.messages[0].primary, node.kind
				return result, .Uncovered_Construct
			}
			kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
			if kind_error != .None {return result, kind_error}
			if kind != .Constant && kind != .Procedure && kind != .Type_Name {
				result.first, result.first_kind = node.span, node.kind
				return result, .Uncovered_Construct
			}
			if coverage != nil {
				entry := &coverage[file.package_index]
				if entry.resolution_attempted == max(u64) ||
				   entry.resolution_attempted_kinds[int(kind)] == max(u64) {return result, .Too_Large}
				entry.resolution_attempted += 1
				entry.resolution_attempted_kinds[int(kind)] += 1
			}
			operand, resolve_error := semantic.retained_resolve_declaration(input, declaration.symbol, report)
			if resolve_error != .None {result.first, result.first_kind = node.span, node.kind; return result, resolve_error}
			if operand.mode == .Generic_Record {
				result.first, result.first_kind = node.span, node.kind
				return result, .Uncovered_Construct
			}
			if diagnostics.message_count != 0 {
				result.first, result.first_kind = diagnostics.messages[0].primary, node.kind
				return result, .Uncovered_Construct
			}
			if coverage != nil {
				entry := &coverage[file.package_index]
				if entry.resolution_checked == max(u64) ||
				   entry.resolution_checked_kinds[int(kind)] == max(u64) {return result, .Too_Large}
				entry.resolution_checked += 1
				entry.resolution_checked_kinds[int(kind)] += 1
			}
			result.resolved += 1
		}
	}
	result.stage = .Directives
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		if owner.pending_count != 0 {
			node, node_error := syntax.node(owner.tree, owner.pending_statements[0])
			if node_error != .None {return result, .Invalid_Value}
			result.first, result.first_kind = node.span, node.kind
			return result, .Uncovered_Construct
		}
		item, item_error := syntax.first_child(owner.tree, 1)
		if item_error != .None {return result, .Invalid_Value}
		for item != 0 {
			node, node_error := syntax.node(owner.tree, item)
			if node_error != .None {return result, .Invalid_Value}
			if node.kind == .Expression_Statement {
				list, list_error := syntax.first_child(owner.tree, item)
				if list_error != .None || list == 0 {return result, .Invalid_Value}
				list_node, list_node_error := syntax.node(owner.tree, list)
				next, next_error := syntax.next_sibling(owner.tree, list)
				if list_node_error != .None || list_node.kind != .Expression_List ||
				   next_error != .None || next != 0 {return result, .Invalid_Value}
				expression, expression_error := syntax.first_child(owner.tree, list)
				if expression_error != .None || expression == 0 {return result, .Invalid_Value}
				expression_node, expression_node_error := syntax.node(owner.tree, expression)
				next, next_error = syntax.next_sibling(owner.tree, expression)
				if expression_node_error != .None || next_error != .None || next != 0 {return result, .Invalid_Value}
				if expression_node.kind != .Call_Expression {
					result.first, result.first_kind = node.span, node.kind
					return result, .Uncovered_Construct
				}
				callee, callee_error := syntax.first_child(owner.tree, expression)
				if callee_error != .None || callee == 0 {return result, .Invalid_Value}
				callee_node, callee_node_error := syntax.node(owner.tree, callee)
				if callee_node_error != .None {return result, .Invalid_Value}
				if callee_node.kind != .Basic_Directive {
					result.first, result.first_kind = node.span, node.kind
					return result, .Uncovered_Construct
				}
				if result.directives_attempted == max(int) {return result, .Too_Large}
				result.directives_attempted += 1
				if coverage != nil {
					entry := &coverage[file.package_index]
					if entry.directives_attempted == max(u64) {return result, .Too_Large}
					entry.directives_attempted += 1
				}
				input := semantic.Retained_Check_Input{
					checker = checker, tree = owner.tree, scope = files[file_index], node = expression,
					snapshot = file.unit.snapshot, description = description, options = graph.options,
					scratch = allocator, diagnostics = diagnostics, declaration_files = contexts[:context_count],
					foreign_import_paths = foreign_paths[:foreign_path_count],
					panic_policy = panic_policy,
					target_features_proven = target_features_proven,
					number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
					text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
				}
				operand, directive_error := semantic.check_retained_expression(input, report)
				if directive_error != .None {
					result.first, result.first_kind = node.span, node.kind
					return result, directive_error
				}
				if diagnostics.message_count != 0 || operand.mode == .Invalid {
					result.first, result.first_kind = node.span, node.kind
					if diagnostics.message_count != 0 {result.first = diagnostics.messages[0].primary}
					return result, .Uncovered_Construct
				}
				if result.directives_checked == max(int) {return result, .Too_Large}
				result.directives_checked += 1
				if coverage != nil {
					entry := &coverage[file.package_index]
					if entry.directives_checked == max(u64) {return result, .Too_Large}
					entry.directives_checked += 1
				}
			}
			item, item_error = syntax.next_sibling(owner.tree, item)
			if item_error != .None {return result, .Invalid_Value}
		}
	}
	result.stage = .Entry
	for file_index in order[:order_count] {
		if graph.files[file_index].package_index != 0 {continue}
		first, token_error := syntax.token(retained[file_index].tree, 0)
		if token_error != .None {return result, .Invalid_Value}
		entry_error := semantic.retained_check_missing_entry(checker, packages[0], first.span, graph.options, diagnostics)
		if entry_error != .None {return result, entry_error}
		if diagnostics.message_count != 0 {
			result.first, result.first_kind = diagnostics.messages[0].primary, .File
			return result, .Uncovered_Construct
		}
		result.first, result.first_kind = first.span, .File
		result.stage = .Completeness
		return result, .Uncovered_Construct
	}
	return result, .Invalid_Value
}

@(private="package")
graph_retained_test_list :: proc(path: string, entries: []platform.Directory_Entry, pool: []u8) -> (int, platform.File_Error) {
	if path == "/runtime-builtin/base/runtime" || path == "/runtime-builtin-wrapped/base/runtime" ||
	   path == "/runtime-builtin-extra/base/runtime" || path == "/runtime-location/base/runtime" ||
	   path == "/runtime-inline/base/runtime" || path == "/runtime-context-default/base/runtime" ||
	   path == "/runtime-disabled/base/runtime" || path == "/runtime-soa/base/runtime" ||
	   path == "/runtime-map/base/runtime" || path == "/runtime-group/base/runtime" {
		name := "runtime.odin"
		if len(entries) == 0 || len(pool) < len(name) {return 0, .Too_Many}
		copy(pool, name)
		entries[0] = {string(pool[:len(name)]), .File}
		return 1, .None
	}
	if path != "/entry-signature" && path != "/entry-signature-wrapped" &&
	   path != "/entry-convention" && path != "/entry-convention-wrapped" &&
	   path != "/retained-generic-feature" && path != "/retained-generic-feature-wrapped" &&
	   path != "/retained" && path != "/retained-unknown" && path != "/retained-intrinsic" &&
	   path != "/retained-builtin" && path != "/retained-builtin-missing" && path != "/retained-intrinsic-atomic" &&
	   path != "/retained-intrinsic-fast" && path != "/retained-intrinsic-fast-unknown" &&
	   path != "/retained-import-when" && path != "/retained-import-when-shadow" && path != "/retained-package-inventory" &&
	   path != "/retained-policy-init" && path != "/retained-policy-fini" && path != "/retained-policy-init-unknown" &&
	   path != "/retained-order" && path != "/retained-enum" && path != "/retained-census" &&
	   path != "/retained-census-import" && path != "/retained-directive" && path != "/retained-true-directive" &&
	   path != "/retained-signatures" && path != "/retained-bodies" && path != "/retained-body-census" &&
	   path != "/retained-stack-obligation" && path != "/retained-result-stack" && path != "/retained-loop-obligation" &&
	   path != "/retained-loop-signed" && path != "/retained-loop-nonzero" && path != "/retained-loop-reverse" &&
	   path != "/retained-typeid-default" && path != "/retained-typeid-default-wrapped" &&
	   path != "/retained-body-diagnostic" && path != "/retained-body-warning" && path != "/retained-return-constant" &&
	   path != "/retained-branch-constants" &&
	   path != "/retained-body-file-policy" && path != "/retained-body-nested-policy" && path != "/retained-shadow" &&
	   path != "/retained-conditional-shadow" && path != "/retained-using" && path != "/retained-foreign-when" &&
	   path != "/retained-generic" && path != "/retained-metadata" && path != "/retained-policy" && path != "/retained-asm" && path != "/retained-panic" &&
	   path != "/retained-imaginary" && path != "/retained-replay" && path != "/retained-replay-wrapped" &&
	   path != "/retained-generic-alias" && path != "/retained-generic-alias-wrapped" &&
	   path != "/retained-generic-alias-use" &&
	   path != "/retained-record-overload" && path != "/retained-record-overload-wrapped" &&
	   path != "/retained-variadic-overload-duplicate" && path != "/retained-record-overload-duplicate" &&
	   path != "/retained-uninitialized" && path != "/retained-uninitialized-wrapped" &&
	   path != "/retained-empty-variable" && path != "/retained-empty-variable-wrapped" &&
	   path != "/retained-when-variable" && path != "/retained-when-variable-wrapped" &&
	   path != "/retained-when-variable-attribute" && path != "/retained-poly-align" &&
	   path != "/retained-poly-align-wrapped" && path != "/retained-poly-align-invalid" &&
	   path != "/retained-poly-align-shadow" && path != "/retained-poly-align-cell" &&
	   path != "/retained-poly-align-value" && path != "/retained-poly-align-value-wrapped" &&
	   path != "/retained-poly-align-boolean" && path != "/retained-poly-align-boolean-wrapped" &&
	   path != "/retained-poly-align-power" && path != "/retained-poly-align-power-wrapped" &&
	   path != "/retained-poly-align-large" && path != "/retained-poly-align-large-wrapped" &&
	   path != "/retained-poly-deferred-field" && path != "/retained-poly-deferred-field-wrapped" &&
	   path != "/retained-runtime-builtin" && path != "/retained-runtime-builtin-wrapped" &&
	   path != "/retained-runtime-builtin-extra" && path != "/retained-user-builtin-record" &&
	   path != "/retained-location-default" && path != "/retained-location-default-wrapped" &&
	   path != "/retained-location-wrong" && path != "/retained-location-outside" &&
	   path != "/retained-location-inferred" && path != "/retained-location-inferred-wrapped" &&
	   path != "/retained-location-inferred-nil" && path != "/retained-constant-set" &&
	   path != "/retained-constant-set-wrapped" && path != "/retained-constant-set-range" &&
	   path != "/retained-constant-set-bounds" && path != "/retained-constant-set-or" &&
	   path != "/retained-subtarget" && path != "/retained-subtarget-wrapped" &&
	   path != "/retained-opt-minimal" && path != "/retained-opt-none" &&
	   path != "/retained-require-results" && path != "/retained-require-results-wrapped" &&
	   path != "/retained-inline-conditional" && path != "/retained-inline-conditional-wrapped" &&
	   path != "/retained-require-conditions" && path != "/retained-require-conditions-wrapped" &&
	   path != "/retained-require-void" && path != "/retained-require-extra" &&
	   path != "/retained-import-alias" && path != "/retained-import-alias-wrapped" &&
	   path != "/retained-import-alias-value" && path != "/retained-import-alias-value-wrapped" &&
	   path != "/retained-import-alias-conditional" && path != "/retained-import-alias-conditional-wrapped" &&
	   path != "/retained-integer-conversion" && path != "/retained-integer-conversion-wrapped" &&
	   path != "/retained-integer-conversion-overflow" && path != "/retained-integer-conversion-overflow-wrapped" &&
	   path != "/retained-selected-procedure" && path != "/retained-selected-procedure-wrapped" &&
	   path != "/retained-selected-procedure-body" && path != "/retained-selected-procedure-body-wrapped" &&
	   path != "/retained-lifecycle" && path != "/retained-lifecycle-wrapped" &&
	   path != "/retained-lifecycle-parameter" && path != "/retained-lifecycle-parameter-wrapped" &&
	   path != "/retained-deferred-procedure" && path != "/retained-deferred-procedure-wrapped" &&
	   path != "/retained-deferred-procedure-call" && path != "/retained-deferred-procedure-call-wrapped" &&
	   path != "/retained-deferred-procedure-mismatch" && path != "/retained-deferred-procedure-mismatch-wrapped" &&
	   path != "/retained-record-pattern-box" && path != "/retained-record-pattern-box-wrapped" &&
	   path != "/retained-record-pattern-pair" && path != "/retained-record-pattern-pair-wrapped" &&
	   path != "/retained-record-pattern-value" && path != "/retained-record-pattern-value-wrapped" &&
	   path != "/retained-record-pattern-few" && path != "/retained-record-pattern-few-wrapped" &&
	   path != "/retained-record-pattern-many" && path != "/retained-record-pattern-many-wrapped" &&
	   path != "/retained-record-pattern-value-for-type" && path != "/retained-record-pattern-value-for-type-wrapped" &&
	   path != "/retained-record-pattern-type-for-value" && path != "/retained-record-pattern-type-for-value-wrapped" &&
	   path != "/retained-record-pattern-box-call" && path != "/retained-record-pattern-box-call-wrapped" &&
	   path != "/retained-record-pattern-pair-call" && path != "/retained-record-pattern-pair-call-wrapped" &&
	   path != "/retained-record-pattern-value-call" && path != "/retained-record-pattern-value-call-wrapped" &&
	   path != "/retained-record-pattern-duplicate" && path != "/retained-record-pattern-duplicate-wrapped" &&
	   path != "/retained-record-pattern-prior" && path != "/retained-record-pattern-prior-wrapped" &&
	   path != "/retained-record-pattern-named" && path != "/retained-record-pattern-named-wrapped" &&
	   path != "/retained-procedure-link" && path != "/retained-procedure-link-wrapped" &&
	   path != "/retained-procedure-require-false" && path != "/retained-procedure-require-false-wrapped" &&
	   path != "/retained-procedure-link-reserved" && path != "/retained-procedure-link-reserved-wrapped" &&
	   path != "/retained-procedure-link-duplicate" && path != "/retained-procedure-link-duplicate-wrapped" &&
	   path != "/retained-procedure-require-invalid" && path != "/retained-procedure-require-invalid-wrapped" &&
	   path != "/retained-procedure-export" && path != "/retained-procedure-export-wrapped" &&
	   path != "/retained-procedure-link-affixes" && path != "/retained-procedure-link-affixes-wrapped" &&
	   path != "/retained-procedure-link-conflict" && path != "/retained-procedure-link-conflict-wrapped" &&
	   path != "/retained-procedure-require-inline" && path != "/retained-procedure-require-inline-wrapped" &&
	   path != "/retained-no-instrumentation" && path != "/retained-no-instrumentation-wrapped" &&
	   path != "/retained-instrumentation-enabled" && path != "/retained-instrumentation-enabled-wrapped" &&
	   path != "/retained-instrumentation-invalid" && path != "/retained-instrumentation-invalid-wrapped" &&
	   path != "/retained-instrumentation-required" && path != "/retained-instrumentation-required-wrapped" &&
	   path != "/retained-instrumentation-call" && path != "/retained-instrumentation-call-wrapped" &&
	   path != "/retained-separate-modules" && path != "/retained-separate-modules-wrapped" &&
	   path != "/retained-separate-modules-wasm" && path != "/retained-separate-modules-wasm-wrapped" &&
	   path != "/retained-f16" && path != "/retained-f16-wrapped" &&
	   path != "/retained-f16-wasm" && path != "/retained-f16-wasm-wrapped" &&
	   path != "/retained-private-type-alias" && path != "/retained-private-type-alias-wrapped" &&
	   path != "/retained-private-type-alias-selected" && path != "/retained-private-type-alias-selected-wrapped" &&
	   path != "/retained-private-type-alias-unknown" && path != "/retained-private-type-alias-unknown-wrapped" &&
	   path != "/retained-private-type-alias-cross" && path != "/retained-private-type-alias-cross-wrapped" &&
	   path != "/retained-procedure-optimization" && path != "/retained-procedure-optimization-wrapped" &&
	   path != "/retained-procedure-optimization-none" && path != "/retained-procedure-optimization-none-wrapped" &&
	   path != "/retained-procedure-optimization-inline" && path != "/retained-procedure-optimization-inline-wrapped" &&
	   path != "/retained-procedure-optimization-invalid" && path != "/retained-procedure-optimization-invalid-wrapped" &&
	   path != "/retained-private-constructed-simd" && path != "/retained-private-constructed-simd-wrapped" &&
	   path != "/retained-private-constructed-record" && path != "/retained-private-constructed-record-wrapped" &&
	   path != "/retained-private-constructed-enum" && path != "/retained-private-constructed-enum-wrapped" &&
	   path != "/retained-private-constructed-selected" && path != "/retained-private-constructed-selected-wrapped" &&
	   path != "/retained-private-constructed-unknown" && path != "/retained-private-constructed-unknown-wrapped" &&
	   path != "/retained-private-constructed-cross" && path != "/retained-private-constructed-cross-wrapped" &&
	   path != "/retained-constant-compound-sequence" && path != "/retained-constant-compound-sequence-wrapped" &&
	   path != "/retained-constant-compound-short" && path != "/retained-constant-compound-short-wrapped" &&
	   path != "/retained-constant-compound-over" && path != "/retained-constant-compound-over-wrapped" &&
	   path != "/retained-target-feature-private" && path != "/retained-target-feature-private-wrapped" &&
	   path != "/retained-target-feature-call" && path != "/retained-target-feature-call-wrapped" &&
	   path != "/retained-target-feature-disabled" && path != "/retained-target-feature-disabled-wrapped" &&
	   path != "/retained-target-feature-generic" && path != "/retained-target-feature-generic-wrapped" &&
	   path != "/retained-target-feature-generic-call" && path != "/retained-target-feature-generic-call-wrapped" &&
	   path != "/retained-target-feature-generic-invalid" && path != "/retained-target-feature-generic-invalid-wrapped" &&
	   path != "/retained-generic-simd-signature" && path != "/retained-generic-simd-signature-wrapped" &&
	   path != "/retained-no-sanitize-generic" && path != "/retained-no-sanitize-generic-wrapped" &&
	   path != "/retained-no-sanitize-procedure" && path != "/retained-no-sanitize-procedure-wrapped" &&
	   path != "/retained-no-sanitize-value" && path != "/retained-no-sanitize-value-wrapped" &&
	   path != "/retained-no-sanitize-missing" && path != "/retained-no-sanitize-missing-wrapped" &&
	   path != "/retained-directive-statement" && path != "/retained-directive-statement-wrapped" &&
	   path != "/retained-directive-transformed" && path != "/retained-directive-transformed-wrapped" &&
	   path != "/retained-body-convention" && path != "/retained-body-convention-wrapped" &&
	   path != "/retained-file-no-instrumentation" && path != "/retained-file-no-instrumentation-wrapped" &&
	   path != "/retained-file-instrumentation-override" && path != "/retained-file-instrumentation-override-wrapped" &&
	   path != "/retained-context-init" && path != "/retained-context-init-wrapped" &&
	   path != "/retained-context-infer" && path != "/retained-context-infer-wrapped" &&
	   path != "/retained-if-init" && path != "/retained-if-init-wrapped" &&
	   path != "/retained-required-exit" && path != "/retained-required-exit-wrapped" &&
	   path != "/retained-context-before" && path != "/retained-context-before-wrapped" &&
	   path != "/retained-context-nested" && path != "/retained-context-nested-wrapped" &&
	   path != "/retained-foreign-pending-body" && path != "/retained-foreign-pending-body-wrapped" &&
	   path != "/retained-body-signature" && path != "/retained-body-signature-wrapped" &&
	   path != "/retained-body-signature-missing" && path != "/retained-body-signature-missing-wrapped" &&
	   path != "/retained-nil-comparison" && path != "/retained-nil-comparison-wrapped" &&
	   path != "/retained-nil-return" && path != "/retained-nil-return-wrapped" &&
	   path != "/retained-nil-return-invalid" && path != "/retained-nil-return-invalid-wrapped" &&
	   path != "/retained-local-inferred" && path != "/retained-local-inferred-wrapped" &&
	   path != "/retained-local-empty-union" && path != "/retained-local-empty-union-wrapped" &&
	   path != "/retained-runtime-cast" && path != "/retained-runtime-cast-wrapped" &&
	   path != "/retained-cast-comparison" && path != "/retained-cast-comparison-wrapped" &&
	   path != "/retained-runtime-transmute" && path != "/retained-runtime-transmute-wrapped" &&
	   path != "/retained-runtime-transmute-tagged" && path != "/retained-runtime-transmute-tagged-wrapped" &&
	   path != "/retained-runtime-transmute-invalid" && path != "/retained-runtime-transmute-invalid-wrapped" &&
	   path != "/retained-runtime-equality" && path != "/retained-runtime-equality-wrapped" &&
	   path != "/retained-runtime-equality-invalid" && path != "/retained-runtime-equality-invalid-wrapped" &&
	   path != "/retained-runtime-composite" && path != "/retained-runtime-composite-wrapped" &&
	   path != "/retained-runtime-composite-invalid" && path != "/retained-runtime-composite-invalid-wrapped" &&
	   path != "/retained-local-uninitialized" && path != "/retained-local-uninitialized-wrapped" &&
	   path != "/retained-local-type" && path != "/retained-local-type-wrapped" &&
	   path != "/retained-pointer-assignment" && path != "/retained-pointer-assignment-wrapped" &&
	   path != "/retained-pointer-parameter-assign" && path != "/retained-pointer-parameter-assign-wrapped" &&
	   path != "/retained-field-assignment" && path != "/retained-field-assignment-wrapped" &&
	   path != "/retained-bit-field-write" && path != "/retained-bit-field-write-wrapped" &&
	   path != "/retained-diverging-body" && path != "/retained-diverging-body-wrapped" &&
	   path != "/retained-diverging-fallthrough" && path != "/retained-diverging-fallthrough-wrapped" &&
	   path != "/retained-diverging-return" && path != "/retained-diverging-return-wrapped" &&
	   path != "/retained-discard-call" && path != "/retained-discard-call-wrapped" &&
	   path != "/retained-discard-call-required" && path != "/retained-discard-call-required-wrapped" &&
	   path != "/retained-discard-call-transformed" && path != "/retained-discard-call-transformed-wrapped" &&
	   path != "/retained-discard-call-when" && path != "/retained-discard-call-when-wrapped" &&
	   path != "/retained-discard-call-auto" && path != "/retained-discard-call-auto-wrapped" &&
	   path != "/retained-convention-call" && path != "/retained-convention-call-wrapped" &&
	   path != "/retained-intrinsic-statement" && path != "/retained-intrinsic-statement-wrapped" &&
	   path != "/retained-pointer-cast" && path != "/retained-pointer-cast-wrapped" &&
	   path != "/retained-pointer-cast-invalid" && path != "/retained-pointer-cast-invalid-wrapped" &&
	   path != "/retained-compound-field" && path != "/retained-compound-field-wrapped" &&
	   path != "/retained-compound-field-zero" && path != "/retained-compound-field-zero-wrapped" &&
	   path != "/retained-cstring-cast" && path != "/retained-cstring-cast-wrapped" &&
	   path != "/retained-cstring-cast-invalid" && path != "/retained-cstring-cast-invalid-wrapped" &&
	   path != "/retained-cstring-cast-constant" && path != "/retained-cstring-cast-constant-wrapped" &&
	   path != "/retained-multi-inferred" && path != "/retained-multi-inferred-wrapped" &&
	   path != "/retained-multi-empty-union" && path != "/retained-multi-empty-union-wrapped" &&
	   path != "/retained-caller-capture" && path != "/retained-caller-capture-wrapped" &&
	   path != "/retained-caller-index" && path != "/retained-caller-index-wrapped" &&
	   path != "/retained-multipointer-slice" && path != "/retained-multipointer-slice-wrapped" &&
	   path != "/retained-multipointer-negative" && path != "/retained-multipointer-negative-wrapped" &&
	   path != "/retained-multipointer-reversed" && path != "/retained-multipointer-reversed-wrapped" &&
	   path != "/retained-multipointer-index" && path != "/retained-multipointer-index-wrapped" &&
	   path != "/retained-multipointer-index-negative" && path != "/retained-multipointer-index-negative-wrapped" &&
	   path != "/retained-cold-procedure" && path != "/retained-cold-procedure-wrapped" &&
	   path != "/retained-cold-invalid" && path != "/retained-cold-invalid-wrapped" &&
	   path != "/retained-local-bodyless" && path != "/retained-local-bodyless-wrapped" &&
	   path != "/retained-nil-comparison-invalid" && path != "/retained-nil-comparison-invalid-wrapped" &&
	   path != "/retained-nil-comparison-ordered" && path != "/retained-nil-comparison-ordered-wrapped" &&
	   path != "/retained-probe-unnamed" && path != "/retained-probe-unnamed-wrapped" &&
	   path != "/retained-probe-shared" && path != "/retained-probe-shared-wrapped" &&
	   path != "/retained-probe-exponent" && path != "/retained-probe-exponent-wrapped" &&
	   path != "/retained-probe-fraction" && path != "/retained-probe-fraction-wrapped" &&
	   path != "/retained-proc-alias" && path != "/retained-proc-alias-wrapped" &&
	   path != "/retained-proc-alias-attribute" && path != "/retained-proc-no-bounds" &&
	   path != "/retained-proc-no-bounds-wrapped" && path != "/retained-proc-bounds-override" &&
	   path != "/retained-proc-bounds-tag" && path != "/retained-proc-global-no-bounds" &&
	   path != "/retained-proc-nested-bounds" && path != "/retained-builtin-alias" &&
	   path != "/retained-builtin-alias-wrapped" && path != "/retained-builtin-alias-local" &&
	   path != "/retained-builtin-alias-local-wrapped" && path != "/retained-generic-type-parameter" &&
	   path != "/retained-generic-type-parameter-wrapped" && path != "/retained-builtin-alias-attribute" &&
	   path != "/retained-builtin-alias-unknown-call" && path != "/retained-private-proc" &&
	   path != "/retained-private-proc-wrapped" && path != "/retained-private-proc-required" &&
	   path != "/retained-private-proc-cross-file" && path != "/retained-diverging" &&
	   path != "/retained-diverging-wrapped" && path != "/retained-diverging-required" &&
	   path != "/retained-private-var" && path != "/retained-private-var-wrapped" &&
	   path != "/retained-private-var-unknown" && path != "/retained-private-var-cross-file" &&
	   path != "/retained-inline" && path != "/retained-inline-wrapped" &&
	   path != "/retained-inline-conflict" && path != "/retained-inline-runtime" &&
	   path != "/retained-inline-local" && path != "/retained-inline-local-wrapped" &&
	   path != "/retained-inline-call" && path != "/retained-inline-call-wrapped" &&
	   path != "/retained-inline-call-conflict" && path != "/retained-inline-call-conflict-wrapped" &&
	   path != "/retained-assertion-multi" && path != "/retained-assertion-multi-wrapped" &&
	   path != "/retained-assertion-union" && path != "/retained-assertion-union-wrapped" &&
	   path != "/retained-empty-slice" && path != "/retained-empty-slice-wrapped" &&
	   path != "/retained-any-slice-constant" && path != "/retained-any-slice-constant-wrapped" &&
	   path != "/retained-simd-broadcast" && path != "/retained-simd-broadcast-wrapped" &&
	   path != "/retained-simd-broadcast-invalid" && path != "/retained-simd-broadcast-invalid-wrapped" &&
	   path != "/retained-group-slice" && path != "/retained-group-slice-wrapped" &&
	   path != "/retained-group-slice-expression" && path != "/retained-group-slice-expression-wrapped" &&
	   path != "/retained-group-common-hint" && path != "/retained-group-common-hint-wrapped" &&
	   path != "/retained-group-hint-arity" && path != "/retained-group-hint-arity-wrapped" &&
	   path != "/retained-group-deferred-selector" && path != "/retained-group-deferred-selector-wrapped" &&
	   path != "/retained-group-slice-ambiguous" && path != "/retained-group-slice-ambiguous-wrapped" &&
	   path != "/retained-group-slice-direct" &&
	   path != "/retained-group-slice-rank" && path != "/retained-group-slice-rank-wrapped" &&
	   path != "/retained-group-slice-rank-bound" && path != "/retained-group-slice-rank-bound-wrapped" &&
	   path != "/retained-group-enum-constraint" && path != "/retained-group-enum-constraint-wrapped" &&
	   path != "/retained-group-slice-string" && path != "/retained-group-slice-string-wrapped" &&
	   path != "/retained-group-string-direct" &&
	   path != "/retained-generic-deferred" && path != "/retained-generic-deferred-wrapped" &&
	   path != "/retained-generic-deferred-missing" && path != "/retained-generic-deferred-duplicate" &&
	   path != "/retained-generic-deferred-unknown" && path != "/retained-generic-deferred-entry" &&
	   path != "/retained-generic-deferred-call" && path != "/retained-generic-deferred-bad-value" &&
	   path != "/retained-generic-specialization-self" && path != "/retained-generic-specialization-self-wrapped" &&
	   path != "/retained-generic-specialization-outer" && path != "/retained-generic-specialization-outer-wrapped" &&
	   path != "/retained-generic-specialization-group" && path != "/retained-generic-specialization-group-wrapped" &&
	   path != "/retained-generic-specialization-duplicate" && path != "/retained-generic-specialization-duplicate-wrapped" &&
	   path != "/retained-generic-specialization-alias" && path != "/retained-generic-specialization-alias-wrapped" &&
	   path != "/retained-generic-flagged" && path != "/retained-generic-flagged-wrapped" &&
	   path != "/retained-generic-flagged-invalid" && path != "/retained-generic-flagged-invalid-wrapped" &&
	   path != "/retained-generic-flagged-shadow" && path != "/retained-generic-flagged-shadow-wrapped" &&
	   path != "/retained-generic-flagged-alias" && path != "/retained-generic-flagged-alias-wrapped" &&
	   path != "/retained-generic-flagged-type-shadow" && path != "/retained-generic-flagged-type-shadow-wrapped" &&
	   path != "/retained-generic-capacity" && path != "/retained-generic-capacity-wrapped" &&
	   path != "/retained-generic-capacity-value" && path != "/retained-generic-capacity-value-wrapped" &&
	   path != "/retained-generic-capacity-invalid" && path != "/retained-generic-capacity-invalid-wrapped" &&
	   path != "/retained-generic-capacity-specialized" && path != "/retained-generic-capacity-specialized-wrapped" &&
	   path != "/retained-generic-capacity-typeid" && path != "/retained-generic-capacity-typeid-wrapped" &&
	   path != "/retained-generic-capacity-constrained" && path != "/retained-generic-capacity-constrained-wrapped" &&
	   path != "/retained-generic-soa" && path != "/retained-generic-soa-wrapped" &&
	   path != "/retained-generic-soa-previous" && path != "/retained-generic-soa-previous-wrapped" &&
	   path != "/retained-generic-soa-concrete" && path != "/retained-generic-soa-concrete-wrapped" &&
	   path != "/retained-generic-soa-typeid" && path != "/retained-generic-soa-typeid-wrapped" &&
	   path != "/retained-generic-soa-fixed-capacity" && path != "/retained-generic-soa-fixed-capacity-wrapped" &&
	   path != "/retained-generic-aggregate-group" && path != "/retained-generic-aggregate-group-wrapped" &&
	   path != "/retained-generic-aggregate-capacity-duplicate" && path != "/retained-generic-aggregate-capacity-duplicate-wrapped" &&
	   path != "/retained-generic-aggregate-soa-duplicate" && path != "/retained-generic-aggregate-soa-duplicate-wrapped" &&
	   path != "/retained-generic-named-result" && path != "/retained-generic-named-result-wrapped" &&
	   path != "/retained-generic-named-result-duplicate" && path != "/retained-generic-named-result-duplicate-wrapped" &&
	   path != "/retained-generic-named-result-blank" && path != "/retained-generic-named-result-blank-wrapped" &&
	   path != "/retained-no-alias" && path != "/retained-no-alias-wrapped" &&
	   path != "/retained-no-alias-invalid" && path != "/retained-no-alias-invalid-wrapped" &&
	   path != "/retained-generic-map" && path != "/retained-generic-map-wrapped" &&
	   path != "/retained-generic-map-previous" && path != "/retained-generic-map-previous-wrapped" &&
	   path != "/retained-generic-map-invalid" && path != "/retained-generic-map-invalid-wrapped" &&
	   path != "/retained-generic-map-shadow" && path != "/retained-generic-map-shadow-wrapped" &&
	   path != "/retained-generic-map-group" && path != "/retained-generic-map-group-wrapped" &&
	   path != "/retained-generic-map-group-duplicate" && path != "/retained-generic-map-group-duplicate-wrapped" &&
	   path != "/retained-generic-map-group-value" && path != "/retained-generic-map-group-value-wrapped" &&
	   path != "/retained-generic-enum-result" && path != "/retained-generic-enum-result-wrapped" &&
	   path != "/retained-concrete-group" && path != "/retained-concrete-group-wrapped" &&
	   path != "/retained-concrete-group-distinct" && path != "/retained-concrete-group-distinct-wrapped" &&
	   path != "/retained-concrete-group-duplicate" && path != "/retained-concrete-group-duplicate-wrapped" &&
	   path != "/retained-generic-context-default" && path != "/retained-generic-context-default-wrapped" &&
	   path != "/retained-generic-contextless-default" && path != "/retained-generic-contextless-default-wrapped" &&
	   path != "/retained-generic-optional-alloc" && path != "/retained-generic-optional-alloc-wrapped" &&
	   path != "/retained-optional-forward" && path != "/retained-optional-forward-wrapped" &&
	   path != "/retained-generic-optional-bool" && path != "/retained-generic-optional-bool-wrapped" &&
	   path != "/retained-generic-optional-wrong" && path != "/retained-generic-optional-wrong-wrapped" &&
	   path != "/retained-generic-optional-typeid" && path != "/retained-generic-optional-typeid-wrapped" &&
	   path != "/retained-specialized-typeid" && path != "/retained-specialized-typeid-wrapped" &&
	   path != "/retained-specialized-typeid-optional" && path != "/retained-specialized-typeid-optional-wrapped" &&
	   path != "/retained-specialized-typeid-self" && path != "/retained-specialized-typeid-self-wrapped" &&
	   path != "/retained-specialized-typeid-duplicate" && path != "/retained-specialized-typeid-duplicate-wrapped" &&
	   path != "/retained-specialized-typeid-parenthesized" && path != "/retained-specialized-typeid-parenthesized-wrapped" &&
	   path != "/retained-concrete-any-int" && path != "/retained-concrete-any-int-wrapped" &&
	   path != "/retained-concrete-any-int-invalid" && path != "/retained-concrete-any-int-invalid-wrapped" &&
	   path != "/retained-specialized-typeid-group" && path != "/retained-specialized-typeid-group-wrapped" &&
	   path != "/retained-specialized-typeid-group-duplicate" && path != "/retained-specialized-typeid-group-duplicate-wrapped" &&
	   path != "/retained-specialized-typeid-group-mixed" && path != "/retained-specialized-typeid-group-mixed-wrapped" &&
	   path != "/retained-generic-no-broadcast" && path != "/retained-generic-no-broadcast-wrapped" &&
	   path != "/retained-generic-no-broadcast-value" && path != "/retained-generic-no-broadcast-value-wrapped" &&
	   path != "/retained-generic-no-broadcast-invalid" && path != "/retained-generic-no-broadcast-invalid-wrapped" &&
	   path != "/retained-generic-no-broadcast-group" && path != "/retained-generic-no-broadcast-group-wrapped" &&
	   path != "/retained-generic-variadic" && path != "/retained-generic-variadic-wrapped" &&
	   path != "/retained-generic-variadic-invalid" && path != "/retained-generic-variadic-invalid-wrapped" &&
	   path != "/retained-generic-variadic-group" && path != "/retained-generic-variadic-group-wrapped" &&
	   path != "/retained-generic-variadic-group-distinct" && path != "/retained-generic-variadic-group-distinct-wrapped" &&
	   path != "/retained-generic-bit-set" && path != "/retained-generic-bit-set-wrapped" &&
	   path != "/retained-generic-bit-set-ignored" && path != "/retained-generic-bit-set-ignored-wrapped" &&
	   path != "/retained-generic-bit-set-unbound" && path != "/retained-generic-bit-set-unbound-wrapped" &&
	   path != "/retained-generic-bit-set-invalid" && path != "/retained-generic-bit-set-invalid-wrapped" &&
	   path != "/retained-caller-expression" && path != "/retained-caller-expression-wrapped" &&
	   path != "/retained-caller-expression-empty" && path != "/retained-caller-expression-empty-wrapped" &&
	   path != "/retained-caller-expression-future" && path != "/retained-caller-expression-future-wrapped" &&
	   path != "/retained-caller-expression-argument" && path != "/retained-caller-expression-argument-wrapped" &&
	   path != "/retained-thread-local" && path != "/retained-thread-local-wrapped" &&
	   path != "/retained-thread-local-invalid" && path != "/retained-thread-local-init" &&
	   path != "/retained-when-type" && path != "/retained-when-type-wrapped" &&
	   path != "/retained-when-type-attribute" && path != "/retained-when-type-missing" &&
	   path != "/retained-context-default" && path != "/retained-context-default-wrapped" &&
	   path != "/retained-context-default-contextless" && path != "/retained-default-parameter" &&
	   path != "/retained-default-expression" && path != "/retained-context-default-nested" &&
	   path != "/retained-context-result-default" && path != "/retained-disabled-false" &&
	   path != "/retained-disabled-wrapped" && path != "/retained-disabled-true" &&
	   path != "/retained-disabled-result" && path != "/retained-disabled-runtime" &&
	   path != "/retained-when-cross" &&
	   path != "/retained-when-inactive" && path != "/retained-when-file" &&
	   path != "/retained-when-cycle" && path != "/retained-when-missing" {
		return graph_test_list(path, entries, pool)
	}
	names := [?]string{"a.odin", "b.odin"}
	used := 0
	for name, i in names {
		if i >= len(entries) || used + len(name) > len(pool) {return i, .Too_Many}
		copy(pool[used:], name)
		entries[i] = {string(pool[used:used + len(name)]), .File}
		used += len(name)
	}
	return len(names), .None
}

@(private="package")
graph_retained_test_read :: proc(path: string, output: []u8) -> (int, platform.File_Error) {
	text := ""
	switch path {
	case "/entry-signature/a.odin":
		text = "package main\nmain :: proc(value: int) {}\n"
	case "/entry-signature-wrapped/a.odin":
		text = "package main\nmain :: (proc(value: (int)) {})\n"
	case "/entry-convention/a.odin":
		text = "package main\nmain :: proc \"contextless\" () {}\n"
	case "/entry-convention-wrapped/a.odin":
		text = "package main\nmain :: (proc \"contextless\" () {})\n"
	case "/entry-signature/b.odin", "/entry-signature-wrapped/b.odin",
	     "/entry-convention/b.odin", "/entry-convention-wrapped/b.odin":
		text = "package main\n"
	case "/retained-generic-feature/a.odin":
		text = "package p\n@(enable_target_feature=\"avx2\") add :: #force_inline proc \"c\" (x: int, $N: int) -> int {return x + N}\n@(enable_target_feature=\"avx2\") use :: proc() {_ = add(1, 2)}\n"
	case "/retained-generic-feature-wrapped/a.odin":
		text = "package p\n@(enable_target_feature=(\"avx2\")) add :: (#force_inline proc \"c\" (x: (int), $N: (int)) -> (int) {return (x + N)})\n@(enable_target_feature=(\"avx2\")) use :: proc() {_ = (add)((1), (2))}\n"
	case "/retained-generic-feature/b.odin", "/retained-generic-feature-wrapped/b.odin":
		text = "package p\n"
	case "/runtime-builtin/base/runtime/runtime.odin":
		text = "package runtime\n@builtin Maybe_Test :: union($T: typeid) {T}\n"
	case "/runtime-builtin-wrapped/base/runtime/runtime.odin":
		text = "package runtime\n@(builtin) Maybe_Test :: (union($T: typeid) {(T)})\n"
	case "/runtime-builtin-extra/base/runtime/runtime.odin":
		text = "package runtime\n@(builtin, unknown) Maybe_Test :: union($T: typeid) {T}\n"
	case "/runtime-location/base/runtime/runtime.odin":
		text = "package runtime\nSource_Code_Location :: struct {line: int}\n"
	case "/runtime-inline/base/runtime/runtime.odin":
		text = "package runtime\n@(builtin, require_results) Builtin_Test :: #force_inline proc \"contextless\" () -> int {return 1}\n"
	case "/runtime-context-default/base/runtime/runtime.odin":
		text = "package runtime\nContext :: struct {allocator: int}\n"
	case "/runtime-disabled/base/runtime/runtime.odin":
		text = "package runtime\nFlag :: false\n@(builtin, disabled=Flag) Work :: proc() {}\n"
	case "/runtime-soa/base/runtime/runtime.odin":
		text = "package runtime\nAllocator :: struct {}\nSource_Code_Location :: struct {line: int}\n"
	case "/runtime-map/base/runtime/runtime.odin":
		text = "package runtime\nAllocator :: struct {}\nMap_Info :: struct {}\nMap_Cell_Info :: struct {}\nRaw_Map :: struct {}\n"
	case "/runtime-group/base/runtime/runtime.odin":
		text = "package runtime\nAllocator :: struct {}\nAllocator_Error :: enum u8 {Ok}\nContext :: struct {allocator: Allocator}\nSource_Code_Location :: struct {line: int}\n"
	case "/retained-runtime-builtin/a.odin", "/retained-runtime-builtin-extra/a.odin":
		text = "package p\nvalue: Maybe_Test(int)\n"
	case "/retained-runtime-builtin-wrapped/a.odin":
		text = "package p\nvalue: (Maybe_Test((int)))\n"
	case "/retained-user-builtin-record/a.odin":
		text = "package p\n@builtin User_Type :: union($T: typeid) {T}\n"
	case "/retained-runtime-builtin/b.odin", "/retained-runtime-builtin-wrapped/b.odin",
	     "/retained-runtime-builtin-extra/b.odin", "/retained-user-builtin-record/b.odin":
		text = "package p\n"
	case "/retained-location-default/a.odin":
		text = "package p\nimport \"base:runtime\"\nCallback :: proc \"contextless\" (loc: runtime.Source_Code_Location = #caller_location)\nvalue: Callback\ninvoke :: proc() {value()}\n"
	case "/retained-location-default-wrapped/a.odin":
		text = "package p\nimport \"base:runtime\"\nCallback :: proc \"contextless\" (loc: (runtime.Source_Code_Location) = (#caller_location))\nvalue: (Callback)\ninvoke :: proc() {(value)()}\n"
	case "/retained-location-wrong/a.odin":
		text = "package p\nuse :: proc(loc: int = #caller_location) {}\n"
	case "/retained-location-outside/a.odin":
		text = "package p\nvalue :: #caller_location\n"
	case "/retained-location-inferred/a.odin":
		text = "package p\nCallback :: proc \"contextless\" (count := 7, loc := #caller_location)\nvalue: Callback\ninvoke :: proc() {value()}\n"
	case "/retained-location-inferred-wrapped/a.odin":
		text = "package p\nCallback :: (proc \"contextless\" (count := (7), loc := (#caller_location)))\nvalue: (Callback)\ninvoke :: proc() {(value)()}\n"
	case "/retained-location-inferred-nil/a.odin":
		text = "package p\nCallback :: proc(loc := nil)\n"
	case "/retained-constant-set/a.odin":
		text = "package p\nE :: enum {A = -2, B = 1, C = 2}\nS :: bit_set[E]\nMask :: S{.A, .B, .B}\nEmpty :: S{}\nok :: #assert(.A in Mask && .B in Mask && .C not_in Mask && .A not_in Empty)\nE2 :: enum {A = 3, B = 5, C = 4}\nS2 :: bit_set[E2; u8]\nMask2 :: S2{.A, .B}\nok2 :: #assert(.A in Mask2 && .B in Mask2 && .C not_in Mask2)\n"
	case "/retained-constant-set-wrapped/a.odin":
		text = "package p\nE :: enum {A = -2, B = 1, C = 2}\nS :: (bit_set[(E)])\nMask :: (S{(.A), (.B), (.B)})\nEmpty :: (S{})\nok :: #assert((.A) in (Mask) && (.B) in (Mask) && (.C) not_in (Mask) && (.A) not_in (Empty))\nE2 :: enum {A = 3, B = 5, C = 4}\nS2 :: (bit_set[(E2); (u8)])\nMask2 :: (S2{(.A), (.B)})\nok2 :: #assert((.A) in (Mask2) && (.B) in (Mask2) && (.C) not_in (Mask2))\n"
	case "/retained-constant-set-range/a.odin":
		text = "package p\nS :: bit_set[3..=5; u8]\nMask :: S{3, 5}\n"
	case "/retained-constant-set-bounds/a.odin":
		text = "package p\nS :: bit_set[0..=2]\nMask :: S{3}\n"
	case "/retained-constant-set-or/a.odin":
		text = "package p\nE :: enum {A, B}\nS :: bit_set[E]\nMask :: S{.A | .B}\n"
	case "/retained-subtarget/a.odin":
		text = "package p\nSubtarget :: type_of(ODIN_PLATFORM_SUBTARGET)\n"
	case "/retained-subtarget-wrapped/a.odin":
		text = "package p\nSubtarget :: (type_of((ODIN_PLATFORM_SUBTARGET)))\n"
	case "/retained-opt-minimal/a.odin":
		text = "package p\nwhen ODIN_OPTIMIZATION_MODE == .Minimal { Selected :: true } else { Selected :: Missing }\n"
	case "/retained-opt-none/a.odin":
		text = "package p\nwhen (ODIN_OPTIMIZATION_MODE == .None) { Selected :: (true) } else { Selected :: Missing }\n"
	case "/retained-require-results/a.odin":
		text = "package p\n@(require_results) value :: proc \"contextless\" () -> int {return 1}\n"
	case "/retained-require-results-wrapped/a.odin":
		text = "package p\n@require_results value :: (proc \"contextless\" () -> (int) {return (1)})\n"
	case "/retained-require-void/a.odin":
		text = "package p\n@(require_results) value :: proc() {}\n"
	case "/retained-require-extra/a.odin":
		text = "package p\n@(require_results, unknown) value :: proc() -> int {return 1}\n"
	case "/retained-import-alias/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: intrinsics\nNext :: Alias\n_ :: Next\nValue :: Next.type_is_integer(int)\nok :: #assert(Value)\n"
	case "/retained-import-alias-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: ((intrinsics))\nNext :: (Alias)\n_ :: (Next)\nValue :: (Next.type_is_integer((int)))\nok :: #assert((Value))\n"
	case "/retained-import-alias-value/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: intrinsics\nwork :: proc() {_ = Alias}\n"
	case "/retained-import-alias-value-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: (intrinsics)\nwork :: proc() {_ = (Alias)}\n"
	case "/retained-import-alias-conditional/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: intrinsics\nBad :: Alias when true else Alias\n"
	case "/retained-import-alias-conditional-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nAlias :: (intrinsics)\nBad :: ((Alias when (true) else Alias))\n"
	case "/retained-integer-conversion/a.odin":
		text = "package p\nValue :: uint(X)\nX: int : 123\nok :: #assert(Value == uint(123))\n"
	case "/retained-integer-conversion-wrapped/a.odin":
		text = "package p\nValue :: (uint)((X))\nX: (int) : (123)\nok :: #assert((Value) == ((uint)((123))))\n"
	case "/retained-integer-conversion-overflow/a.odin":
		text = "package p\nX: int : 256\nValue :: u8(X)\n"
	case "/retained-integer-conversion-overflow-wrapped/a.odin":
		text = "package p\nX: (int) : (256)\nValue :: (u8)((X))\n"
	case "/retained-selected-procedure/a.odin":
		text = "package p\nwhen false { Bad :: Missing } else { work :: proc() {} }\n"
	case "/retained-selected-procedure-wrapped/a.odin":
		text = "package p\nwhen (true) { when (true) { work :: (proc() {}) } }\n"
	case "/retained-selected-procedure-body/a.odin":
		text = "package p\nwhen true { work :: proc() {_ = missing} }\n"
	case "/retained-selected-procedure-body-wrapped/a.odin":
		text = "package p\nwhen (true) { work :: (proc() {_ = (missing)}) }\n"
	case "/retained-lifecycle/a.odin":
		text = "package p\n@(init, private) start :: proc \"contextless\" () {}\n@(fini, private) stop :: proc \"contextless\" () {}\n"
	case "/retained-lifecycle-wrapped/a.odin":
		text = "package p\nwhen (true) { @(init, private) start :: (proc \"contextless\" () {}); @(fini, private) stop :: (proc \"contextless\" () {}) }\n"
	case "/retained-lifecycle-parameter/a.odin":
		text = "package p\n@(fini, private) stop :: proc \"contextless\" (value: int) {}\n"
	case "/retained-lifecycle-parameter-wrapped/a.odin":
		text = "package p\nwhen (true) { @(fini, private) stop :: (proc \"contextless\" (value: (int)) {}) }\n"
	case "/retained-deferred-procedure/a.odin":
		text = "package p\nfinish :: proc(x: int) {}\n@(deferred_out=finish) start :: proc() -> int {return 1}\n"
	case "/retained-deferred-procedure-wrapped/a.odin":
		text = "package p\nwhen (true) { finish :: (proc(x: (int)) {}) }\n@(deferred_out=(finish)) start :: (proc() -> (int) {return (1)})\n"
	case "/retained-deferred-procedure-call/a.odin":
		text = "package p\nfinish :: proc() {}\n@(deferred_none=finish) start :: proc() {}\nuse :: proc() {start()}\n"
	case "/retained-deferred-procedure-call-wrapped/a.odin":
		text = "package p\nfinish :: (proc() {})\n@(deferred_none=(finish)) start :: (proc() {})\nuse :: (proc() {(start)()})\n"
	case "/retained-deferred-procedure-mismatch/a.odin":
		text = "package p\nfinish :: proc(x: bool) {}\n@(deferred_out=finish) start :: proc() -> int {return 1}\n"
	case "/retained-deferred-procedure-mismatch-wrapped/a.odin":
		text = "package p\nfinish :: (proc(x: (bool)) {})\n@(deferred_out=(finish)) start :: (proc() -> (int) {return (1)})\n"
	case "/retained-record-pattern-box/a.odin":
		text = "package p\nBox :: struct(T: typeid) {value:T}\nf :: proc(x: ^Box($T)) -> T {return x.value}\n"
	case "/retained-record-pattern-box-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid) {value:(T)})\nf :: (proc(x: (^((Box)(($T))))) -> (T) {return (x.value)})\n"
	case "/retained-record-pattern-pair/a.odin":
		text = "package p\nPair :: struct(K, V: typeid) {key:K, value:V}\nf :: proc(x: []Pair($K, $V)) {}\n"
	case "/retained-record-pattern-pair-wrapped/a.odin":
		text = "package p\nPair :: (struct(K, V: typeid) {key:(K), value:(V)})\nf :: (proc(x: ([]((Pair)(($K), ($V))))) {})\n"
	case "/retained-record-pattern-value/a.odin":
		text = "package p\nArr :: struct(N: int) {data:[N]int}\nf :: proc(x: ^Arr($N)) -> [N]int {return x.data}\n"
	case "/retained-record-pattern-value-wrapped/a.odin":
		text = "package p\nArr :: (struct(N: (int)) {data:[(N)](int)})\nf :: (proc(x: (^((Arr)(($N))))) -> ([(N)](int)) {return (x.data)})\n"
	case "/retained-record-pattern-few/a.odin":
		text = "package p\nBox :: struct(T: typeid, N: int) {value:T}\nf :: proc(x: ^Box($T)) {}\n"
	case "/retained-record-pattern-few-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid, N: (int)) {value:(T)})\nf :: (proc(x: (^Box(($T)))) {})\n"
	case "/retained-record-pattern-many/a.odin":
		text = "package p\nBox :: struct(T: typeid) {value:T}\nf :: proc(x: ^Box($T, int)) {}\n"
	case "/retained-record-pattern-many-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid) {value:(T)})\nf :: (proc(x: (^Box(($T), (int)))) {})\n"
	case "/retained-record-pattern-value-for-type/a.odin":
		text = "package p\nPair :: struct(K, V: typeid) {key:K, value:V}\nf :: proc(x: []Pair($T, 4)) {}\n"
	case "/retained-record-pattern-value-for-type-wrapped/a.odin":
		text = "package p\nPair :: (struct(K, V: typeid) {key:(K), value:(V)})\nf :: (proc(x: ([]Pair(($T), (4)))) {})\n"
	case "/retained-record-pattern-type-for-value/a.odin":
		text = "package p\nArr :: struct(N: int) {data:[N]int}\nf :: proc(a: $T, x: ^Arr(int)) {}\n"
	case "/retained-record-pattern-type-for-value-wrapped/a.odin":
		text = "package p\nArr :: (struct(N: (int)) {data:[(N)](int)})\nf :: (proc(a: ($T), x: (^Arr((int)))) {})\n"
	case "/retained-record-pattern-box-call/a.odin":
		text = "package p\nBox :: struct(T: typeid) {value:T}\nf :: proc \"contextless\" (x: ^Box($T)) {}\nrun :: proc(x: ^Box(int)) #no_bounds_check {f(x)}\n"
	case "/retained-record-pattern-box-call-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid) {value:(T)})\nf :: (proc \"contextless\" (x: (^((Box)(($T))))) {})\nrun :: (proc(x: (^Box((int)))) #no_bounds_check {(f)((x))})\n"
	case "/retained-record-pattern-pair-call/a.odin":
		text = "package p\nPair :: struct(K, V: typeid) {key:K, value:V}\nf :: proc \"contextless\" (x: []Pair($K, $V)) {}\nrun :: proc(x: []Pair(int, bool)) #no_bounds_check {f(x)}\n"
	case "/retained-record-pattern-pair-call-wrapped/a.odin":
		text = "package p\nPair :: (struct(K, V: typeid) {key:(K), value:(V)})\nf :: (proc \"contextless\" (x: ([]((Pair)(($K), ($V))))) {})\nrun :: (proc(x: ([]Pair((int), (bool)))) #no_bounds_check {(f)((x))})\n"
	case "/retained-record-pattern-value-call/a.odin":
		text = "package p\nArr :: struct(N: int) {data:[N]int}\nf :: proc \"contextless\" (x: ^Arr($N)) {}\nrun :: proc(x: ^Arr(2)) #no_bounds_check {f(x)}\n"
	case "/retained-record-pattern-value-call-wrapped/a.odin":
		text = "package p\nArr :: (struct(N: (int)) {data:[(N)](int)})\nf :: (proc \"contextless\" (x: (^((Arr)(($N))))) {})\nrun :: (proc(x: (^Arr((2)))) #no_bounds_check {(f)((x))})\n"
	case "/retained-record-pattern-duplicate/a.odin":
		text = "package p\nBox :: struct(T: typeid) {value:T}\nf :: proc(a:^Box($T), b:^Box($T)) {}\n"
	case "/retained-record-pattern-duplicate-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid) {value:(T)})\nf :: (proc(a:(^Box(($T))), b:(^Box(($T)))) {})\n"
	case "/retained-record-pattern-prior/a.odin":
		text = "package p\nBox :: struct(T: typeid) {value:T}\nArr :: struct(N: int) {data:[N]int}\ntypes :: proc(a:$T, b:^Box(T)) {}\nvalues :: proc($N:int, a:^Arr(N)) {}\n"
	case "/retained-record-pattern-prior-wrapped/a.odin":
		text = "package p\nBox :: (struct(T: typeid) {value:(T)})\nArr :: (struct(N: (int)) {data:[(N)](int)})\ntypes :: (proc(a:($T), b:(^Box((T)))) {})\nvalues :: (proc($N:(int), a:(^Arr((N)))) {})\n"
	case "/retained-record-pattern-named/a.odin":
		text = "package p\nPair :: struct(K,V:typeid) {key:K, value:V}\nf :: proc(x:[]Pair(V=$V, K=$K)) {}\n"
	case "/retained-record-pattern-named-wrapped/a.odin":
		text = "package p\nPair :: (struct(K,V:typeid) {key:(K), value:(V)})\nf :: (proc(x:([]Pair(V=($V), K=($K)))) {})\n"
	case "/retained-procedure-link/a.odin":
		text = "package p\n@(link_name=\"api\", linkage=\"strong\", require) serve :: proc \"c\" () {}\n"
	case "/retained-procedure-link-wrapped/a.odin":
		text = "package p\nName :: \"api\"\n@(link_name=(Name), linkage=(\"strong\"), require=(true)) serve :: (proc \"c\" () {})\n"
	case "/retained-procedure-require-false/a.odin":
		text = "package p\n@(require=false) serve :: #force_inline proc() {}\n"
	case "/retained-procedure-require-false-wrapped/a.odin":
		text = "package p\nFlag :: false\n@(require=(Flag)) serve :: (#force_inline proc() {})\n"
	case "/retained-procedure-link-reserved/a.odin":
		text = "package p\n@(link_name=\"main\", linkage=\"strong\", require) serve :: proc() {}\n"
	case "/retained-procedure-link-reserved-wrapped/a.odin":
		text = "package p\nName :: \"main\"\n@(link_name=(Name), linkage=(\"strong\"), require=(true)) serve :: (proc() {})\n"
	case "/retained-procedure-link-duplicate/a.odin":
		text = "package p\n@(link_name=\"dup\", linkage=\"strong\", require) a :: proc() {}\n@(link_name=\"dup\", linkage=\"strong\", require) b :: proc() {}\n"
	case "/retained-procedure-link-duplicate-wrapped/a.odin":
		text = "package p\nName :: \"dup\"\n@(link_name=(Name), linkage=(\"strong\"), require=(true)) a :: (proc() {})\n@(link_name=(Name), linkage=(\"strong\"), require=(true)) b :: (proc() {})\n"
	case "/retained-procedure-require-invalid/a.odin":
		text = "package p\n@(require=1) serve :: proc() {}\n"
	case "/retained-procedure-require-invalid-wrapped/a.odin":
		text = "package p\n@(require=(1)) serve :: (proc() {})\n"
	case "/retained-procedure-export/a.odin":
		text = "package p\n@(export) publish :: proc() {}\n"
	case "/retained-procedure-export-wrapped/a.odin":
		text = "package p\n@(export=(true)) publish :: (proc() {})\n"
	case "/retained-procedure-link-affixes/a.odin":
		text = "package p\n@(link_prefix=\"pre_\", link_suffix=\"_v\", linkage=\"weak\", require) serve :: proc() {}\n"
	case "/retained-procedure-link-affixes-wrapped/a.odin":
		text = "package p\nPrefix :: \"pre_\"\n@(link_prefix=(Prefix), link_suffix=(\"_v\"), linkage=(\"weak\"), require=(true)) serve :: (proc() {})\n"
	case "/retained-procedure-link-conflict/a.odin":
		text = "package p\n@(link_name=\"api\", link_prefix=\"pre_\") serve :: proc() {}\n"
	case "/retained-procedure-link-conflict-wrapped/a.odin":
		text = "package p\nName :: \"api\"\n@(link_name=(Name), link_prefix=(\"pre_\")) serve :: (proc() {})\n"
	case "/retained-procedure-require-inline/a.odin":
		text = "package p\n@(require) keep :: #force_inline proc() {}\n"
	case "/retained-procedure-require-inline-wrapped/a.odin":
		text = "package p\nFlag :: true\n@(require=(Flag)) keep :: (#force_inline proc() {})\n"
	case "/retained-no-instrumentation/a.odin":
		text = "package p\n@(no_instrumentation) f :: proc() {}\n"
	case "/retained-no-instrumentation-wrapped/a.odin":
		text = "package p\nFlag :: true\n@(no_instrumentation=(Flag)) f :: (proc() {})\n"
	case "/retained-instrumentation-enabled/a.odin":
		text = "package p\n@(no_instrumentation=false) f :: proc() {}\n"
	case "/retained-instrumentation-enabled-wrapped/a.odin":
		text = "package p\nFlag :: false\n@(no_instrumentation=(Flag)) f :: (proc() {})\n"
	case "/retained-instrumentation-invalid/a.odin":
		text = "package p\n@(no_instrumentation=1) f :: proc() {}\n"
	case "/retained-instrumentation-invalid-wrapped/a.odin":
		text = "package p\n@(no_instrumentation=(1)) f :: (proc() {})\n"
	case "/retained-instrumentation-required/a.odin":
		text = "package p\n@(no_instrumentation, require) f :: proc() {}\n"
	case "/retained-instrumentation-required-wrapped/a.odin":
		text = "package p\n@(no_instrumentation=(true), require=(true)) f :: (proc() {})\n"
	case "/retained-instrumentation-call/a.odin":
		text = "package p\n@(no_instrumentation=false) f :: proc \"contextless\" () -> int {return 1}\nvalue := f()\n"
	case "/retained-instrumentation-call-wrapped/a.odin":
		text = "package p\n@(no_instrumentation=(false)) f :: (proc \"contextless\" () -> (int) {return (1)})\nvalue := (f)()\n"
	case "/retained-separate-modules/a.odin":
		text = "package p\nwhen ODIN_USE_SEPARATE_MODULES {ok :: true} else {bad :: Missing}\n"
	case "/retained-separate-modules-wrapped/a.odin":
		text = "package p\nwhen (ODIN_USE_SEPARATE_MODULES) {ok :: (true)} else {bad :: Missing}\n"
	case "/retained-separate-modules-wasm/a.odin":
		text = "package p\nwhen !ODIN_USE_SEPARATE_MODULES {ok :: true} else {bad :: Missing}\n"
	case "/retained-separate-modules-wasm-wrapped/a.odin":
		text = "package p\nwhen !(ODIN_USE_SEPARATE_MODULES) {ok :: (true)} else {bad :: Missing}\n"
	case "/retained-f16/a.odin":
		text = "package p\nwhen __ODIN_LLVM_F16_SUPPORTED {ok :: true} else {bad :: Missing}\n"
	case "/retained-f16-wrapped/a.odin":
		text = "package p\nwhen (__ODIN_LLVM_F16_SUPPORTED) {ok :: (true)} else {bad :: Missing}\n"
	case "/retained-f16-wasm/a.odin":
		text = "package p\nwhen !__ODIN_LLVM_F16_SUPPORTED {ok :: true} else {bad :: Missing}\n"
	case "/retained-f16-wasm-wrapped/a.odin":
		text = "package p\nwhen !(__ODIN_LLVM_F16_SUPPORTED) {ok :: (true)} else {bad :: Missing}\n"
	case "/retained-private-type-alias/a.odin":
		text = "package p\n@(private) Alias :: i32 when true else u32\nvalue: Alias\n"
	case "/retained-private-type-alias-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Alias :: ((i32) when (true) else (u32))\nvalue: (Alias)\n"
	case "/retained-private-type-alias-selected/a.odin":
		text = "package p\nwhen true { @(private) Alias :: i32 when true else u32 }\nvalue: Alias\n"
	case "/retained-private-type-alias-selected-wrapped/a.odin":
		text = "package p\nwhen (true) { @(private=\"file\") Alias :: ((i32) when (true) else (u32)) }\nvalue: (Alias)\n"
	case "/retained-private-type-alias-unknown/a.odin":
		text = "package p\n@(private, unknown) Alias :: i32 when true else u32\nvalue: Alias\n"
	case "/retained-private-type-alias-unknown-wrapped/a.odin":
		text = "package p\n@(private, unknown) Alias :: ((i32) when (true) else (u32))\nvalue: (Alias)\n"
	case "/retained-private-type-alias-cross/a.odin":
		text = "package p\n@(private=\"file\") Alias :: i32 when true else u32\n"
	case "/retained-private-type-alias-cross-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Alias :: ((i32) when (true) else (u32))\n"
	case "/retained-private-type-alias-cross/b.odin":
		text = "package p\nvalue: Alias\n"
	case "/retained-private-type-alias-cross-wrapped/b.odin":
		text = "package p\nvalue: (Alias)\n"
	case "/retained-procedure-optimization/a.odin":
		text = "package p\n@(optimization_mode=\"favor_size\") f :: #force_no_inline proc() {}\n@(optimization_mode=\"favor_size\") g :: #force_inline proc() {}\n"
	case "/retained-procedure-optimization-wrapped/a.odin":
		text = "package p\nMode :: \"favor_size\"\n@(optimization_mode=(Mode)) f :: (#force_no_inline proc() {})\n@(optimization_mode=(Mode)) g :: (#force_inline proc() {})\n"
	case "/retained-procedure-optimization-none/a.odin":
		text = "package p\n@(optimization_mode=\"none\") f :: proc() {}\n"
	case "/retained-procedure-optimization-none-wrapped/a.odin":
		text = "package p\nMode :: \"none\"\n@(optimization_mode=(Mode)) f :: (proc() {})\n"
	case "/retained-procedure-optimization-inline/a.odin":
		text = "package p\n@(optimization_mode=\"none\") f :: #force_inline proc() {}\n"
	case "/retained-procedure-optimization-inline-wrapped/a.odin":
		text = "package p\nMode :: \"none\"\n@(optimization_mode=(Mode)) f :: (#force_inline proc() {})\n"
	case "/retained-procedure-optimization-invalid/a.odin":
		text = "package p\n@(optimization_mode=\"speed\") f :: proc() {}\n"
	case "/retained-procedure-optimization-invalid-wrapped/a.odin":
		text = "package p\nMode :: \"speed\"\n@(optimization_mode=(Mode)) f :: (proc() {})\n"
	case "/retained-private-constructed-simd/a.odin":
		text = "package p\n@(private=\"file\") Vec :: #simd[4]u32\nvalue: Vec\n"
	case "/retained-private-constructed-simd-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Vec :: (#simd[4](u32))\nvalue: (Vec)\n"
	case "/retained-private-constructed-record/a.odin":
		text = "package p\n@(private) Pair :: struct{x:int}\nvalue: Pair\n"
	case "/retained-private-constructed-record-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Pair :: (struct{x:(int)})\nvalue: (Pair)\n"
	case "/retained-private-constructed-enum/a.odin":
		text = "package p\n@(private) E :: enum {A,B}\nvalue: E\n"
	case "/retained-private-constructed-enum-wrapped/a.odin":
		text = "package p\n@(private=\"file\") E :: (enum {A,B})\nvalue: (E)\n"
	case "/retained-private-constructed-selected/a.odin":
		text = "package p\nwhen true { @(private) Vec :: #simd[4]u32 }\nvalue: Vec\n"
	case "/retained-private-constructed-selected-wrapped/a.odin":
		text = "package p\nwhen (true) { @(private=\"file\") Vec :: (#simd[4](u32)) }\nvalue: (Vec)\n"
	case "/retained-private-constructed-unknown/a.odin":
		text = "package p\n@(private, unknown) Vec :: #simd[4]u32\nvalue: Vec\n"
	case "/retained-private-constructed-unknown-wrapped/a.odin":
		text = "package p\n@(private, unknown) Vec :: (#simd[4](u32))\nvalue: (Vec)\n"
	case "/retained-private-constructed-cross/a.odin":
		text = "package p\n@(private=\"file\") Vec :: #simd[4]u32\n"
	case "/retained-private-constructed-cross-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Vec :: (#simd[4](u32))\n"
	case "/retained-private-constructed-cross/b.odin":
		text = "package p\nvalue: Vec\n"
	case "/retained-private-constructed-cross-wrapped/b.odin":
		text = "package p\nvalue: (Vec)\n"
	case "/retained-constant-compound-sequence/a.odin":
		text = "package p\nVec :: #simd[4]u32\n@(private=\"file\") value: Vec : {1,2,3,4}\ncopy :: value\nArray :: [2]int\narray: Array : {3,4}\n"
	case "/retained-constant-compound-sequence-wrapped/a.odin":
		text = "package p\nVec :: (#simd[4](u32))\n@(private=\"file\") value: (Vec) : ({(1),(2),(3),(4)})\ncopy :: (value)\nArray :: ([2](int))\narray: (Array) : ({(3),(4)})\n"
	case "/retained-constant-compound-short/a.odin":
		text = "package p\nVec :: #simd[4]i32\none: Vec : {7}\nempty: Vec : {}\n"
	case "/retained-constant-compound-short-wrapped/a.odin":
		text = "package p\nVec :: (#simd[4](i32))\none: (Vec) : ({(7)})\nempty: (Vec) : ({})\n"
	case "/retained-constant-compound-over/a.odin":
		text = "package p\nvector: #simd[4]int : {1,2,3,4,5}\n"
	case "/retained-constant-compound-over-wrapped/a.odin":
		text = "package p\nvector: (#simd[4](int)) : ({(1),(2),(3),(4),(5)})\n"
	case "/retained-target-feature-private/a.odin":
		text = "package p\n@(private, enable_target_feature=\"avx,avx2\") f :: proc() {}\n"
	case "/retained-target-feature-private-wrapped/a.odin":
		text = "package p\nFeatures :: \"avx,avx2\"\n@(private, enable_target_feature=(Features)) f :: (proc() {})\n"
	case "/retained-target-feature-call/a.odin":
		text = "package p\n@(enable_target_feature=\"neon\") f :: proc \"contextless\" () {}\ng :: proc \"contextless\" () {f()}\n"
	case "/retained-target-feature-call-wrapped/a.odin":
		text = "package p\nFeature :: \"neon\"\n@(enable_target_feature=(Feature)) f :: (proc \"contextless\" () {})\ng :: proc \"contextless\" () {(f)()}\n"
	case "/retained-target-feature-disabled/a.odin":
		text = "package p\n@(require_target_feature=\"avx2\") f :: proc() {}\n"
	case "/retained-target-feature-disabled-wrapped/a.odin":
		text = "package p\nFeature :: \"avx2\"\n@(require_target_feature=(Feature)) f :: (proc() {})\n"
	case "/retained-target-feature-generic/a.odin":
		text = "package p\n@(private=\"file\", require_results, enable_target_feature=\"avx2\")\nf :: #force_inline proc \"c\" (a: int, $Offset: int) -> int {return a + Offset}\n"
	case "/retained-target-feature-generic-wrapped/a.odin":
		text = "package p\nFeatures :: \"avx2\"\n@(private=\"file\", require_results, enable_target_feature=(Features))\nf :: (#force_inline proc \"c\" (a: (int), $Offset: (int)) -> (int) {return (a + Offset)})\n"
	case "/retained-target-feature-generic-call/a.odin":
		text = "package p\n@(enable_target_feature=\"avx2\")\nf :: proc \"contextless\" (a: int, $Offset: int) -> int {return a + Offset}\ng :: proc \"contextless\" () {_ = f(1,2)}\n"
	case "/retained-target-feature-generic-call-wrapped/a.odin":
		text = "package p\nFeature :: \"avx2\"\n@(enable_target_feature=(Feature))\nf :: (proc \"contextless\" (a: (int), $Offset: (int)) -> (int) {return (a + Offset)})\ng :: proc \"contextless\" () {_ = (f)((1),(2))}\n"
	case "/retained-target-feature-generic-invalid/a.odin":
		text = "package p\n@(enable_target_feature=\"invalid_feature\") f :: proc \"contextless\" ($N:int) {}\n"
	case "/retained-target-feature-generic-invalid-wrapped/a.odin":
		text = "package p\nFeature :: \"invalid_feature\"\n@(enable_target_feature=(Feature)) f :: (proc \"contextless\" ($N:(int)) {})\n"
	case "/retained-generic-simd-signature/a.odin":
		text = "package p\n@(private=\"file\") Vec :: #simd[4]u32\nf :: proc \"contextless\" (value: Vec, $N:int) -> Vec {return value}\n"
	case "/retained-generic-simd-signature-wrapped/a.odin":
		text = "package p\n@(private=\"file\") Vec :: (#simd[4](u32))\nf :: (proc \"contextless\" (value: (Vec), $N:(int)) -> (Vec) {return (value)})\n"
	case "/retained-no-sanitize-generic/a.odin":
		text = "package p\n@(no_sanitize_address) f :: proc \"contextless\" (value: $T/[]$E) {}\n"
	case "/retained-no-sanitize-generic-wrapped/a.odin":
		text = "package p\n@(no_sanitize_address) f :: (proc \"contextless\" (value: ($T/[]$E)) {})\n"
	case "/retained-no-sanitize-procedure/a.odin":
		text = "package p\n@(private, no_sanitize_address, no_sanitize_memory, no_sanitize_thread) f :: proc \"contextless\" () {}\n"
	case "/retained-no-sanitize-procedure-wrapped/a.odin":
		text = "package p\n@(private, no_sanitize_address, no_sanitize_memory, no_sanitize_thread) f :: (proc \"contextless\" () {})\n"
	case "/retained-no-sanitize-value/a.odin":
		text = "package p\n@(no_sanitize_address=true) f :: proc() {}\n"
	case "/retained-no-sanitize-value-wrapped/a.odin":
		text = "package p\n@(no_sanitize_address=(true)) f :: (proc() {})\n"
	case "/retained-no-sanitize-missing/a.odin":
		text = "package p\n@(no_sanitize_address=Missing) f :: proc() {}\n"
	case "/retained-no-sanitize-missing-wrapped/a.odin":
		text = "package p\n@(no_sanitize_address=(Missing)) f :: (proc() {})\n"
	case "/retained-directive-statement/a.odin":
		text = "package p\nLimit :: 1 << 6\n#assert(Limit >= 64)\nf :: proc() {#assert(true)}\n"
	case "/retained-directive-statement-wrapped/a.odin":
		text = "package p\nLimit :: ((1) << (6))\n#assert((Limit) >= (64))\nf :: (proc() {(#assert((true)))})\n"
	case "/retained-directive-transformed/a.odin":
		text = "package p\nf :: proc() {!#assert(true)}\n"
	case "/retained-directive-transformed-wrapped/a.odin":
		text = "package p\nf :: proc() {(#assert(true) when true else #assert(true))}\n"
	case "/retained-body-convention/a.odin":
		text = "package p\nf :: proc \"contextless\" () {#assert(true)}\ng :: proc \"c\" () {#assert(true)}\n"
	case "/retained-body-convention-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () {(#assert((true)))})\ng :: (proc \"c\" () {(#assert((true)))})\n"
	case "/retained-file-no-instrumentation/a.odin":
		text = "#+no-instrumentation\npackage p\nf :: proc \"contextless\" () {#assert(true)}\n"
	case "/retained-file-no-instrumentation-wrapped/a.odin":
		text = "#+no-instrumentation\npackage p\nf :: (proc \"contextless\" () {(#assert((true)))})\n"
	case "/retained-file-instrumentation-override/a.odin":
		text = "#+no-instrumentation\npackage p\n@(no_instrumentation=false) f :: proc() {}\n"
	case "/retained-file-instrumentation-override-wrapped/a.odin":
		text = "#+no-instrumentation\npackage p\n@(no_instrumentation=(false)) f :: (proc() {})\n"
	case "/retained-context-init/a.odin":
		text = "package p\ng :: proc() {_ = context}\nf :: proc \"contextless\" () {context = context; {_ = context}; g()}\n"
	case "/retained-context-infer/a.odin":
		text = "package p\nf :: proc() {value := context; a, b := context, context; _ = value; _ = a; _ = b}\n"
	case "/retained-context-infer-wrapped/a.odin":
		text = "package p\nf :: (proc() {value := (context); a, b := (context), (context); _ = (value); _ = (a); _ = (b)})\n"
	case "/retained-if-init/a.odin":
		text = "package p\npair :: proc \"contextless\" () -> (int, bool) {return 1, true}\nf :: proc \"contextless\" () -> int {if x, ok := pair(); ok {return x} else {return 0}}\ng :: proc \"contextless\" () {x := 0; if x = 1; x == 1 {} else {}}\n"
	case "/retained-if-init-wrapped/a.odin":
		text = "package p\npair :: (proc \"contextless\" () -> (int, bool) {return (1), (true)})\nf :: (proc \"contextless\" () -> int {if x, ok := (pair)(); (ok) {return (x)} else {return (0)}})\ng :: (proc \"contextless\" () {x := (0); if x = (1); (x) == (1) {} else {}})\n"
	case "/retained-required-exit/a.odin":
		text = "package p\n@(require_results) pair :: proc \"contextless\" () -> (int, bool) {return 1, true}\nf :: proc \"contextless\" () -> bool {value := pair() or_return; _ = value; return true}\ng :: proc \"contextless\" () {for {value := pair() or_break; _ = value; break}; for {value := pair() or_continue; _ = value; break}}\n"
	case "/retained-required-exit-wrapped/a.odin":
		text = "package p\n@(require_results) pair :: (proc \"contextless\" () -> (int, bool) {return (1), (true)})\nf :: (proc \"contextless\" () -> bool {value := ((pair)()) or_return; _ = (value); return (true)})\ng :: (proc \"contextless\" () {for {value := ((pair)()) or_break; _ = (value); break}; for {value := ((pair)()) or_continue; _ = (value); break}})\n"
	case "/retained-context-init-wrapped/a.odin":
		text = "package p\ng :: (proc() {_ = (context)})\nf :: (proc \"contextless\" () {(context) = (context); {_ = (context)}; (g)()})\n"
	case "/retained-context-before/a.odin":
		text = "package p\nf :: proc \"contextless\" () {_ = context}\n"
	case "/retained-context-before-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () {_ = (context)})\n"
	case "/retained-context-nested/a.odin":
		text = "package p\nf :: proc \"contextless\" () {{context = context}; _ = context}\n"
	case "/retained-context-nested-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () {{(context) = (context)}; _ = (context)})\n"
	case "/retained-foreign-pending-body/a.odin":
		text = "package p\nforeign import c \"system:c\"\nfirst :: proc() {}\nsecond :: proc() {_ = missing}\n"
	case "/retained-foreign-pending-body-wrapped/a.odin":
		text = "package p\nforeign import c \"system:c\"\nfirst :: (proc() {})\nsecond :: (proc() {_ = (missing)})\n"
	case "/retained-body-signature/a.odin":
		text = "package p\nPointer :: ^int\nf :: proc \"contextless\" (value: Pointer) -> Pointer {return value}\n"
	case "/retained-body-signature-wrapped/a.odin":
		text = "package p\nPointer :: (^(int))\nf :: (proc \"contextless\" (value: (Pointer)) -> (Pointer) {return (value)})\n"
	case "/retained-body-signature-missing/a.odin":
		text = "package p\nf :: proc \"contextless\" (value: Missing) {_ = value}\n"
	case "/retained-body-signature-missing-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (value: (Missing)) {_ = (value)})\n"
	case "/retained-nil-comparison/a.odin":
		text = "package p\nE :: enum {A,B}\nf :: proc \"contextless\" (value:^int) -> bool {return value == nil}\ng :: proc \"contextless\" (value:[]int) -> bool {return nil != value}\nh :: proc \"contextless\" (value:E) -> bool {return value == nil}\n"
	case "/retained-nil-return/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> ^int {return nil}\ng :: proc \"contextless\" () -> []int {return nil}\nh :: proc \"contextless\" () -> rawptr {return nil}\ni :: proc \"contextless\" () -> any {return nil}\n"
	case "/retained-nil-return-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (^(int)) {return (nil)})\ng :: (proc \"contextless\" () -> ([](int)) {return (nil)})\nh :: (proc \"contextless\" () -> (rawptr) {return (nil)})\ni :: (proc \"contextless\" () -> (any) {return (nil)})\n"
	case "/retained-nil-return-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> int {return nil}\n"
	case "/retained-nil-return-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (int) {return (nil)})\n"
	case "/retained-local-inferred/a.odin":
		text = "package p\nS :: struct {value:int}\nf :: proc \"contextless\" (p:^int, s:[]int, v:S) {x:=p; _=x; y:=s; _=y; z:=v; _=z}\n"
	case "/retained-local-inferred-wrapped/a.odin":
		text = "package p\nS :: (struct {value:(int)})\nf :: (proc \"contextless\" (p:(^(int)), s:([](int)), v:(S)) {x:=(p); _=(x); y:=(s); _=(y); z:=(v); _=(z)})\n"
	case "/retained-local-empty-union/a.odin":
		text = "package p\nU :: union {}\nf :: proc \"contextless\" (value:U) {x:=value; _=x}\n"
	case "/retained-local-empty-union-wrapped/a.odin":
		text = "package p\nU :: (union {})\nf :: (proc \"contextless\" (value:(U)) {x:=(value); _=(x)})\n"
	case "/retained-runtime-cast/a.odin":
		text = "package p\nA :: distinct i32\nf :: proc \"contextless\" (v:[]int, x:A, b:bool) {n:=u64(len(v)); _=n; _=u8(x); _=bool(x); _=int(b); _=cast(i8)x}\n"
	case "/retained-runtime-cast-wrapped/a.odin":
		text = "package p\nA :: (distinct (i32))\nf :: (proc \"contextless\" (v:([](int)), x:(A), b:(bool)) {n:=(u64)((len)((v))); _=(n); _=(u8)((x)); _=(bool)((x)); _=(int)((b)); _=(cast((i8))(x))})\n"
	case "/retained-cast-comparison/a.odin":
		text = "package p\nf :: proc \"contextless\" (value: uintptr) -> uintptr {return value | uintptr(value == 0)}\n"
	case "/retained-cast-comparison-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (value:(uintptr)) -> (uintptr) {return ((value) | (uintptr)(((value) == (0))))})\n"
	case "/retained-runtime-transmute/a.odin":
		text = "package p\nf :: proc \"contextless\" (id:typeid, v:f32, p:^int) {_=transmute(u64)id; _=transmute(u32)v; _=transmute(rawptr)p}\n"
	case "/retained-runtime-transmute-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (id:(typeid), v:(f32), p:(^(int))) {_=(transmute((u64))(id)); _=(transmute((u32))(v)); _=(transmute((rawptr))(p))})\n"
	case "/retained-runtime-transmute-tagged/a.odin":
		text = "#+no-instrumentation\npackage p\nf :: proc \"contextless\" (id:typeid) {_=transmute(u64)id}\n"
	case "/retained-runtime-transmute-tagged-wrapped/a.odin":
		text = "#+no-instrumentation\npackage p\nf :: (proc \"contextless\" (id:(typeid)) {_=(transmute((u64))(id))})\n"
	case "/retained-runtime-transmute-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" (id:typeid) {_=transmute(u32)id}\n"
	case "/retained-runtime-transmute-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (id:(typeid)) {_=(transmute((u32))(id))})\n"
	case "/retained-runtime-equality/a.odin":
		text = "package p\nP :: proc \"contextless\" ()\nS :: bit_set[0..<4]\nf :: proc \"contextless\" (a, b:typeid, p, q:^int, x, y:S, r, s:P) -> bool {return a == b && p != q && x == y && r != s}\n"
	case "/retained-runtime-equality-wrapped/a.odin":
		text = "package p\nP :: (proc \"contextless\" ())\nS :: (bit_set[(0)..<(4)])\nf :: (proc \"contextless\" (a, b:(typeid), p, q:(^(int)), x, y:(S), r, s:(P)) -> (bool) {return ((a) == (b)) && ((p) != (q)) && ((x) == (y)) && ((r) != (s))})\n"
	case "/retained-runtime-equality-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" (a:typeid, b:int) -> bool {return a == b}\n"
	case "/retained-runtime-equality-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (a:(typeid), b:(int)) -> (bool) {return ((a) == (b))})\n"
	case "/retained-runtime-composite/a.odin":
		text = "package p\nP :: distinct proc \"contextless\" ()\nE :: enum {A,B}\nS :: bit_set[E]\nR :: struct {f:P, p:rawptr, e:E, s:S}\nwork :: proc \"contextless\" () {}\nf :: proc \"contextless\" (cb:P) -> R {return R{cb, nil, .A, nil}}\ng :: proc \"contextless\" () -> R {return R{work, nil, .A, nil}}\n"
	case "/retained-runtime-composite-wrapped/a.odin":
		text = "package p\nP :: (distinct (proc \"contextless\" ()))\nE :: (enum {A,B})\nS :: (bit_set[(E)])\nR :: (struct {f:(P), p:(rawptr), e:(E), s:(S)})\nwork :: (proc \"contextless\" () {})\nf :: (proc \"contextless\" (cb:(P)) -> (R) {return (R{(cb), (nil), (.A), (nil)})})\ng :: (proc \"contextless\" () -> (R) {return (R{(work), (nil), (.A), (nil)})})\n"
	case "/retained-runtime-composite-invalid/a.odin":
		text = "package p\nR :: struct {x:int}\nf :: proc \"contextless\" () -> R {return R{nil}}\n"
	case "/retained-runtime-composite-invalid-wrapped/a.odin":
		text = "package p\nR :: (struct {x:(int)})\nf :: (proc \"contextless\" () -> (R) {return (R{(nil)})})\n"
	case "/retained-local-uninitialized/a.odin":
		text = "package p\nS :: struct {x:int}\nU :: union {}\nf :: proc \"contextless\" () {a:int; _=a; p:^int; _=p; s:S; _=s; u:U; _=u}\n"
	case "/retained-local-uninitialized-wrapped/a.odin":
		text = "package p\nS :: (struct {x:(int)})\nU :: (union {})\nf :: (proc \"contextless\" () {a:(int); _=(a); p:(^(int)); _=(p); s:(S); _=(s); u:(U); _=(u)})\n"
	case "/retained-local-type/a.odin":
		text = "package p\nf :: proc \"contextless\" () {S :: struct {x:int}; V :: #simd[4]u32; s:S; v:V; s.x=1; _=s; _=v}\n"
	case "/retained-local-type-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () {S :: (struct {x:(int)}); V :: (#simd[(4)](u32)); s:(S); v:(V); (s.x)=(1); _=(s); _=(v)})\n"
	case "/retained-pointer-assignment/a.odin":
		text = "package p\nS :: struct {x:int}\nf :: proc \"contextless\" (a, b:^S) {a^=b^}\ng :: proc \"contextless\" (p, q:^int) {p^, q^ = q^, p^}\n"
	case "/retained-pointer-assignment-wrapped/a.odin":
		text = "package p\nS :: (struct {x:(int)})\nf :: (proc \"contextless\" (a, b:(^(S))) {(a^)=(b^)})\ng :: (proc \"contextless\" (p, q:(^(int))) {(p^), (q^) = (q^), (p^)})\n"
	case "/retained-pointer-parameter-assign/a.odin":
		text = "package p\nf :: proc \"contextless\" (a, b:^int) {a=b}\n"
	case "/retained-pointer-parameter-assign-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (a, b:(^(int))) {(a)=(b)})\n"
	case "/retained-field-assignment/a.odin":
		text = "package p\nP :: distinct proc \"contextless\" ()\nInner :: struct {f:P, x:int}\nOuter :: struct {inner:Inner}\nwork :: proc \"contextless\" () {}\nf :: proc \"contextless\" (p:^Outer) {p.inner.f=work; p.inner.x=1}\n"
	case "/retained-field-assignment-wrapped/a.odin":
		text = "package p\nP :: (distinct (proc \"contextless\" ()))\nInner :: (struct {f:(P), x:(int)})\nOuter :: (struct {inner:(Inner)})\nwork :: (proc \"contextless\" () {})\nf :: (proc \"contextless\" (p:(^(Outer))) {((p).inner.f)=(work); ((p).inner.x)=(1)})\n"
	case "/retained-bit-field-write/a.odin":
		text = "package p\nB :: bit_field u8 {x:u8|3}\nf :: proc \"contextless\" (b:^B) {b.x=8}\n"
	case "/retained-bit-field-write-wrapped/a.odin":
		text = "package p\nB :: (bit_field (u8) {x:(u8)|(3)})\nf :: (proc \"contextless\" (b:(^(B))) {((b).x)=(8)})\n"
	case "/retained-diverging-body/a.odin":
		text = "package p\nstop :: proc \"contextless\" () -> ! {for {}}\nf :: proc \"contextless\" () -> ! {stop()}\n"
	case "/retained-diverging-body-wrapped/a.odin":
		text = "package p\nstop :: (proc \"contextless\" () -> ! {for {}})\nf :: (proc \"contextless\" () -> ! {(stop)()})\n"
	case "/retained-diverging-fallthrough/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> ! {}\n"
	case "/retained-diverging-fallthrough-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> ! {})\n"
	case "/retained-diverging-return/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> ! {return}\n"
	case "/retained-diverging-return-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> ! {return})\n"
	case "/retained-discard-call/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> int {return 1}\ng :: proc \"contextless\" () {f(); (f())}\n"
	case "/retained-inline-conditional/a.odin":
		text = "package p\n@(require_results) value :: #force_inline proc \"contextless\" () -> int {return 7}\nchoose :: proc \"contextless\" (flag: bool) -> int {return 0 if flag else value()}\n"
	case "/retained-inline-conditional-wrapped/a.odin":
		text = "package p\n@(require_results) value :: (#force_inline proc \"contextless\" () -> (int) {return (7)})\nchoose :: (proc \"contextless\" (flag:(bool)) -> (int) {return ((0) if (flag) else ((value)()))})\n"
	case "/retained-require-conditions/a.odin":
		text = "package p\n@(require_results) ready :: proc \"contextless\" () -> bool {return true}\nf :: proc \"contextless\" () {if ready() {}; for ready() {break}}\n"
	case "/retained-require-conditions-wrapped/a.odin":
		text = "package p\n@(require_results) ready :: (proc \"contextless\" () -> (bool) {return (true)})\nf :: (proc \"contextless\" () {if ((ready)()) {}; for ((ready)()) {break}})\n"
	case "/retained-discard-call-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (int) {return (1)})\ng :: (proc \"contextless\" () {(f)(); ((f)())})\n"
	case "/retained-discard-call-required/a.odin":
		text = "package p\n@(require_results) f :: proc \"contextless\" () -> int {return 1}\ng :: proc \"contextless\" () {f()}\n"
	case "/retained-discard-call-required-wrapped/a.odin":
		text = "package p\n@(require_results) f :: (proc \"contextless\" () -> (int) {return (1)})\ng :: (proc \"contextless\" () {((f)())})\n"
	case "/retained-discard-call-transformed/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> int {return 1}\ng :: proc \"contextless\" () {(+f())}\n"
	case "/retained-discard-call-transformed-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (int) {return (1)})\ng :: (proc \"contextless\" () {(+((f)()))})\n"
	case "/retained-discard-call-when/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> int {return 1}\ng :: proc \"contextless\" () {(f() when true else f())}\n"
	case "/retained-discard-call-when-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (int) {return (1)})\ng :: (proc \"contextless\" () {(((f)()) when (true) else ((f)()))})\n"
	case "/retained-discard-call-auto/a.odin":
		text = "package p\nf :: proc \"contextless\" () -> int {return 1}\ng :: proc \"contextless\" () {(auto_cast f())}\n"
	case "/retained-discard-call-auto-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () -> (int) {return (1)})\ng :: (proc \"contextless\" () {((auto_cast ((f)())))})\n"
	case "/retained-convention-call/a.odin":
		text = "package p\nf :: proc \"contextless\" (a:proc \"std\" (x:u32)->b32, b:proc \"fastcall\" (x:u32)->b32, c:proc \"win64\" (x:u32)->b32, d:proc \"sysv\" (x:u32)->b32, n:u32) {a(n); b(n); c(n); d(n)}\n"
	case "/retained-convention-call-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (a:(proc \"std\" (x:(u32))->(b32)), b:(proc \"fastcall\" (x:(u32))->(b32)), c:(proc \"win64\" (x:(u32))->(b32)), d:(proc \"sysv\" (x:(u32))->(b32)), n:(u32)) {(a)((n)); (b)((n)); (c)((n)); (d)((n))})\n"
	case "/retained-intrinsic-statement/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nf :: proc \"contextless\" (a, b:rawptr, n:int) {i.mem_copy(a,b,n); i.mem_zero(a,n); i.mem_zero_volatile(a,n)}\ng :: proc \"contextless\" () -> int {i.trap()}\n"
	case "/retained-intrinsic-statement-wrapped/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nf :: (proc \"contextless\" (a, b:(rawptr), n:(int)) {(i.mem_copy)((a),(b),(n)); (i.mem_zero)((a),(n)); (i.mem_zero_volatile)((a),(n))})\ng :: (proc \"contextless\" () -> (int) {(i.trap)()})\n"
	case "/retained-pointer-cast/a.odin":
		text = "package p\nP :: distinct ^int\nU :: distinct uintptr\nf :: proc \"contextless\" (p:P, u:U) {a:=uintptr(p); b:=rawptr(a); c:=P(u); d:=cast([^]u8)p; _=a; _=b; _=c; _=d}\n"
	case "/retained-pointer-cast-wrapped/a.odin":
		text = "package p\nP :: (distinct (^(int)))\nU :: (distinct (uintptr))\nf :: (proc \"contextless\" (p:(P), u:(U)) {a:=(uintptr)((p)); b:=(rawptr)((a)); c:=(P)((u)); d:=(cast(([^](u8)))(p)); _=(a); _=(b); _=(c); _=(d)})\n"
	case "/retained-pointer-cast-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" (p:rawptr) {_=u64(p)}\n"
	case "/retained-pointer-cast-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (p:(rawptr)) {_=(u64)((p))})\n"
	case "/retained-compound-field/a.odin":
		text = "package p\nS :: struct {x:int}\nf :: proc \"contextless\" (p:^S, y:int) {p.x-=1; p.x+=y; p.x&=3}\n"
	case "/retained-compound-field-wrapped/a.odin":
		text = "package p\nS :: (struct {x:(int)})\nf :: (proc \"contextless\" (p:(^(S)), y:(int)) {((p).x)-=(1); ((p).x)+=(y); ((p).x)&=(3)})\n"
	case "/retained-compound-field-zero/a.odin":
		text = "package p\nS :: struct {x:int}\nf :: proc \"contextless\" (p:^S) {p.x/=0}\n"
	case "/retained-compound-field-zero-wrapped/a.odin":
		text = "package p\nS :: (struct {x:(int)})\nf :: (proc \"contextless\" (p:(^(S))) {((p).x)/=(0)})\n"
	case "/retained-cstring-cast/a.odin":
		text = "package p\nf :: proc \"contextless\" (s:cstring, t:cstring16, p:^u8, q:[^]u16) {a:=(^byte)(s); b:=cstring(p); c:=([^]u16)(t); d:=cstring16(q); e:=rawptr(s); z:=cstring(e); _=a; _=b; _=c; _=d; _=e; _=z}\n"
	case "/retained-cstring-cast-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (s:(cstring), t:(cstring16), p:(^(u8)), q:([^](u16))) {a:=((^(byte)))((s)); b:=(cstring)((p)); c:=(([^](u16)))((t)); d:=(cstring16)((q)); e:=(rawptr)((s)); z:=(cstring)((e)); _=(a); _=(b); _=(c); _=(d); _=(e); _=(z)})\n"
	case "/retained-cstring-cast-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" (s:cstring) {_=(^u16)(s)}\n"
	case "/retained-cstring-cast-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (s:(cstring)) {_=((^(u16)))((s))})\n"
	case "/retained-cstring-cast-constant/a.odin":
		text = "package p\nf :: proc \"contextless\" () {_=(^u8)(cstring(\"hello\"))}\n"
	case "/retained-cstring-cast-constant-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" () {_=((^(u8)))((cstring)((\"hello\")))})\n"
	case "/retained-multi-inferred/a.odin":
		text = "package p\nE :: enum {A,B}\npair :: proc \"contextless\" () -> ([]int,E) {return nil,E.A}\nf :: proc \"contextless\" (p:[]int, e:E) {a,b:=pair(); _=a; _=b; c,d:=p,e; _=c; _=d}\n"
	case "/retained-multi-inferred-wrapped/a.odin":
		text = "package p\nE :: (enum {A,B})\npair :: (proc \"contextless\" () -> (([](int)),(E)) {return (nil),(E.A)})\nf :: (proc \"contextless\" (p:([](int)), e:(E)) {a,b:=(pair)(); _=(a); _=(b); c,d:=(p),(e); _=(c); _=(d)})\n"
	case "/retained-multi-empty-union/a.odin":
		text = "package p\nU :: union {}\npair :: proc \"contextless\" () -> (U,int) {u:U; return u,1}\nf :: proc \"contextless\" () {_,n:=pair(); _=n}\n"
	case "/retained-multi-empty-union-wrapped/a.odin":
		text = "package p\nU :: (union {})\npair :: (proc \"contextless\" () -> ((U),(int)) {u:(U); return (u),(1)})\nf :: (proc \"contextless\" () {_,n:=(pair)(); _=(n)})\n"
	case "/retained-caller-capture/a.odin":
		text = "package p\nf :: proc \"contextless\" (value:bool, message:=#caller_expression(value), extra:int=1) {_=message}\nh :: proc \"contextless\" (x:int=1, message:=#caller_expression(x)) {_=message}\nw :: proc \"contextless\" (x:int, message:=#caller_expression) {_=message}\nv :: proc \"contextless\" (x:int, args:..int, message:=#caller_expression(x)) {_=message}\ng :: proc \"contextless\" (p:^int) {f(p!=nil, extra=2); f(value=(p!=nil)); h(); w(1+2); v(1,2,3)}\n"
	case "/retained-caller-capture-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (value:(bool), message:=(#caller_expression(value)), extra:(int)=(1)) {_=(message)})\nh :: (proc \"contextless\" (x:(int)=(1), message:=(#caller_expression(x))) {_=(message)})\nw :: (proc \"contextless\" (x:(int), message:=(#caller_expression)) {_=(message)})\nv :: (proc \"contextless\" (x:(int), args:..(int), message:=(#caller_expression(x))) {_=(message)})\ng :: (proc \"contextless\" (p:(^(int))) {(f)(((p)!=(nil)), extra=(2)); (f)(value=((p)!=(nil))); (h)(); (w)((1)+(2)); (v)((1),(2),(3))})\n"
	case "/retained-caller-index/a.odin":
		text = "package p\nf :: proc \"contextless\" (x:int, message:=#caller_expression(x)) {_=message}\ng :: proc \"contextless\" (p:[]int) {f(p[0])}\n"
	case "/retained-caller-index-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (x:(int), message:=(#caller_expression(x))) {_=(message)})\ng :: (proc \"contextless\" (p:([](int))) {(f)(((p)[(0)]))})\n"
	case "/retained-multipointer-slice/a.odin":
		text = "package p\nP :: distinct [^]int\nf :: proc \"contextless\" (p:P, lo:int)->P {return p[lo:]}\ng :: proc \"contextless\" (p:P, lo,hi:int)->[]int {return p[lo:hi]}\nh :: proc \"contextless\" (p:^P)->P {return p[:]}\n"
	case "/retained-multipointer-slice-wrapped/a.odin":
		text = "package p\nP :: (distinct ([^](int)))\nf :: (proc \"contextless\" (p:(P), lo:(int))->(P) {return ((p)[(lo):])})\ng :: (proc \"contextless\" (p:(P), lo,hi:(int))->([](int)) {return ((p)[(lo):(hi)])})\nh :: (proc \"contextless\" (p:(^(P)))->(P) {return ((p)[:])})\n"
	case "/retained-multipointer-negative/a.odin":
		text = "package p\nf :: proc \"contextless\" (p:[^]int) {_=p[:-1]}\n"
	case "/retained-multipointer-negative-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (p:([^](int))) {_=((p)[:(-1)])})\n"
	case "/retained-multipointer-reversed/a.odin":
		text = "package p\nf :: proc \"contextless\" (p:[^]int) {_=p[2:1]}\n"
	case "/retained-multipointer-reversed-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (p:([^](int))) {_=((p)[(2):(1)])})\n"
	case "/retained-multipointer-index/a.odin":
		text = "package p\nf :: proc \"contextless\" (p:[^]int, i:int)->int {p[i]=1; return p[i]}\ng :: proc \"contextless\" (p:^[^]int)->int {return p[0]}\n"
	case "/retained-multipointer-index-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (p:([^](int)), i:(int))->(int) {((p)[(i)])=(1); return ((p)[(i)])})\ng :: (proc \"contextless\" (p:(^([^](int))))->(int) {return ((p)[(0)])})\n"
	case "/retained-multipointer-index-negative/a.odin":
		text = "package p\nf :: proc \"contextless\" (p:[^]int) {_=p[-1]}\n"
	case "/retained-multipointer-index-negative-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (p:([^](int))) {_=((p)[(-1)])})\n"
	case "/retained-cold-procedure/a.odin":
		text = "package p\n@(cold) global :: proc \"contextless\" () {}\nouter :: proc \"contextless\" () {@(cold) local :: proc \"contextless\" () {}; @(cold=false) warm :: proc \"contextless\" () {}; local(); warm()}\n"
	case "/retained-cold-procedure-wrapped/a.odin":
		text = "package p\n@(cold) global :: (proc \"contextless\" () {})\nouter :: (proc \"contextless\" () {@(cold) local :: (proc \"contextless\" () {}); @(cold=(false)) warm :: (proc \"contextless\" () {}); (local)(); (warm)()})\n"
	case "/retained-cold-invalid/a.odin":
		text = "package p\nouter :: proc \"contextless\" () {@(cold=1) local :: proc \"contextless\" () {}; local()}\n"
	case "/retained-cold-invalid-wrapped/a.odin":
		text = "package p\nouter :: (proc \"contextless\" () {@(cold=(1)) local :: (proc \"contextless\" () {}); (local)()})\n"
	case "/retained-local-bodyless/a.odin":
		text = "package p\nouter :: proc \"contextless\" () {work(1); work :: proc \"contextless\" (v:int) ---}\n"
	case "/retained-local-bodyless-wrapped/a.odin":
		text = "package p\nouter :: (proc \"contextless\" () {(work)((1)); work :: (proc \"contextless\" (v:(int)) ---)})\n"
	case "/retained-nil-comparison-wrapped/a.odin":
		text = "package p\nE :: (enum {A,B})\nf :: (proc \"contextless\" (value:(^(int))) -> (bool) {return ((value) == (nil))})\ng :: (proc \"contextless\" (value:([](int))) -> (bool) {return ((nil) != (value))})\nh :: (proc \"contextless\" (value:(E)) -> (bool) {return ((value) == (nil))})\n"
	case "/retained-nil-comparison-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" (value:int) -> bool {return value == nil}\n"
	case "/retained-nil-comparison-invalid-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (value:(int)) -> (bool) {return ((value) == (nil))})\n"
	case "/retained-nil-comparison-ordered/a.odin":
		text = "package p\nf :: proc \"contextless\" (value:^int) -> bool {return value < nil}\n"
	case "/retained-nil-comparison-ordered-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (value:(^(int))) -> (bool) {return ((value) < (nil))})\n"
	case "/retained-probe-unnamed/a.odin":
		text = "package p\nf :: proc(int) {}\n"
	case "/retained-probe-unnamed-wrapped/a.odin":
		text = "package p\nf :: (proc((int)) {})\n"
	case "/retained-probe-shared/a.odin":
		text = "package p\nf :: proc(a, #by_ptr\nb:int) {}\n"
	case "/retained-probe-shared-wrapped/a.odin":
		text = "package p\nf :: (proc(a, #by_ptr\nb:(int)) {})\n"
	case "/retained-probe-exponent/a.odin":
		text = "package p\nx :: 1e513\n"
	case "/retained-probe-exponent-wrapped/a.odin":
		text = "package p\nx :: (1e513)\n"
	case "/retained-probe-fraction/a.odin":
		text = "package p\nx :: 1.0e-65536\n"
	case "/retained-probe-fraction-wrapped/a.odin":
		text = "package p\nx :: (1.0e-65536)\n"
	case "/retained-proc-alias/a.odin":
		text = "package p\n@(require_results) original :: proc \"contextless\" () -> int {return 1}\nalias :: original\n"
	case "/retained-proc-alias-wrapped/a.odin":
		text = "package p\n@require_results original :: proc \"contextless\" () -> (int) {return (1)}\nalias :: (original)\n"
	case "/retained-proc-alias-attribute/a.odin":
		text = "package p\noriginal :: proc() {}\n@(private) alias :: original\n"
	case "/retained-proc-no-bounds/a.odin":
		text = "package p\nvalues: [1]int\nuse :: proc() #no_bounds_check {_ = values[2]}\n"
	case "/retained-proc-no-bounds-wrapped/a.odin":
		text = "package p\nvalues: [1]int\nuse :: (proc() #no_bounds_check {_ = (values)[(2)]})\n"
	case "/retained-proc-bounds-override/a.odin":
		text = "package p\nvalues: [1]int\nuse :: proc() #no_bounds_check {#bounds_check _ = values[2]}\n"
	case "/retained-proc-bounds-tag/a.odin":
		text = "package p\nvalues: [1]int\nuse :: proc() #bounds_check {_ = values[2]}\n"
	case "/retained-proc-global-no-bounds/a.odin":
		text = "package p\nvalues: [1]int\nuse :: proc() {_ = values[2]}\n"
	case "/retained-proc-nested-bounds/a.odin":
		text = "package p\nvalues: [1]int\nouter :: proc() #no_bounds_check {inner :: proc() {_ = values[2]}; inner()}\n"
	case "/retained-builtin-alias/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nTrap :: intrinsics.debug_trap\nLength :: len\nValue :: Length(\"abc\")\nok :: #assert(Value == 3)\n"
	case "/retained-builtin-alias-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nTrap :: (intrinsics.debug_trap)\nLength :: (len)\nValue :: (Length)((\"abc\"))\nok :: #assert((Value) == (3))\n"
	case "/retained-builtin-alias-local/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nuse :: proc \"contextless\" (x:u64) -> u64 {zeros :: intrinsics.count_trailing_zeros; alias :: zeros; return alias(x)}\n"
	case "/retained-builtin-alias-local-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nuse :: (proc \"contextless\" (x:(u64)) -> (u64) {zeros :: (intrinsics.count_trailing_zeros); alias :: (zeros); return (alias)((x))})\n"
	case "/retained-generic-type-parameter/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nid :: proc \"contextless\" ($T:typeid, x:T) -> T where intrinsics.type_is_integer(T) {return x}\nf :: proc \"contextless\" (x:u64) -> u64 {return id(u64, x)}\n"
	case "/retained-generic-type-parameter-wrapped/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nid :: (proc \"contextless\" ($T:(typeid), x:(T)) -> (T) where (intrinsics.type_is_integer)((T)) {return (x)})\nf :: (proc \"contextless\" (x:(u64)) -> (u64) {return (id)((u64), (x))})\n"
	case "/retained-builtin-alias-attribute/a.odin":
		text = "package p\n@(private) Length :: len\n"
	case "/retained-builtin-alias-unknown-call/a.odin":
		text = "package p\nimport \"base:intrinsics\"\nTrap :: intrinsics.debug_trap\nuse :: proc() {Trap()}\n"
	case "/retained-private-proc/a.odin":
		text = "package p\n@private hidden :: proc() {}\nAlias :: hidden\n"
	case "/retained-private-proc-wrapped/a.odin":
		text = "package p\n@(private=\"file\") hidden :: (proc() {})\nAlias :: (hidden)\n"
	case "/retained-private-proc-required/a.odin":
		text = "package p\n@(private, require_results) value :: proc() -> int {return 1}\n"
	case "/retained-private-proc-cross-file/a.odin":
		text = "package p\n@(private=\"file\") hidden :: proc() {}\n"
	case "/retained-private-proc-cross-file/b.odin":
		text = "package p\nAlias :: hidden\n"
	case "/retained-diverging/a.odin":
		text = "package p\nT :: #type proc() -> !\nnever :: proc() -> ! {for {}}\n"
	case "/retained-diverging-wrapped/a.odin":
		text = "package p\nT :: (#type proc() -> !)\nnever :: (proc() -> ! {for {}})\n"
	case "/retained-diverging-required/a.odin":
		text = "package p\n@require_results never :: proc() -> ! {for {}}\n"
	case "/retained-private-var/a.odin":
		text = "package p\nwhen true {@private value, other: int}\n"
	case "/retained-private-var-wrapped/a.odin":
		text = "package p\nwhen (true) {@(private=\"file\") value: (int)}\n"
	case "/retained-private-var-unknown/a.odin":
		text = "package p\nwhen true {@(private, unknown) value: int}\n"
	case "/retained-private-var-cross-file/a.odin":
		text = "package p\n@(private=\"file\") value: int\n"
	case "/retained-private-var-cross-file/b.odin":
		text = "package p\nother := value\n"
	case "/retained-inline/a.odin":
		text = "package p\nwork :: #force_inline proc() {}\n"
	case "/retained-inline-wrapped/a.odin":
		text = "package p\nwork :: (#force_no_inline (proc() {}))\n"
	case "/retained-inline-conflict/a.odin":
		text = "package p\nwork :: #force_no_inline proc() {}\nuse :: proc() {#force_inline work()}\n"
	case "/retained-inline-runtime/a.odin":
		text = "package p\n"
	case "/retained-inline-local/a.odin":
		text = "package p\nf :: proc \"contextless\" () {g :: #force_inline proc \"contextless\" () {}; h := #force_no_inline proc \"contextless\" () {}; _, _ = g, h}\n"
	case "/retained-inline-local-wrapped/a.odin":
		text = "package p\nf :: proc \"contextless\" () {g :: (#force_inline (proc \"contextless\" () {})); h := (#force_no_inline (proc \"contextless\" () {})); _, _ = (g), (h)}\n"
	case "/retained-inline-call/a.odin":
		text = "package p\nf :: proc \"contextless\" (x: int) -> int {return x}\ng :: proc \"contextless\" (x: int) -> int {return #force_inline f(x)}\nh :: proc \"contextless\" (x: int) -> int {return #force_no_inline f(x)}\nj :: #force_no_inline proc \"contextless\" (x: int) -> int {return x}\nk :: proc \"contextless\" (x: int) -> int {p := j; return #force_inline p(x)}\n"
	case "/retained-inline-call-wrapped/a.odin":
		text = "package p\nf :: (proc \"contextless\" (x: (int)) -> (int) {return (x)})\ng :: proc \"contextless\" (x: int) -> int {return (#force_inline (f)((x)))}\nh :: proc \"contextless\" (x: int) -> int {return (#force_no_inline (f)((x)))}\nj :: (#force_no_inline proc \"contextless\" (x: int) -> int {return x})\nk :: proc \"contextless\" (x: int) -> int {p := (j); return (#force_inline (p)((x)))}\n"
	case "/retained-inline-call-conflict/a.odin":
		text = "package p\nf :: #force_no_inline proc \"contextless\" (x: int) -> int {return x}\ng :: proc \"contextless\" (x: int) -> int {return #force_inline f(x)}\n"
	case "/retained-inline-call-conflict-wrapped/a.odin":
		text = "package p\nf :: (#force_no_inline (proc \"contextless\" (x: int) -> int {return x}))\ng :: proc \"contextless\" (x: int) -> int {return (#force_inline (f)((x)))}\n"
	case "/retained-assertion-multi/a.odin":
		text = "package p\nf :: proc \"contextless\" (v: any) #no_type_assert {x, ok := v.(int); if ok {_ = x + 1}; _, ok2 := v.(int); _ = ok2}\n"
	case "/retained-assertion-multi-wrapped/a.odin":
		text = "package p\nf :: proc \"contextless\" (v: (any)) #no_type_assert {x, ok := ((v).((int))); if (ok) {_ = (x) + (1)}; _, ok2 := ((v).((int))); _ = (ok2)}\n"
	case "/retained-assertion-union/a.odin":
		text = "package p\nU :: union {int, string}\nf :: proc \"contextless\" (v: U) #no_type_assert {x := v.(int); y, ok := v.(int); if ok {_ = x + y}}\nh :: proc \"contextless\" (v: ^U) #no_type_assert {x := v.(int); _ = x}\n"
	case "/retained-assertion-union-wrapped/a.odin":
		text = "package p\nU :: (union {(int), (string)})\nf :: proc \"contextless\" (v: (U)) #no_type_assert {x := ((v).((int))); y, ok := ((v).((int))); if (ok) {_ = (x) + (y)}}\nh :: proc \"contextless\" (v: ^(U)) #no_type_assert {x := ((v).((int))); _ = (x)}\n"
	case "/retained-empty-slice/a.odin":
		text = "package p\nS :: struct {name: string, data: []byte}\nf :: proc \"contextless\" () -> ([]rawptr, int) {return {}, 0}\ng :: proc \"contextless\" () -> S {return {\"\", {}}}\nh :: proc \"contextless\" () {a := []int{1, 2}; b := []any{}; _, _ = a, b}\n"
	case "/retained-empty-slice-wrapped/a.odin":
		text = "package p\nS :: (struct {name: (string), data: ([]byte)})\nf :: proc \"contextless\" () -> (([]rawptr), (int)) {return ({}), (0)}\ng :: proc \"contextless\" () -> (S) {return ({(\"\"), ({})})}\nh :: proc \"contextless\" () {a := ([]int{(1), (2)}); b := ([]any{}); _, _ = (a), (b)}\n"
	case "/retained-any-slice-constant/a.odin":
		text = "package p\nf :: proc \"contextless\" () {a :: []any{}; _ = a}\n"
	case "/retained-any-slice-constant-wrapped/a.odin":
		text = "package p\nf :: proc \"contextless\" () {a :: ([]any{}); _ = (a)}\n"
	case "/retained-simd-broadcast/a.odin":
		text = "package p\nf :: proc \"contextless\" (v: u8) {a: #simd[16]u8 = u8(255); b: #simd[16]u8 = v; c: #simd[16]u8 = 255; d: [4]u8 = v; _, _, _, _ = a, b, c, d}\n"
	case "/retained-simd-broadcast-wrapped/a.odin":
		text = "package p\nf :: proc \"contextless\" (v: (u8)) {a: (#simd[16]u8) = (u8((255))); b: (#simd[16]u8) = (v); c: (#simd[16]u8) = (255); d: ([4]u8) = (v); _, _, _, _ = (a), (b), (c), (d)}\n"
	case "/retained-simd-broadcast-invalid/a.odin":
		text = "package p\nf :: proc \"contextless\" () {v: #simd[16]u8 = u16(1); _ = v}\n"
	case "/retained-simd-broadcast-invalid-wrapped/a.odin":
		text = "package p\nf :: proc \"contextless\" () {v: (#simd[16]u8) = (u16((1))); _ = (v)}\n"
	case "/retained-group-slice/a.odin":
		text = "package p\na :: #force_inline proc \"contextless\" (x: $T/[]$E) -> int {return 1}\nb :: #force_no_inline proc \"contextless\" (x: $T/[]$E/u8) -> int {return 2}\ng :: proc{a,b}\nf :: proc \"contextless\" (x: []u16) -> int {return g(x)}\n"
	case "/retained-group-slice-expression/a.odin":
		text = "package p\na :: proc \"contextless\" (dst, src: $T/[]$E) -> int {return 1}\nb :: proc \"contextless\" (dst: $T/[]$E/u8, src: $S/string) -> int {return 2}\ng :: proc{a,b}\nf :: proc \"contextless\" (dst, src: []u8, n: int, text: string) { _ = g(dst[n:], src[:n]); _ = g(dst[n:], text[:n]) }\n"
	case "/retained-group-slice-expression-wrapped/a.odin":
		text = "package p\na :: (proc \"contextless\" (dst, src: ($T/([]($E)))) -> int {return 1})\nb :: (proc \"contextless\" (dst: ($T/([]($E/(u8)))), src: ($S/(string))) -> int {return 2})\ng :: (proc{a,b})\nf :: proc \"contextless\" (dst, src: ([]u8), n: int, text: string) { _ = (g)(((dst)[(n):]), ((src)[:(n)])); _ = (g)(((dst)[(n):]), ((text)[:(n)])) }\n"
	case "/retained-group-common-hint/a.odin":
		text = "package p\nE :: enum {A}\na :: proc \"contextless\" (x: E, y: i32) {}\nb :: proc \"contextless\" (x: E, y: u32) {}\ng :: proc{a,b}\nf :: proc \"contextless\" (){g(.A, i32(1))}\n"
	case "/retained-group-common-hint-wrapped/a.odin":
		text = "package p\nE :: (enum {A})\na :: (proc \"contextless\" (x: (E), y: (i32)) {})\nb :: (proc \"contextless\" (x: (E), y: (u32)) {})\ng :: (proc{a,b})\nf :: proc \"contextless\" (){(g)((.A), (i32((1))))}\n"
	case "/retained-group-hint-arity/a.odin":
		text = "package p\nA :: enum {X}\nB :: enum {X}\na :: proc \"contextless\" (x: A) {}\nb :: proc \"contextless\" (x: B, n: int) {}\ng :: proc{a,b}\nf :: proc \"contextless\" (){g(.X)}\n"
	case "/retained-group-hint-arity-wrapped/a.odin":
		text = "package p\nA :: (enum {X})\nB :: (enum {X})\na :: (proc \"contextless\" (x: (A)) {})\nb :: (proc \"contextless\" (x: (B), n: (int)) {})\ng :: (proc{a,b})\nf :: proc \"contextless\" (){(g)((.X))}\n"
	case "/retained-group-deferred-selector/a.odin":
		text = "package p\nA :: enum {X}\nB :: enum {X}\na :: proc \"contextless\" (x: A) {}\nb :: proc \"contextless\" (x: B) {}\ng :: proc{a,b}\nf :: proc \"contextless\" (){g(.X)}\n"
	case "/retained-group-deferred-selector-wrapped/a.odin":
		text = "package p\nA :: (enum {X})\nB :: (enum {X})\na :: (proc \"contextless\" (x: (A)) {})\nb :: (proc \"contextless\" (x: (B)) {})\ng :: (proc{a,b})\nf :: proc \"contextless\" (){(g)((.X))}\n"
	case "/retained-group-slice-wrapped/a.odin":
		text = "package p\na :: (#force_inline (proc \"contextless\" (x: ($T/([]($E)))) -> (int) {return (1)}))\nb :: (#force_no_inline (proc \"contextless\" (x: ($T/([]($E/(u8))))) -> (int) {return (2)}))\ng :: (proc{a,b})\nf :: proc \"contextless\" (x: ([]u16)) -> int {return (g)((x))}\n"
	case "/retained-group-slice-ambiguous/a.odin":
		text = "package p\na :: #force_inline proc \"contextless\" (x: $T/[]$E) -> int {return 1}\nb :: #force_no_inline proc \"contextless\" (x: $T/[]$E/u8) -> int {return 2}\ng :: proc{a,b}\nf :: proc \"contextless\" (x: []u8) -> int {return g(x)}\n"
	case "/retained-group-slice-ambiguous-wrapped/a.odin":
		text = "package p\na :: (#force_inline (proc \"contextless\" (x: ($T/([]($E)))) -> (int) {return (1)}))\nb :: (#force_no_inline (proc \"contextless\" (x: ($T/([]($E/(u8))))) -> (int) {return (2)}))\ng :: (proc{a,b})\nf :: proc \"contextless\" (x: ([]u8)) -> int {return (g)((x))}\n"
	case "/retained-group-slice-direct/a.odin":
		text = "package p\nb :: proc \"contextless\" (x: $T/[]$E/u8) -> int {return 2}\nf :: proc \"contextless\" (x: []u8) -> int {return b(x)}\n"
	case "/retained-group-slice-rank/a.odin":
		text = "package p\na :: proc \"contextless\" (x: $T) -> int {return 1}\nb :: proc \"contextless\" (x: $T/[]$E) -> bool {return true}\ng :: proc{a,b}\nf :: proc \"contextless\" (x: []u8) -> bool {return g(x)}\n"
	case "/retained-group-slice-rank-wrapped/a.odin":
		text = "package p\na :: (proc \"contextless\" (x: ($T)) -> (int) {return (1)})\nb :: (proc \"contextless\" (x: ($T/([]($E)))) -> (bool) {return (true)})\ng :: (proc{a,b})\nf :: proc \"contextless\" (x: ([]u8)) -> (bool) {return (g)((x))}\n"
	case "/retained-group-slice-rank-bound/a.odin":
		text = "package p\na :: proc \"contextless\" (x: []$T/u8, y: T) -> int {return 1}\nb :: proc \"contextless\" (x: $U, y: $V) -> bool {return true}\ng :: proc{a,b}\nf :: proc \"contextless\" (x: []u8, y: u8) -> int {return g(x,y)}\n"
	case "/retained-group-slice-rank-bound-wrapped/a.odin":
		text = "package p\na :: (proc \"contextless\" (x: ([]($T/(u8))), y: (T)) -> (int) {return (1)})\nb :: (proc \"contextless\" (x: ($U), y: ($V)) -> (bool) {return (true)})\ng :: (proc{a,b})\nf :: proc \"contextless\" (x: ([]u8), y: (u8)) -> (int) {return (g)((x),(y))}\n"
	case "/retained-group-enum-constraint/a.odin":
		text = "package p\nA :: enum {X}\nf :: proc \"contextless\" (x: $T/A) {}\ng :: proc \"contextless\" (x: A) {f(x)}\n"
	case "/retained-group-enum-constraint-wrapped/a.odin":
		text = "package p\nA :: (enum {X})\nf :: (proc \"contextless\" (x: ($T/(A))) {})\ng :: proc \"contextless\" (x: (A)) {(f)((x))}\n"
	case "/retained-group-slice-string/a.odin":
		text = "package p\na :: proc \"contextless\" (dst, src: $T/[]$E) -> int {return 1}\nb :: proc \"contextless\" (dst: $T/[]$E/u8, src: $S/string) -> int {return 2}\ng :: proc{a,b}\nf :: proc \"contextless\" (dst, src: []u8) -> int {return g(dst,src)}\nh :: proc \"contextless\" (dst: []u8, src: string) -> int {return g(dst,src)}\nj :: proc \"contextless\" (dst: []u8) -> int {return g(dst,\"x\")}\na2 :: proc \"contextless\" (dst: $T/[]$E, src: T) -> int {return 1}\ng2 :: proc{a2,b}\nh2 :: proc \"contextless\" (dst: []u8, src: string) -> int {return g2(dst,src)}\n"
	case "/retained-group-slice-string-wrapped/a.odin":
		text = "package p\na :: (proc \"contextless\" (dst, src: ($T/([]($E)))) -> (int) {return (1)})\nb :: (proc \"contextless\" (dst: ($T/([]($E/(u8)))), src: ($S/(string))) -> (int) {return (2)})\ng :: (proc{a,b})\nf :: proc \"contextless\" (dst, src: ([]u8)) -> (int) {return (g)((dst),(src))}\nh :: proc \"contextless\" (dst: ([]u8), src: (string)) -> (int) {return (g)((dst),(src))}\nj :: proc \"contextless\" (dst: ([]u8)) -> (int) {return (g)((dst),(\"x\"))}\na2 :: (proc \"contextless\" (dst: ($T/([]($E))), src: (T)) -> (int) {return (1)})\ng2 :: (proc{a2,b})\nh2 :: proc \"contextless\" (dst: ([]u8), src: (string)) -> (int) {return (g2)((dst),(src))}\n"
	case "/retained-group-string-direct/a.odin":
		text = "package p\nb :: proc \"contextless\" (dst: $T/[]$E/u8, src: $S/string) -> int {return 2}\nh :: proc \"contextless\" (dst: []u8, src: string) -> int {return b(dst,src)}\n"
	case "/retained-generic-deferred/a.odin":
		text = "package p\nwork :: proc(x: $T) -> T where false {return x}\n"
	case "/retained-generic-deferred-wrapped/a.odin":
		text = "package p\nwork :: (#force_inline proc \"contextless\" (ptr: $P/^$Field, $T: typeid, $name: string) -> ^T where false {return nil})\n"
	case "/retained-generic-deferred-missing/a.odin":
		text = "package p\nwork :: proc(x: $T, y: Missing) -> T where false {return x}\n"
	case "/retained-generic-deferred-duplicate/a.odin":
		text = "package p\nwork :: proc(x: $T, x: int) -> T where false {return x}\n"
	case "/retained-generic-deferred-unknown/a.odin":
		text = "package p\n@unknown work :: proc(x: $T) -> T where false {return x}\n"
	case "/retained-generic-deferred-entry/a.odin":
		text = "package p\nmain :: proc(x: $T) {}\n"
	case "/retained-generic-deferred-call/a.odin":
		text = "package p\nwork :: proc(x: $T) -> T {return x}\nuse :: proc() {x := work(3); _ = x}\n"
	case "/retained-generic-deferred-bad-value/a.odin":
		text = "package p\nwork :: proc($n: ^int, x: $T) {}\n"
	case "/retained-generic-specialization-self/a.odin":
		text = "package p\nwork :: proc(x: $T/T) {}\n"
	case "/retained-generic-specialization-self-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T/(T))) {})\n"
	case "/retained-generic-specialization-outer/a.odin":
		text = "package p\nT :: int\nwork :: proc(x: $T/T) {}\n"
	case "/retained-generic-specialization-outer-wrapped/a.odin":
		text = "package p\nT :: (int)\nwork :: (proc(x: ($T/(T))) {})\n"
	case "/retained-generic-specialization-group/a.odin":
		text = "package p\na :: proc(dst, src: $T/[]$E) {}\nb :: proc(dst: $T/[]$E/u8, src: $S/string) {}\ng :: proc{a, b}\n"
	case "/retained-generic-specialization-group-wrapped/a.odin":
		text = "package p\na :: (proc(dst, src: ($T/([]($E)))) {})\nb :: (proc(dst: ($T/([]($E/(u8)))), src: ($S/(string))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-specialization-duplicate/a.odin":
		text = "package p\na :: proc(dst, src: $T/[]$E) {}\nb :: proc(dst: $U/[]$F, src: U) {}\ng :: proc{a, b}\n"
	case "/retained-generic-specialization-duplicate-wrapped/a.odin":
		text = "package p\na :: (proc(dst, src: ($T/([]($E)))) {})\nb :: (proc(dst: ($U/([]($F))), src: (U)) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-specialization-alias/a.odin":
		text = "package p\nByte :: u8\na :: proc(x: $T/[]$E/u8) {}\nb :: proc(x: $U/[]$F/Byte) {}\ng :: proc{a, b}\n"
	case "/retained-generic-specialization-alias-wrapped/a.odin":
		text = "package p\nByte :: (u8)\na :: (proc(x: ($T/([]($E/(u8))))) {})\nb :: (proc(x: ($U/([]($F/(Byte))))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-flagged/a.odin":
		text = "package p\nwork :: proc(#no_alias a: ^$D/[dynamic]$T, #any_int i: int, loc := #caller_location) #no_bounds_check {}\n"
	case "/retained-generic-flagged-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias a: (^($D/([dynamic]($T)))), #any_int i: (int), loc := (#caller_location)) #no_bounds_check {})\n"
	case "/retained-generic-flagged-invalid/a.odin":
		text = "package p\nwork :: proc(#no_alias a: int, v: $T) {}\n"
	case "/retained-generic-flagged-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias a: (int), v: ($T)) {})\n"
	case "/retained-generic-flagged-shadow/a.odin":
		text = "package p\nx :: 1\nwork :: proc(x: $T, y := x) {}\n"
	case "/retained-generic-flagged-shadow-wrapped/a.odin":
		text = "package p\nx :: (1)\nwork :: (proc(x: ($T), y := (x)) {})\n"
	case "/retained-generic-flagged-alias/a.odin":
		text = "package p\nPtr :: ^int\nwork :: proc(#no_alias p: Ptr, x: $T) {}\n"
	case "/retained-generic-flagged-alias-wrapped/a.odin":
		text = "package p\nPtr :: (^int)\nwork :: (proc(#no_alias p: (Ptr), x: ($T)) {})\n"
	case "/retained-generic-flagged-type-shadow/a.odin":
		text = "package p\nT :: ^int\nwork :: proc($T: typeid, #no_alias p: T) {}\n"
	case "/retained-generic-flagged-type-shadow-wrapped/a.odin":
		text = "package p\nT :: (^int)\nwork :: (proc($T: typeid, #no_alias p: (T)) {})\n"
	case "/retained-generic-capacity/a.odin":
		text = "package p\nwork :: proc(a: ^$D/[dynamic; $N]$T, b: [N]T, loc := #caller_location) #no_bounds_check {}\n"
	case "/retained-generic-capacity-wrapped/a.odin":
		text = "package p\nwork :: (proc(a: (^($D/([dynamic; ($N)]($T)))), b: ([(N)](T)), loc := (#caller_location)) #no_bounds_check {})\n"
	case "/retained-generic-capacity-value/a.odin":
		text = "package p\nwork :: proc($n: bool, a: [dynamic; n]$T) {}\n"
	case "/retained-generic-capacity-value-wrapped/a.odin":
		text = "package p\nwork :: (proc($n: (bool), a: ([dynamic; (n)]($T))) {})\n"
	case "/retained-generic-capacity-invalid/a.odin":
		text = "package p\nwork :: proc(n: int, a: [dynamic; n]$T) {}\n"
	case "/retained-generic-capacity-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(n: (int), a: ([dynamic; (n)]($T))) {})\n"
	case "/retained-generic-capacity-specialized/a.odin":
		text = "package p\nwork :: proc(a: [dynamic; $N/int]$T) {}\n"
	case "/retained-generic-capacity-specialized-wrapped/a.odin":
		text = "package p\nwork :: (proc(a: ([dynamic; ($N/(int))]($T))) {})\n"
	case "/retained-generic-capacity-typeid/a.odin":
		text = "package p\nwork :: proc($T: typeid, a: [dynamic; T]u8) {}\n"
	case "/retained-generic-capacity-typeid-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid, a: ([dynamic; (T)](u8))) {})\n"
	case "/retained-generic-capacity-constrained/a.odin":
		text = "package p\nwork :: proc(a: $T/[]$E, b: [dynamic; T]u8) {}\n"
	case "/retained-generic-capacity-constrained-wrapped/a.odin":
		text = "package p\nwork :: (proc(a: ($T/([]($E))), b: ([dynamic; (T)](u8))) {})\n"
	case "/retained-generic-soa/a.odin":
		text = "package p\nwork :: proc(#no_alias a: ^$T/#soa[dynamic]$E, #any_int i: int, loc := #caller_location) #no_bounds_check {}\n"
	case "/retained-generic-soa-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias a: (^($T/(#soa([dynamic]($E))))), #any_int i: (int), loc := (#caller_location)) #no_bounds_check {})\n"
	case "/retained-generic-soa-previous/a.odin":
		text = "package p\nwork :: proc(x: $T, y: #soa[dynamic]T) {}\n"
	case "/retained-generic-soa-previous-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T), y: (#soa([dynamic](T)))) {})\n"
	case "/retained-generic-soa-concrete/a.odin":
		text = "package p\nwork :: proc(x: #soa[dynamic]int, y: $T) {}\n"
	case "/retained-generic-soa-concrete-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: (#soa([dynamic](int))), y: ($T)) {})\n"
	case "/retained-generic-soa-typeid/a.odin":
		text = "package p\nT :: struct {v: int}\nwork :: proc($T: typeid, x: #soa[dynamic]T) {}\n"
	case "/retained-generic-soa-typeid-wrapped/a.odin":
		text = "package p\nT :: (struct {v: (int)})\nwork :: (proc($T: typeid, x: (#soa([dynamic](T)))) {})\n"
	case "/retained-generic-soa-fixed-capacity/a.odin":
		text = "package p\nwork :: proc(x: #soa[dynamic; 4]$T) {}\n"
	case "/retained-generic-soa-fixed-capacity-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: (#soa([dynamic; (4)]($T)))) {})\n"
	case "/retained-generic-aggregate-group/a.odin":
		text = "package p\na :: proc(#no_alias v: ^$D/[dynamic]$T, #any_int i: int, loc := #caller_location) {}\nb :: proc(v: ^$D/[dynamic; $N]$T, i: int, loc := #caller_location) {}\nc :: proc(#no_alias v: ^$D/#soa[dynamic]$T, i: int, loc := #caller_location) {}\ng :: proc{a, b, c}\n"
	case "/retained-generic-aggregate-group-wrapped/a.odin":
		text = "package p\na :: (proc(#no_alias v: (^($D/([dynamic]($T)))), #any_int i: (int), loc := (#caller_location)) {})\nb :: (proc(v: (^($D/([dynamic; ($N)]($T)))), i: (int), loc := (#caller_location)) {})\nc :: (proc(#no_alias v: (^($D/(#soa([dynamic]($T))))), i: (int), loc := (#caller_location)) {})\ng :: (proc{a, b, c})\n"
	case "/retained-generic-aggregate-capacity-duplicate/a.odin":
		text = "package p\na :: proc(x: [dynamic; $N]$T) {}\nb :: proc(x: [dynamic; 0]$U) {}\ng :: proc{a, b}\n"
	case "/retained-generic-aggregate-capacity-duplicate-wrapped/a.odin":
		text = "package p\na :: (proc(x: ([dynamic; ($N)]($T))) {})\nb :: (proc(x: ([dynamic; (0)]($U))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-aggregate-soa-duplicate/a.odin":
		text = "package p\na :: proc(x: #soa[2]$T) {}\nb :: proc(x: #soa[3]$U) {}\ng :: proc{a, b}\n"
	case "/retained-generic-aggregate-soa-duplicate-wrapped/a.odin":
		text = "package p\na :: (proc(x: (#soa([(2)]($T)))) {})\nb :: (proc(x: (#soa([(3)]($U)))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-named-result/a.odin":
		text = "package p\nwork :: proc(#no_alias a: ^$T/[dynamic]$E, loc := #caller_location) -> (res: E) #no_bounds_check {for {}}\n"
	case "/retained-generic-named-result-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias a: (^($T/([dynamic]($E)))), loc := (#caller_location)) -> (res: (E)) #no_bounds_check {for {}})\n"
	case "/retained-generic-named-result-duplicate/a.odin":
		text = "package p\nwork :: proc(x: $T) -> (x: T) {for {}}\n"
	case "/retained-generic-named-result-duplicate-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T)) -> (x: (T)) {for {}})\n"
	case "/retained-generic-named-result-blank/a.odin":
		text = "package p\nwork :: proc(x: $T) -> (_: T) {for {}}\n"
	case "/retained-generic-named-result-blank-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T)) -> (_: (T)) {for {}})\n"
	case "/retained-no-alias/a.odin":
		text = "package p\nwork :: proc(#no_alias p: ^int) {_ = p}\n"
	case "/retained-no-alias-wrapped/a.odin":
		text = "package p\nP :: (^int)\nwork :: (proc(#no_alias p: (P)) {_ = (p)})\n"
	case "/retained-no-alias-invalid/a.odin":
		text = "package p\nwork :: proc(#no_alias p: int) {}\n"
	case "/retained-no-alias-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias p: (int)) {})\n"
	case "/retained-generic-map/a.odin":
		text = "package p\nwork :: proc(m: ^$T/map[$K]$V) {}\n"
	case "/retained-generic-map-wrapped/a.odin":
		text = "package p\nwork :: (proc(m: (^($T/(map[($K)]($V))))) {})\n"
	case "/retained-generic-map-previous/a.odin":
		text = "package p\nwork :: proc(k: $K, m: map[K]$V) {}\n"
	case "/retained-generic-map-previous-wrapped/a.odin":
		text = "package p\nwork :: (proc(k: ($K), m: (map[(K)]($V))) {})\n"
	case "/retained-generic-map-invalid/a.odin":
		text = "package p\nwork :: proc(m: map[[]$K]$V) {}\n"
	case "/retained-generic-map-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(m: (map[([]($K))]($V))) {})\n"
	case "/retained-generic-map-shadow/a.odin":
		text = "package p\nK :: []int\nwork :: proc(m: map[K]$K) {}\n"
	case "/retained-generic-map-shadow-wrapped/a.odin":
		text = "package p\nK :: ([]int)\nwork :: (proc(m: (map[(K)]($K))) {})\n"
	case "/retained-generic-map-group/a.odin":
		text = "package p\na :: proc(x: ^$T/[dynamic]$E) {}\nb :: proc(x: ^$T/map[$K]$V) {}\nc :: proc(x: ^$T/#soa[dynamic]$E) {}\ng :: proc{a, b, c}\n"
	case "/retained-generic-map-group-wrapped/a.odin":
		text = "package p\na :: (proc(x: (^($T/([dynamic]($E))))) {})\nb :: (proc(x: (^($T/(map[($K)]($V))))) {})\nc :: (proc(x: (^($T/(#soa([dynamic]($E)))))) {})\ng :: (proc{a, b, c})\n"
	case "/retained-generic-map-group-duplicate/a.odin":
		text = "package p\na :: proc(x: map[$K]$V) {}\nb :: proc(x: map[$Q]$T) {}\ng :: proc{a, b}\n"
	case "/retained-generic-map-group-duplicate-wrapped/a.odin":
		text = "package p\na :: (proc(x: (map[($K)]($V))) {})\nb :: (proc(x: (map[($Q)]($T))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-map-group-value/a.odin":
		text = "package p\na :: proc(x: map[$K]$V) {}\nb :: proc(x: map[$Q]^$T) {}\ng :: proc{a, b}\n"
	case "/retained-generic-map-group-value-wrapped/a.odin":
		text = "package p\na :: (proc(x: (map[($K)]($V))) {})\nb :: (proc(x: (map[($Q)](^($T)))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-enum-result/a.odin":
		text = "package p\nStatus :: enum u8 {Ok}\nwork :: proc(x: $T) -> Status {for {}}\n"
	case "/retained-generic-enum-result-wrapped/a.odin":
		text = "package p\nStatus :: (enum (u8) {Ok})\nwork :: (proc(x: ($T)) -> (Status) {for {}})\n"
	case "/retained-concrete-group/a.odin":
		text = "package p\nStatus :: enum u8 {Ok}\np :: proc(ptr: rawptr, a := context.allocator, loc := #caller_location) -> Status {for {}}\ng :: proc{p}\n"
	case "/retained-concrete-group-wrapped/a.odin":
		text = "package p\nStatus :: (enum (u8) {Ok})\np :: (proc(ptr: (rawptr), a := (context.allocator), loc := (#caller_location)) -> (Status) {for {}})\ng :: (proc{p})\n"
	case "/retained-concrete-group-distinct/a.odin":
		text = "package p\np :: proc(ptr: rawptr, a := context.allocator) {}\nq :: proc(ptr: ^int, a := context.allocator) {}\ng :: proc{p, q}\n"
	case "/retained-concrete-group-distinct-wrapped/a.odin":
		text = "package p\np :: (proc(ptr: (rawptr), a := (context.allocator)) {})\nq :: (proc(ptr: (^int), a := (context.allocator)) {})\ng :: (proc{p, q})\n"
	case "/retained-concrete-group-duplicate/a.odin":
		text = "package p\np :: proc(ptr: rawptr, a := context.allocator) {}\nq :: proc(ptr: rawptr, a := context.allocator) {}\ng :: proc{p, q}\n"
	case "/retained-concrete-group-duplicate-wrapped/a.odin":
		text = "package p\np :: (proc(ptr: (rawptr), a := (context.allocator)) {})\nq :: (proc(ptr: (rawptr), a := (context.allocator)) {})\ng :: (proc{p, q})\n"
	case "/retained-generic-context-default/a.odin":
		text = "package p\nwork :: proc(x: $T, allocator := context.allocator) {}\n"
	case "/retained-generic-context-default-wrapped/a.odin":
		text = "package p\nwork :: (proc \"odin\" (x: ($T), allocator := (context.allocator)) {})\n"
	case "/retained-generic-contextless-default/a.odin":
		text = "package p\nwork :: proc \"contextless\" (x: $T, allocator := context.allocator) {}\n"
	case "/retained-generic-contextless-default-wrapped/a.odin":
		text = "package p\nwork :: (proc \"contextless\" (x: ($T), allocator := (context.allocator)) {})\n"
	case "/retained-generic-optional-alloc/a.odin":
		text = "package p\nimport \"base:runtime\"\nwork :: proc(x: $T) -> (res: T, err: runtime.Allocator_Error) #optional_allocator_error {return}\n"
	case "/retained-optional-forward/a.odin":
		text = "package p\nimport \"base:runtime\"\nboolean :: proc \"contextless\" () -> (int, bool) #optional_ok {return 7, true}\nboolean_forward :: proc \"contextless\" () -> (int, bool) #optional_ok {return boolean()}\nallocation :: proc \"contextless\" () -> (res: int, err: runtime.Allocator_Error) #optional_allocator_error {return}\nallocation_forward :: proc \"contextless\" () -> (int, runtime.Allocator_Error) #optional_allocator_error {return allocation()}\n"
	case "/retained-optional-forward-wrapped/a.odin":
		text = "package p\nimport \"base:runtime\"\nboolean :: (proc \"contextless\" () -> ((int), (bool)) #optional_ok {return (7), (true)})\nboolean_forward :: (proc \"contextless\" () -> ((int), (bool)) #optional_ok {return ((boolean)())})\nallocation :: (proc \"contextless\" () -> (res:(int), err:(runtime.Allocator_Error)) #optional_allocator_error {return})\nallocation_forward :: (proc \"contextless\" () -> ((int), (runtime.Allocator_Error)) #optional_allocator_error {return ((allocation)())})\n"
	case "/retained-generic-optional-alloc-wrapped/a.odin":
		text = "package p\nimport \"base:runtime\"\nwork :: (proc(x: ($T)) -> (res: (T), err: (runtime.Allocator_Error)) #optional_allocator_error {return})\n"
	case "/retained-generic-optional-bool/a.odin":
		text = "package p\nwork :: proc(x: $T) -> (res: int, ok: T) #optional_ok {return}\n"
	case "/retained-generic-optional-bool-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T)) -> (res: (int), ok: (T)) #optional_ok {return})\n"
	case "/retained-generic-optional-wrong/a.odin":
		text = "package p\nwork :: proc(x: $T) -> (res: T, err: int) #optional_allocator_error {return}\n"
	case "/retained-generic-optional-wrong-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T)) -> (res: (T), err: (int)) #optional_allocator_error {return})\n"
	case "/retained-generic-optional-typeid/a.odin":
		text = "package p\nwork :: proc($T: typeid) -> (res: int, ok: T) #optional_ok {return}\n"
	case "/retained-generic-optional-typeid-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid) -> (res: (int), ok: (T)) #optional_ok {return})\n"
	case "/retained-specialized-typeid/a.odin":
		text = "package p\nwork :: proc($T: typeid/[]$E) -> (T, E) {for {}}\n"
	case "/retained-specialized-typeid-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid/([]($E))) -> ((T), (E)) {for {}})\n"
	case "/retained-specialized-typeid-optional/a.odin":
		text = "package p\nwork :: proc($T: typeid/[]$E) -> (x: E, ok: T) #optional_ok {return}\n"
	case "/retained-specialized-typeid-optional-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid/([]($E))) -> (x: (E), ok: (T)) #optional_ok {return})\n"
	case "/retained-specialized-typeid-self/a.odin":
		text = "package p\nwork :: proc($T: typeid/[]T) {}\n"
	case "/retained-specialized-typeid-self-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid/([](T))) {})\n"
	case "/retained-specialized-typeid-duplicate/a.odin":
		text = "package p\nwork :: proc($T: typeid/[]$E, x: $E) {}\n"
	case "/retained-specialized-typeid-duplicate-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: typeid/([]($E)), x: ($E)) {})\n"
	case "/retained-specialized-typeid-parenthesized/a.odin":
		text = "package p\nwork :: proc($T: (typeid/[]$E)) -> T {for {}}\n"
	case "/retained-specialized-typeid-parenthesized-wrapped/a.odin":
		text = "package p\nwork :: (proc($T: ((typeid/([]($E))))) -> (T) {for {}})\n"
	case "/retained-concrete-any-int/a.odin":
		text = "package p\nwork :: proc(#any_int n: int) {_ = n}\n"
	case "/retained-concrete-any-int-wrapped/a.odin":
		text = "package p\nCount :: distinct int\nwork :: (proc(#any_int n: (Count)) {_ = (n)})\n"
	case "/retained-concrete-any-int-invalid/a.odin":
		text = "package p\nwork :: proc(#any_int n: bool) {}\n"
	case "/retained-concrete-any-int-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(#any_int n: (bool)) {})\n"
	case "/retained-specialized-typeid-group/a.odin":
		text = "package p\na :: proc($T: typeid/[]$E) {}\nb :: proc($U: typeid/[dynamic]$F) {}\ng :: proc{a, b}\n"
	case "/retained-specialized-typeid-group-wrapped/a.odin":
		text = "package p\na :: (proc($T: typeid/([]($E))) {})\nb :: (proc($U: typeid/([dynamic]($F))) {})\ng :: (proc{a, b})\n"
	case "/retained-specialized-typeid-group-duplicate/a.odin":
		text = "package p\na :: proc($T: typeid/[]$E) {}\nb :: proc($U: typeid/[]$F) {}\ng :: proc{a, b}\n"
	case "/retained-specialized-typeid-group-duplicate-wrapped/a.odin":
		text = "package p\na :: (proc($T: typeid/([]($E))) {})\nb :: (proc($U: typeid/([]($F))) {})\ng :: (proc{a, b})\n"
	case "/retained-specialized-typeid-group-mixed/a.odin":
		text = "package p\na :: proc($T: typeid) {}\nb :: proc($U: typeid/[]$F) {}\ng :: proc{a, b}\n"
	case "/retained-specialized-typeid-group-mixed-wrapped/a.odin":
		text = "package p\na :: (proc($T: (typeid)) {})\nb :: (proc($U: typeid/([]($F))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-no-broadcast/a.odin":
		text = "package p\nwork :: proc(x: $T, #no_broadcast y: T) {}\n"
	case "/retained-generic-no-broadcast-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T), #no_broadcast y: (T)) {})\n"
	case "/retained-generic-no-broadcast-value/a.odin":
		text = "package p\nwork :: proc(#no_broadcast $n: int, x: $T) {}\n"
	case "/retained-generic-no-broadcast-value-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_broadcast $n: (int), x: ($T)) {})\n"
	case "/retained-generic-no-broadcast-invalid/a.odin":
		text = "package p\nwork :: proc(#no_broadcast $T: typeid, x: $U) {}\n"
	case "/retained-generic-no-broadcast-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_broadcast $T: (typeid), x: ($U)) {})\n"
	case "/retained-generic-no-broadcast-group/a.odin":
		text = "package p\na :: proc(x: $T, #no_broadcast y: T) {}\nb :: proc(x: $U, y: U) {}\ng :: proc{a, b}\n"
	case "/retained-generic-no-broadcast-group-wrapped/a.odin":
		text = "package p\na :: (proc(x: ($T), #no_broadcast y: (T)) {})\nb :: (proc(x: ($U), y: (U)) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-variadic/a.odin":
		text = "package p\nwork :: proc(x: $T, #no_broadcast args: ..T, loc := #caller_location) {}\n"
	case "/retained-generic-variadic-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T), #no_broadcast args: ..(T), loc := (#caller_location)) {})\n"
	case "/retained-generic-variadic-invalid/a.odin":
		text = "package p\nwork :: proc(x: $T, args: ..T = nil) {}\n"
	case "/retained-generic-variadic-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(x: ($T), args: ..(T) = (nil)) {})\n"
	case "/retained-generic-variadic-group/a.odin":
		text = "package p\na :: proc(x: $T, args: ..T) {}\nb :: proc(x: $U, args: []U) {}\ng :: proc{a, b}\n"
	case "/retained-generic-variadic-group-wrapped/a.odin":
		text = "package p\na :: (proc(x: ($T), args: ..(T)) {})\nb :: (proc(x: ($U), args: ([](U))) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-variadic-group-distinct/a.odin":
		text = "package p\na :: proc(x: $T, #no_broadcast args: ..T, loc := #caller_location) {}\nb :: proc(x: $U, args: []int, loc := #caller_location) {}\ng :: proc{a, b}\n"
	case "/retained-generic-variadic-group-distinct-wrapped/a.odin":
		text = "package p\na :: (proc(x: ($T), #no_broadcast args: ..(T), loc := (#caller_location)) {})\nb :: (proc(x: ($U), args: ([](int)), loc := (#caller_location)) {})\ng :: (proc{a, b})\n"
	case "/retained-generic-bit-set/a.odin":
		text = "package p\nwork :: proc(s: $S/bit_set[$E; $U]) {}\n"
	case "/retained-generic-bit-set-wrapped/a.odin":
		text = "package p\nwork :: (proc(s: ($S/(bit_set[($E); ($U)]))) {})\n"
	case "/retained-generic-bit-set-ignored/a.odin":
		text = "package p\nwork :: proc(s: $S/bit_set[$E; Missing]) {}\n"
	case "/retained-generic-bit-set-ignored-wrapped/a.odin":
		text = "package p\nwork :: (proc(s: ($S/(bit_set[($E); (Missing)]))) {})\n"
	case "/retained-generic-bit-set-unbound/a.odin":
		text = "package p\nwork :: proc(s: $S/bit_set[$E; $U], y: U) {}\n"
	case "/retained-generic-bit-set-unbound-wrapped/a.odin":
		text = "package p\nwork :: (proc(s: ($S/(bit_set[($E); ($U)])), y: (U)) {})\n"
	case "/retained-generic-bit-set-invalid/a.odin":
		text = "package p\nwork :: proc(s: bit_set[int; $U], x: $T) {}\n"
	case "/retained-generic-bit-set-invalid-wrapped/a.odin":
		text = "package p\nwork :: (proc(s: (bit_set[(int); ($U)]), x: ($T)) {})\n"
	case "/retained-caller-expression/a.odin":
		text = "package p\nwork :: proc(#no_alias p: ^int, cond: bool, msg := #caller_expression(cond)) {_ = p; _ = msg}\n"
	case "/retained-caller-expression-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias p: (^int), cond: (bool), msg := (#caller_expression(cond))) {_ = (p); _ = (msg)})\n"
	case "/retained-caller-expression-empty/a.odin":
		text = "package p\nwork :: proc(#no_alias p: ^int, msg := #caller_expression) {_ = p; _ = msg}\n"
	case "/retained-caller-expression-empty-wrapped/a.odin":
		text = "package p\nwork :: (proc(#no_alias p: (^int), msg := (#caller_expression())) {_ = (p); _ = (msg)})\n"
	case "/retained-caller-expression-future/a.odin":
		text = "package p\nwork :: proc(msg := #caller_expression(later), later := 1) {}\n"
	case "/retained-caller-expression-future-wrapped/a.odin":
		text = "package p\nwork :: (proc(msg := (#caller_expression(later)), later := (1)) {})\n"
	case "/retained-caller-expression-argument/a.odin":
		text = "package p\nwork :: proc(cond: bool, msg := #caller_expression((cond))) {}\n"
	case "/retained-caller-expression-argument-wrapped/a.odin":
		text = "package p\nwork :: (proc(cond: (bool), msg := (#caller_expression((cond)))) {})\n"
	case "/retained-thread-local/a.odin":
		text = "package p\n@thread_local value: int\n"
	case "/retained-thread-local-wrapped/a.odin":
		text = "package p\nwhen true {@(private, thread_local = (\"localexec\")) value: (int)}\n"
	case "/retained-thread-local-invalid/a.odin":
		text = "package p\n@(thread_local = \"invalid\") value: int\n"
	case "/retained-thread-local-init/a.odin":
		text = "package p\n@thread_local value := 3\n"
	case "/retained-when-type/a.odin":
		text = "package p\nwhen true {Item :: struct {value: int}} else {Item :: struct {value: Missing}}\n"
	case "/retained-when-type-wrapped/a.odin":
		text = "package p\nwhen (false) {Item :: struct {value: bool}} else {Item :: (struct {value: int})}\n"
	case "/retained-when-type-attribute/a.odin":
		text = "package p\nwhen true {@unknown Item :: struct {value: int}}\n"
	case "/retained-when-type-missing/a.odin":
		text = "package p\nwhen true {Item :: struct {value: Missing}}\n"
	case "/retained-context-default/a.odin":
		text = "package p\nwork :: proc(x := context.allocator) {}\n"
	case "/retained-context-default-wrapped/a.odin":
		text = "package p\nwork :: proc \"odin\" (x: int = (context.allocator)) {}\n"
	case "/retained-context-default-contextless/a.odin":
		text = "package p\nwork :: proc \"contextless\" (x := context.allocator) {}\n"
	case "/retained-default-parameter/a.odin":
		text = "package p\nwork :: proc(x: int, y := x) {}\n"
	case "/retained-default-expression/a.odin":
		text = "package p\ng: int\nwork :: proc(y := g + 1) {}\n"
	case "/retained-context-default-nested/a.odin":
		text = "package p\nwork :: proc(f: proc \"contextless\" (x := context.allocator)) {}\n"
	case "/retained-context-result-default/a.odin":
		text = "package p\nwork :: proc() -> (x := context) {return}\n"
	case "/retained-disabled-false/a.odin":
		text = "package p\n@(disabled=false) work :: proc() {}\n"
	case "/retained-disabled-wrapped/a.odin":
		text = "package p\nFlag :: false\n@(private, disabled=(Flag)) work :: (proc() {})\n"
	case "/retained-disabled-true/a.odin":
		text = "package p\n@(disabled=true) work :: proc() {}\n"
	case "/retained-disabled-result/a.odin":
		text = "package p\n@(disabled=false) work :: proc() -> int {return 1}\n"
	case "/retained-disabled-runtime/a.odin":
		text = "package p\n"
	case "/retained-location-default/b.odin", "/retained-location-default-wrapped/b.odin",
	     "/retained-location-wrong/b.odin", "/retained-location-outside/b.odin",
	     "/retained-location-inferred/b.odin", "/retained-location-inferred-wrapped/b.odin",
	     "/retained-location-inferred-nil/b.odin", "/retained-constant-set/b.odin",
	     "/retained-constant-set-wrapped/b.odin", "/retained-constant-set-range/b.odin",
	     "/retained-constant-set-bounds/b.odin", "/retained-constant-set-or/b.odin",
	     "/retained-subtarget/b.odin", "/retained-subtarget-wrapped/b.odin",
	     "/retained-opt-minimal/b.odin", "/retained-opt-none/b.odin",
	     "/retained-require-results/b.odin", "/retained-require-results-wrapped/b.odin",
	     "/retained-inline-conditional/b.odin", "/retained-inline-conditional-wrapped/b.odin",
	     "/retained-require-conditions/b.odin", "/retained-require-conditions-wrapped/b.odin",
	     "/retained-require-void/b.odin", "/retained-require-extra/b.odin",
	     "/retained-import-alias/b.odin", "/retained-import-alias-wrapped/b.odin",
	     "/retained-import-alias-value/b.odin", "/retained-import-alias-value-wrapped/b.odin",
	     "/retained-import-alias-conditional/b.odin", "/retained-import-alias-conditional-wrapped/b.odin",
	     "/retained-integer-conversion/b.odin", "/retained-integer-conversion-wrapped/b.odin",
	     "/retained-integer-conversion-overflow/b.odin", "/retained-integer-conversion-overflow-wrapped/b.odin",
	     "/retained-selected-procedure/b.odin", "/retained-selected-procedure-wrapped/b.odin",
	     "/retained-selected-procedure-body/b.odin", "/retained-selected-procedure-body-wrapped/b.odin",
	     "/retained-lifecycle/b.odin", "/retained-lifecycle-wrapped/b.odin",
	     "/retained-lifecycle-parameter/b.odin", "/retained-lifecycle-parameter-wrapped/b.odin",
	     "/retained-deferred-procedure/b.odin", "/retained-deferred-procedure-wrapped/b.odin",
	     "/retained-deferred-procedure-call/b.odin", "/retained-deferred-procedure-call-wrapped/b.odin",
	     "/retained-deferred-procedure-mismatch/b.odin", "/retained-deferred-procedure-mismatch-wrapped/b.odin",
	     "/retained-record-pattern-box/b.odin", "/retained-record-pattern-box-wrapped/b.odin",
	     "/retained-record-pattern-pair/b.odin", "/retained-record-pattern-pair-wrapped/b.odin",
	     "/retained-record-pattern-value/b.odin", "/retained-record-pattern-value-wrapped/b.odin",
	     "/retained-record-pattern-few/b.odin", "/retained-record-pattern-few-wrapped/b.odin",
	     "/retained-record-pattern-many/b.odin", "/retained-record-pattern-many-wrapped/b.odin",
	     "/retained-record-pattern-value-for-type/b.odin", "/retained-record-pattern-value-for-type-wrapped/b.odin",
	     "/retained-record-pattern-type-for-value/b.odin", "/retained-record-pattern-type-for-value-wrapped/b.odin",
	     "/retained-record-pattern-box-call/b.odin", "/retained-record-pattern-box-call-wrapped/b.odin",
	     "/retained-record-pattern-pair-call/b.odin", "/retained-record-pattern-pair-call-wrapped/b.odin",
	     "/retained-record-pattern-value-call/b.odin", "/retained-record-pattern-value-call-wrapped/b.odin",
	     "/retained-record-pattern-duplicate/b.odin", "/retained-record-pattern-duplicate-wrapped/b.odin",
	     "/retained-record-pattern-prior/b.odin", "/retained-record-pattern-prior-wrapped/b.odin",
	     "/retained-record-pattern-named/b.odin", "/retained-record-pattern-named-wrapped/b.odin",
	     "/retained-procedure-link/b.odin", "/retained-procedure-link-wrapped/b.odin",
	     "/retained-procedure-require-false/b.odin", "/retained-procedure-require-false-wrapped/b.odin",
	     "/retained-procedure-link-reserved/b.odin", "/retained-procedure-link-reserved-wrapped/b.odin",
	     "/retained-procedure-link-duplicate/b.odin", "/retained-procedure-link-duplicate-wrapped/b.odin",
	     "/retained-procedure-require-invalid/b.odin", "/retained-procedure-require-invalid-wrapped/b.odin",
	     "/retained-procedure-export/b.odin", "/retained-procedure-export-wrapped/b.odin",
	     "/retained-procedure-link-affixes/b.odin", "/retained-procedure-link-affixes-wrapped/b.odin",
	     "/retained-procedure-link-conflict/b.odin", "/retained-procedure-link-conflict-wrapped/b.odin",
	     "/retained-procedure-require-inline/b.odin", "/retained-procedure-require-inline-wrapped/b.odin",
	     "/retained-no-instrumentation/b.odin", "/retained-no-instrumentation-wrapped/b.odin",
	     "/retained-instrumentation-enabled/b.odin", "/retained-instrumentation-enabled-wrapped/b.odin",
	     "/retained-instrumentation-invalid/b.odin", "/retained-instrumentation-invalid-wrapped/b.odin",
	     "/retained-instrumentation-required/b.odin", "/retained-instrumentation-required-wrapped/b.odin",
	     "/retained-instrumentation-call/b.odin", "/retained-instrumentation-call-wrapped/b.odin",
	     "/retained-separate-modules/b.odin", "/retained-separate-modules-wrapped/b.odin",
	     "/retained-separate-modules-wasm/b.odin", "/retained-separate-modules-wasm-wrapped/b.odin",
	     "/retained-f16/b.odin", "/retained-f16-wrapped/b.odin",
	     "/retained-f16-wasm/b.odin", "/retained-f16-wasm-wrapped/b.odin",
	     "/retained-private-type-alias/b.odin", "/retained-private-type-alias-wrapped/b.odin",
	     "/retained-private-type-alias-selected/b.odin", "/retained-private-type-alias-selected-wrapped/b.odin",
	     "/retained-private-type-alias-unknown/b.odin", "/retained-private-type-alias-unknown-wrapped/b.odin",
	     "/retained-procedure-optimization/b.odin", "/retained-procedure-optimization-wrapped/b.odin",
	     "/retained-procedure-optimization-none/b.odin", "/retained-procedure-optimization-none-wrapped/b.odin",
	     "/retained-procedure-optimization-inline/b.odin", "/retained-procedure-optimization-inline-wrapped/b.odin",
	     "/retained-procedure-optimization-invalid/b.odin", "/retained-procedure-optimization-invalid-wrapped/b.odin",
	     "/retained-private-constructed-simd/b.odin", "/retained-private-constructed-simd-wrapped/b.odin",
	     "/retained-private-constructed-record/b.odin", "/retained-private-constructed-record-wrapped/b.odin",
	     "/retained-private-constructed-enum/b.odin", "/retained-private-constructed-enum-wrapped/b.odin",
	     "/retained-private-constructed-selected/b.odin", "/retained-private-constructed-selected-wrapped/b.odin",
	     "/retained-private-constructed-unknown/b.odin", "/retained-private-constructed-unknown-wrapped/b.odin",
	     "/retained-constant-compound-sequence/b.odin", "/retained-constant-compound-sequence-wrapped/b.odin",
	     "/retained-constant-compound-short/b.odin", "/retained-constant-compound-short-wrapped/b.odin",
	     "/retained-constant-compound-over/b.odin", "/retained-constant-compound-over-wrapped/b.odin",
	     "/retained-target-feature-private/b.odin", "/retained-target-feature-private-wrapped/b.odin",
	     "/retained-target-feature-call/b.odin", "/retained-target-feature-call-wrapped/b.odin",
	     "/retained-target-feature-disabled/b.odin", "/retained-target-feature-disabled-wrapped/b.odin",
	     "/retained-target-feature-generic/b.odin", "/retained-target-feature-generic-wrapped/b.odin",
	     "/retained-target-feature-generic-call/b.odin", "/retained-target-feature-generic-call-wrapped/b.odin",
	     "/retained-target-feature-generic-invalid/b.odin", "/retained-target-feature-generic-invalid-wrapped/b.odin",
	     "/retained-generic-simd-signature/b.odin", "/retained-generic-simd-signature-wrapped/b.odin",
	     "/retained-no-sanitize-generic/b.odin", "/retained-no-sanitize-generic-wrapped/b.odin",
	     "/retained-no-sanitize-procedure/b.odin", "/retained-no-sanitize-procedure-wrapped/b.odin",
	     "/retained-no-sanitize-value/b.odin", "/retained-no-sanitize-value-wrapped/b.odin",
	     "/retained-no-sanitize-missing/b.odin", "/retained-no-sanitize-missing-wrapped/b.odin",
	     "/retained-directive-statement/b.odin", "/retained-directive-statement-wrapped/b.odin",
	     "/retained-directive-transformed/b.odin", "/retained-directive-transformed-wrapped/b.odin",
	     "/retained-body-convention/b.odin", "/retained-body-convention-wrapped/b.odin",
	     "/retained-file-no-instrumentation/b.odin", "/retained-file-no-instrumentation-wrapped/b.odin",
	     "/retained-file-instrumentation-override/b.odin", "/retained-file-instrumentation-override-wrapped/b.odin",
	     "/retained-context-init/b.odin", "/retained-context-init-wrapped/b.odin",
	     "/retained-context-infer/b.odin", "/retained-context-infer-wrapped/b.odin",
	     "/retained-if-init/b.odin", "/retained-if-init-wrapped/b.odin",
	     "/retained-required-exit/b.odin", "/retained-required-exit-wrapped/b.odin",
	     "/retained-context-before/b.odin", "/retained-context-before-wrapped/b.odin",
	     "/retained-context-nested/b.odin", "/retained-context-nested-wrapped/b.odin",
	     "/retained-foreign-pending-body/b.odin", "/retained-foreign-pending-body-wrapped/b.odin",
	     "/retained-body-signature/b.odin", "/retained-body-signature-wrapped/b.odin",
	     "/retained-body-signature-missing/b.odin", "/retained-body-signature-missing-wrapped/b.odin",
	     "/retained-nil-comparison/b.odin", "/retained-nil-comparison-wrapped/b.odin",
	     "/retained-nil-return/b.odin", "/retained-nil-return-wrapped/b.odin",
	     "/retained-nil-return-invalid/b.odin", "/retained-nil-return-invalid-wrapped/b.odin",
	     "/retained-local-inferred/b.odin", "/retained-local-inferred-wrapped/b.odin",
	     "/retained-local-empty-union/b.odin", "/retained-local-empty-union-wrapped/b.odin",
	     "/retained-runtime-cast/b.odin", "/retained-runtime-cast-wrapped/b.odin",
	     "/retained-cast-comparison/b.odin", "/retained-cast-comparison-wrapped/b.odin",
	     "/retained-runtime-transmute/b.odin", "/retained-runtime-transmute-wrapped/b.odin",
	     "/retained-runtime-transmute-tagged/b.odin", "/retained-runtime-transmute-tagged-wrapped/b.odin",
	     "/retained-runtime-transmute-invalid/b.odin", "/retained-runtime-transmute-invalid-wrapped/b.odin",
	     "/retained-runtime-equality/b.odin", "/retained-runtime-equality-wrapped/b.odin",
	     "/retained-runtime-equality-invalid/b.odin", "/retained-runtime-equality-invalid-wrapped/b.odin",
	     "/retained-runtime-composite/b.odin", "/retained-runtime-composite-wrapped/b.odin",
	     "/retained-runtime-composite-invalid/b.odin", "/retained-runtime-composite-invalid-wrapped/b.odin",
	     "/retained-local-uninitialized/b.odin", "/retained-local-uninitialized-wrapped/b.odin",
	     "/retained-local-type/b.odin", "/retained-local-type-wrapped/b.odin",
	     "/retained-pointer-assignment/b.odin", "/retained-pointer-assignment-wrapped/b.odin",
	     "/retained-pointer-parameter-assign/b.odin", "/retained-pointer-parameter-assign-wrapped/b.odin",
	     "/retained-field-assignment/b.odin", "/retained-field-assignment-wrapped/b.odin",
	     "/retained-bit-field-write/b.odin", "/retained-bit-field-write-wrapped/b.odin",
	     "/retained-diverging-body/b.odin", "/retained-diverging-body-wrapped/b.odin",
	     "/retained-diverging-fallthrough/b.odin", "/retained-diverging-fallthrough-wrapped/b.odin",
	     "/retained-diverging-return/b.odin", "/retained-diverging-return-wrapped/b.odin",
	     "/retained-discard-call/b.odin", "/retained-discard-call-wrapped/b.odin",
	     "/retained-discard-call-required/b.odin", "/retained-discard-call-required-wrapped/b.odin",
	     "/retained-discard-call-transformed/b.odin", "/retained-discard-call-transformed-wrapped/b.odin",
	     "/retained-discard-call-when/b.odin", "/retained-discard-call-when-wrapped/b.odin",
	     "/retained-discard-call-auto/b.odin", "/retained-discard-call-auto-wrapped/b.odin",
	     "/retained-convention-call/b.odin", "/retained-convention-call-wrapped/b.odin",
	     "/retained-intrinsic-statement/b.odin", "/retained-intrinsic-statement-wrapped/b.odin",
	     "/retained-pointer-cast/b.odin", "/retained-pointer-cast-wrapped/b.odin",
	     "/retained-pointer-cast-invalid/b.odin", "/retained-pointer-cast-invalid-wrapped/b.odin",
	     "/retained-compound-field/b.odin", "/retained-compound-field-wrapped/b.odin",
	     "/retained-compound-field-zero/b.odin", "/retained-compound-field-zero-wrapped/b.odin",
	     "/retained-cstring-cast/b.odin", "/retained-cstring-cast-wrapped/b.odin",
	     "/retained-cstring-cast-invalid/b.odin", "/retained-cstring-cast-invalid-wrapped/b.odin",
	     "/retained-cstring-cast-constant/b.odin", "/retained-cstring-cast-constant-wrapped/b.odin",
	     "/retained-multi-inferred/b.odin", "/retained-multi-inferred-wrapped/b.odin",
	     "/retained-multi-empty-union/b.odin", "/retained-multi-empty-union-wrapped/b.odin",
	     "/retained-caller-capture/b.odin", "/retained-caller-capture-wrapped/b.odin",
	     "/retained-caller-index/b.odin", "/retained-caller-index-wrapped/b.odin",
	     "/retained-multipointer-slice/b.odin", "/retained-multipointer-slice-wrapped/b.odin",
	     "/retained-multipointer-negative/b.odin", "/retained-multipointer-negative-wrapped/b.odin",
	     "/retained-multipointer-reversed/b.odin", "/retained-multipointer-reversed-wrapped/b.odin",
	     "/retained-multipointer-index/b.odin", "/retained-multipointer-index-wrapped/b.odin",
	     "/retained-multipointer-index-negative/b.odin", "/retained-multipointer-index-negative-wrapped/b.odin",
	     "/retained-cold-procedure/b.odin", "/retained-cold-procedure-wrapped/b.odin",
	     "/retained-cold-invalid/b.odin", "/retained-cold-invalid-wrapped/b.odin",
	     "/retained-local-bodyless/b.odin", "/retained-local-bodyless-wrapped/b.odin",
	     "/retained-nil-comparison-invalid/b.odin", "/retained-nil-comparison-invalid-wrapped/b.odin",
	     "/retained-nil-comparison-ordered/b.odin", "/retained-nil-comparison-ordered-wrapped/b.odin",
	     "/retained-probe-unnamed/b.odin", "/retained-probe-unnamed-wrapped/b.odin",
	     "/retained-probe-shared/b.odin", "/retained-probe-shared-wrapped/b.odin",
	     "/retained-probe-exponent/b.odin", "/retained-probe-exponent-wrapped/b.odin",
	     "/retained-probe-fraction/b.odin", "/retained-probe-fraction-wrapped/b.odin",
	     "/retained-proc-alias/b.odin", "/retained-proc-alias-wrapped/b.odin",
	     "/retained-proc-alias-attribute/b.odin", "/retained-proc-no-bounds/b.odin",
	     "/retained-proc-no-bounds-wrapped/b.odin", "/retained-proc-bounds-override/b.odin",
	     "/retained-proc-bounds-tag/b.odin", "/retained-proc-global-no-bounds/b.odin",
	     "/retained-proc-nested-bounds/b.odin", "/retained-builtin-alias/b.odin",
	     "/retained-builtin-alias-wrapped/b.odin", "/retained-builtin-alias-attribute/b.odin",
	     "/retained-builtin-alias-local/b.odin", "/retained-builtin-alias-local-wrapped/b.odin",
	     "/retained-generic-type-parameter/b.odin", "/retained-generic-type-parameter-wrapped/b.odin",
	     "/retained-builtin-alias-unknown-call/b.odin", "/retained-private-proc/b.odin",
	     "/retained-private-proc-wrapped/b.odin", "/retained-private-proc-required/b.odin",
	     "/retained-diverging/b.odin", "/retained-diverging-wrapped/b.odin", "/retained-diverging-required/b.odin",
	     "/retained-private-var/b.odin", "/retained-private-var-wrapped/b.odin", "/retained-private-var-unknown/b.odin",
	     "/retained-inline/b.odin", "/retained-inline-wrapped/b.odin", "/retained-inline-conflict/b.odin",
	     "/retained-inline-runtime/b.odin", "/retained-inline-local/b.odin", "/retained-inline-local-wrapped/b.odin",
	     "/retained-inline-call/b.odin", "/retained-inline-call-wrapped/b.odin", "/retained-inline-call-conflict/b.odin",
	     "/retained-inline-call-conflict-wrapped/b.odin", "/retained-assertion-multi/b.odin",
	     "/retained-assertion-multi-wrapped/b.odin", "/retained-assertion-union/b.odin",
	     "/retained-assertion-union-wrapped/b.odin", "/retained-empty-slice/b.odin",
	     "/retained-empty-slice-wrapped/b.odin", "/retained-any-slice-constant/b.odin",
	     "/retained-any-slice-constant-wrapped/b.odin", "/retained-simd-broadcast/b.odin",
	     "/retained-simd-broadcast-wrapped/b.odin", "/retained-simd-broadcast-invalid/b.odin",
	     "/retained-simd-broadcast-invalid-wrapped/b.odin", "/retained-group-slice/b.odin",
	     "/retained-group-slice-wrapped/b.odin", "/retained-group-slice-ambiguous/b.odin",
	     "/retained-group-slice-expression/b.odin", "/retained-group-slice-expression-wrapped/b.odin",
	     "/retained-group-common-hint/b.odin", "/retained-group-common-hint-wrapped/b.odin",
	     "/retained-group-hint-arity/b.odin", "/retained-group-hint-arity-wrapped/b.odin",
	     "/retained-group-deferred-selector/b.odin", "/retained-group-deferred-selector-wrapped/b.odin",
	     "/retained-group-slice-ambiguous-wrapped/b.odin", "/retained-group-slice-direct/b.odin",
	     "/retained-group-slice-rank/b.odin", "/retained-group-slice-rank-wrapped/b.odin",
	     "/retained-group-slice-rank-bound/b.odin", "/retained-group-slice-rank-bound-wrapped/b.odin",
	     "/retained-group-enum-constraint/b.odin", "/retained-group-enum-constraint-wrapped/b.odin",
	     "/retained-group-slice-string/b.odin", "/retained-group-slice-string-wrapped/b.odin",
	     "/retained-group-string-direct/b.odin",
	     "/retained-generic-deferred/b.odin",
	     "/retained-generic-deferred-wrapped/b.odin", "/retained-generic-deferred-missing/b.odin",
	     "/retained-generic-deferred-duplicate/b.odin", "/retained-generic-deferred-unknown/b.odin",
	     "/retained-generic-deferred-entry/b.odin", "/retained-generic-deferred-call/b.odin",
	     "/retained-generic-deferred-bad-value/b.odin", "/retained-thread-local/b.odin",
	     "/retained-generic-specialization-self/b.odin", "/retained-generic-specialization-self-wrapped/b.odin",
	     "/retained-generic-specialization-outer/b.odin", "/retained-generic-specialization-outer-wrapped/b.odin",
	     "/retained-generic-specialization-group/b.odin", "/retained-generic-specialization-group-wrapped/b.odin",
	     "/retained-generic-specialization-duplicate/b.odin", "/retained-generic-specialization-duplicate-wrapped/b.odin",
	     "/retained-generic-specialization-alias/b.odin", "/retained-generic-specialization-alias-wrapped/b.odin",
	     "/retained-generic-flagged/b.odin", "/retained-generic-flagged-wrapped/b.odin",
	     "/retained-generic-flagged-invalid/b.odin", "/retained-generic-flagged-shadow/b.odin",
	     "/retained-generic-flagged-invalid-wrapped/b.odin", "/retained-generic-flagged-shadow-wrapped/b.odin",
	     "/retained-generic-flagged-alias/b.odin", "/retained-generic-flagged-alias-wrapped/b.odin",
	     "/retained-generic-flagged-type-shadow/b.odin", "/retained-generic-flagged-type-shadow-wrapped/b.odin",
	     "/retained-generic-capacity/b.odin", "/retained-generic-capacity-wrapped/b.odin",
	     "/retained-generic-capacity-value/b.odin", "/retained-generic-capacity-value-wrapped/b.odin",
	     "/retained-generic-capacity-invalid/b.odin", "/retained-generic-capacity-invalid-wrapped/b.odin",
	     "/retained-generic-capacity-specialized/b.odin", "/retained-generic-capacity-specialized-wrapped/b.odin",
	     "/retained-generic-capacity-typeid/b.odin", "/retained-generic-capacity-typeid-wrapped/b.odin",
	     "/retained-generic-capacity-constrained/b.odin", "/retained-generic-capacity-constrained-wrapped/b.odin",
	     "/retained-generic-soa/b.odin", "/retained-generic-soa-wrapped/b.odin",
	     "/retained-generic-soa-previous/b.odin", "/retained-generic-soa-previous-wrapped/b.odin",
	     "/retained-generic-soa-concrete/b.odin", "/retained-generic-soa-concrete-wrapped/b.odin",
	     "/retained-generic-soa-typeid/b.odin", "/retained-generic-soa-typeid-wrapped/b.odin",
	     "/retained-generic-soa-fixed-capacity/b.odin", "/retained-generic-soa-fixed-capacity-wrapped/b.odin",
	     "/retained-generic-aggregate-group/b.odin", "/retained-generic-aggregate-group-wrapped/b.odin",
	     "/retained-generic-aggregate-capacity-duplicate/b.odin", "/retained-generic-aggregate-capacity-duplicate-wrapped/b.odin",
	     "/retained-generic-aggregate-soa-duplicate/b.odin", "/retained-generic-aggregate-soa-duplicate-wrapped/b.odin",
	     "/retained-generic-named-result/b.odin", "/retained-generic-named-result-wrapped/b.odin",
	     "/retained-generic-named-result-duplicate/b.odin", "/retained-generic-named-result-duplicate-wrapped/b.odin",
	     "/retained-generic-named-result-blank/b.odin", "/retained-generic-named-result-blank-wrapped/b.odin",
	     "/retained-no-alias/b.odin", "/retained-no-alias-wrapped/b.odin",
	     "/retained-no-alias-invalid/b.odin", "/retained-no-alias-invalid-wrapped/b.odin",
	     "/retained-generic-map/b.odin", "/retained-generic-map-wrapped/b.odin",
	     "/retained-generic-map-previous/b.odin", "/retained-generic-map-previous-wrapped/b.odin",
	     "/retained-generic-map-invalid/b.odin", "/retained-generic-map-invalid-wrapped/b.odin",
	     "/retained-generic-map-shadow/b.odin", "/retained-generic-map-shadow-wrapped/b.odin",
	     "/retained-generic-map-group/b.odin", "/retained-generic-map-group-wrapped/b.odin",
	     "/retained-generic-map-group-duplicate/b.odin", "/retained-generic-map-group-duplicate-wrapped/b.odin",
	     "/retained-generic-map-group-value/b.odin", "/retained-generic-map-group-value-wrapped/b.odin",
	     "/retained-generic-enum-result/b.odin", "/retained-generic-enum-result-wrapped/b.odin",
	     "/retained-concrete-group/b.odin", "/retained-concrete-group-wrapped/b.odin",
	     "/retained-concrete-group-distinct/b.odin", "/retained-concrete-group-distinct-wrapped/b.odin",
	     "/retained-concrete-group-duplicate/b.odin", "/retained-concrete-group-duplicate-wrapped/b.odin",
	     "/retained-generic-context-default/b.odin", "/retained-generic-context-default-wrapped/b.odin",
	     "/retained-generic-contextless-default/b.odin", "/retained-generic-contextless-default-wrapped/b.odin",
	     "/retained-generic-optional-alloc/b.odin", "/retained-generic-optional-alloc-wrapped/b.odin",
	     "/retained-optional-forward/b.odin", "/retained-optional-forward-wrapped/b.odin",
	     "/retained-generic-optional-bool/b.odin", "/retained-generic-optional-bool-wrapped/b.odin",
	     "/retained-generic-optional-wrong/b.odin", "/retained-generic-optional-wrong-wrapped/b.odin",
	     "/retained-generic-optional-typeid/b.odin", "/retained-generic-optional-typeid-wrapped/b.odin",
	     "/retained-specialized-typeid/b.odin", "/retained-specialized-typeid-wrapped/b.odin",
	     "/retained-specialized-typeid-optional/b.odin", "/retained-specialized-typeid-optional-wrapped/b.odin",
	     "/retained-specialized-typeid-self/b.odin", "/retained-specialized-typeid-self-wrapped/b.odin",
	     "/retained-specialized-typeid-duplicate/b.odin", "/retained-specialized-typeid-duplicate-wrapped/b.odin",
	     "/retained-specialized-typeid-parenthesized/b.odin", "/retained-specialized-typeid-parenthesized-wrapped/b.odin",
	     "/retained-concrete-any-int/b.odin", "/retained-concrete-any-int-wrapped/b.odin",
	     "/retained-concrete-any-int-invalid/b.odin", "/retained-concrete-any-int-invalid-wrapped/b.odin",
	     "/retained-specialized-typeid-group/b.odin", "/retained-specialized-typeid-group-wrapped/b.odin",
	     "/retained-specialized-typeid-group-duplicate/b.odin", "/retained-specialized-typeid-group-duplicate-wrapped/b.odin",
	     "/retained-specialized-typeid-group-mixed/b.odin", "/retained-specialized-typeid-group-mixed-wrapped/b.odin",
	     "/retained-generic-no-broadcast/b.odin", "/retained-generic-no-broadcast-wrapped/b.odin",
	     "/retained-generic-no-broadcast-value/b.odin", "/retained-generic-no-broadcast-value-wrapped/b.odin",
	     "/retained-generic-no-broadcast-invalid/b.odin", "/retained-generic-no-broadcast-invalid-wrapped/b.odin",
	     "/retained-generic-no-broadcast-group/b.odin", "/retained-generic-no-broadcast-group-wrapped/b.odin",
	     "/retained-generic-variadic/b.odin", "/retained-generic-variadic-wrapped/b.odin",
	     "/retained-generic-variadic-invalid/b.odin", "/retained-generic-variadic-invalid-wrapped/b.odin",
	     "/retained-generic-variadic-group/b.odin", "/retained-generic-variadic-group-wrapped/b.odin",
	     "/retained-generic-variadic-group-distinct/b.odin", "/retained-generic-variadic-group-distinct-wrapped/b.odin",
	     "/retained-generic-bit-set/b.odin", "/retained-generic-bit-set-wrapped/b.odin",
	     "/retained-generic-bit-set-ignored/b.odin", "/retained-generic-bit-set-ignored-wrapped/b.odin",
	     "/retained-generic-bit-set-unbound/b.odin", "/retained-generic-bit-set-unbound-wrapped/b.odin",
	     "/retained-generic-bit-set-invalid/b.odin", "/retained-generic-bit-set-invalid-wrapped/b.odin",
	     "/retained-caller-expression/b.odin", "/retained-caller-expression-wrapped/b.odin",
	     "/retained-caller-expression-empty/b.odin", "/retained-caller-expression-empty-wrapped/b.odin",
	     "/retained-caller-expression-future/b.odin", "/retained-caller-expression-future-wrapped/b.odin",
	     "/retained-caller-expression-argument/b.odin", "/retained-caller-expression-argument-wrapped/b.odin",
	     "/retained-thread-local-wrapped/b.odin", "/retained-thread-local-invalid/b.odin",
	     "/retained-thread-local-init/b.odin", "/retained-when-type/b.odin",
	     "/retained-when-type-wrapped/b.odin", "/retained-when-type-attribute/b.odin",
	     "/retained-when-type-missing/b.odin", "/retained-context-default/b.odin",
	     "/retained-context-default-wrapped/b.odin", "/retained-context-default-contextless/b.odin",
	     "/retained-default-parameter/b.odin", "/retained-default-expression/b.odin",
	     "/retained-context-default-nested/b.odin", "/retained-context-result-default/b.odin",
	     "/retained-disabled-false/b.odin", "/retained-disabled-wrapped/b.odin", "/retained-disabled-true/b.odin",
	     "/retained-disabled-result/b.odin", "/retained-disabled-runtime/b.odin":
		text = "package p\n"
	case "/retained-when-cross/a.odin":
		text = "package p\nwhen true { when enabled { selected :: true } }\nwhen true { enabled :: true }\nproof :: selected\n"
	case "/retained-when-inactive/a.odin":
		text = "package p\ngate :: enabled\nwhen true { when gate { selected :: true } }\nwhen false { enabled :: false } else { enabled :: true }\nproof :: selected\n"
	case "/retained-when-file/a.odin":
		text = "package p\ngate :: enabled\nwhen true { when gate { selected :: true } }\nproof :: selected\n"
	case "/retained-when-file/b.odin":
		text = "package p\nwhen false { enabled :: false } else { when true { enabled :: true } }\n"
	case "/retained-when-cycle/a.odin":
		text = "package p\nwhen enabled { selected :: true }\nwhen selected { enabled :: true }\n"
	case "/retained-when-missing/a.odin":
		text = "package p\nwhen missing { selected :: true }\n"
	case "/retained-when-cross/b.odin", "/retained-when-inactive/b.odin", "/retained-when-cycle/b.odin", "/retained-when-missing/b.odin":
		text = "package p\n"
	case "/retained-asm/a.odin":
		text = "package p\nx :: asm() {}\n"
	case "/retained-asm/b.odin":
		text = "package p\n"
	case "/retained-imaginary/a.odin":
		text = "package p\nvalue :: 1e+i\n"
	case "/retained-imaginary/b.odin":
		text = "package p\n"
	case "/retained-replay/a.odin":
		text = "package p\nA :: B\nB :: int\nmain :: proc() {}\n"
	case "/retained-replay-wrapped/a.odin":
		text = "package p\nA :: (B)\nB :: (int)\nmain :: proc() {}\n"
	case "/retained-replay/b.odin", "/retained-replay-wrapped/b.odin":
		text = "package p\n"
	case "/retained-generic-alias/a.odin":
		text = "package p\nQueue :: struct($T: typeid) {data: [dynamic]T}\nf :: proc(q: ^$Q/Queue($T), x: T) {}\na :: f\nb :: a\n"
	case "/retained-generic-alias-wrapped/a.odin":
		text = "package p\nQueue :: (struct($T: typeid) {data: ([dynamic](T))})\nf :: proc(q: (^(($Q/Queue($T)))), x: (T)) {}\na :: ((f))\nb :: ((a))\n"
	case "/retained-generic-alias/b.odin", "/retained-generic-alias-wrapped/b.odin":
		text = "package p\n"
	case "/retained-generic-alias-use/a.odin":
		text = "package p\nf :: proc(x: $T) -> T {return x}\na :: f\nmain :: proc() {a(1)}\n"
	case "/retained-generic-alias-use/b.odin":
		text = "package p\n"
	case "/retained-record-overload/a.odin":
		text = "package p\nQ :: struct($T:typeid) {x:T}\nf :: proc(q:^$X/Q($T),x:T) {}\ng :: proc(q:^$X/Q($T),x:..T) {}\nh :: proc{f,g}\n"
	case "/retained-record-overload-wrapped/a.odin":
		text = "package p\nQ :: (struct($T:typeid) {x:(T)})\nf :: proc(q:(^(($X/Q($T)))),x:(T)) {}\ng :: proc(q:(^(($X/Q($T)))),x:..(T)) {}\nh :: proc{f,g}\n"
	case "/retained-variadic-overload-duplicate/a.odin":
		text = "package p\nf :: proc(x:[]$T) {}\ng :: proc(x:..$T) {}\nh :: proc{f,g}\n"
	case "/retained-record-overload-duplicate/a.odin":
		text = "package p\nQ :: struct($T:typeid) {x:T}\nf :: proc(q:^Q(int),x:[]$T) {}\ng :: proc(q:^Q(int),x:..$T) {}\nh :: proc{f,g}\n"
	case "/retained-record-overload/b.odin", "/retained-record-overload-wrapped/b.odin", "/retained-variadic-overload-duplicate/b.odin", "/retained-record-overload-duplicate/b.odin":
		text = "package p\n"
	case "/retained-uninitialized/a.odin":
		text = "package p\nvalue, other: int\nitems: []^int\n"
	case "/retained-uninitialized-wrapped/a.odin":
		text = "package p\nvalue, other: (int)\nitems: ([]^(int))\n"
	case "/retained-uninitialized/b.odin", "/retained-uninitialized-wrapped/b.odin":
		text = "package p\n"
	case "/retained-empty-variable/a.odin":
		text = "package p\nEmpty :: union {}\nvalue: Empty\n"
	case "/retained-empty-variable-wrapped/a.odin":
		text = "package p\nEmpty :: union {}\nvalue: (Empty)\n"
	case "/retained-empty-variable/b.odin", "/retained-empty-variable-wrapped/b.odin":
		text = "package p\n"
	case "/retained-when-variable/a.odin":
		text = "package p\nwhen true { E :: enum {First, Second}; value: E; active := true; when true { nested: int } } else { value: Missing }\n"
	case "/retained-when-variable-wrapped/a.odin":
		text = "package p\nwhen (true) { E :: enum {First, Second}; value: (E); active := (true); when (true) { nested: (int) } } else { value: Missing }\n"
	case "/retained-when-variable-attribute/a.odin":
		text = "package p\nwhen true { @(unknown) value: int }\n"
	case "/retained-when-variable/b.odin", "/retained-when-variable-wrapped/b.odin", "/retained-when-variable-attribute/b.odin":
		text = "package p\n"
	case "/retained-poly-align/a.odin":
		text = "package p\nN :: 64\nCell :: struct($T: typeid) #align(N) { data: T }\n"
	case "/retained-poly-align-wrapped/a.odin":
		text = "package p\nN :: (64)\nCell :: (struct($T: typeid) #align((N)) { data: (T) })\n"
	case "/retained-poly-align-invalid/a.odin":
		text = "package p\nCell :: struct($T: typeid) #align(true) { data: T }\n"
	case "/retained-poly-align-shadow/a.odin":
		text = "package p\nN :: 64\nCell :: struct($N: int) #align(N) { data: int }\n"
	case "/retained-poly-align-cell/a.odin":
		text = "package p\nN :: 64\nCell :: struct($T: typeid) #align(N) { data: [N / size_of(T) when 0 < size_of(T) && size_of(T) < N else 1]T }\na :: #assert(size_of(Cell(u8)) == 64)\nb :: #assert(align_of(Cell(u8)) == 64)\nc :: #assert(size_of(Cell([128]u8)) == 128)\nd :: #assert(align_of(Cell([128]u8)) == 64)\n"
	case "/retained-poly-align-value/a.odin":
		text = "package p\nalignment: int\nCell :: struct($T: typeid) #align(alignment) { value: T }\n"
	case "/retained-poly-align-value-wrapped/a.odin":
		text = "package p\nalignment: (int)\nCell :: (struct($T: typeid) #align((alignment)) { value: (T) })\n"
	case "/retained-poly-align-boolean/a.odin":
		text = "package p\nCell :: struct($T: typeid) #align(true) { value: T }\n"
	case "/retained-poly-align-boolean-wrapped/a.odin":
		text = "package p\nCell :: (struct($T: typeid) #align((true)) { value: (T) })\n"
	case "/retained-poly-align-power/a.odin":
		text = "package p\nCell :: struct($T: typeid) #align(3) { value: T }\n"
	case "/retained-poly-align-power-wrapped/a.odin":
		text = "package p\nCell :: (struct($T: typeid) #align((3)) { value: (T) })\n"
	case "/retained-poly-align-large/a.odin":
		text = "package p\nCell :: struct($T: typeid) #align(1 << 64) { value: T }\n"
	case "/retained-poly-align-large-wrapped/a.odin":
		text = "package p\nCell :: (struct($T: typeid) #align((1 << 64)) { value: (T) })\n"
	case "/retained-poly-deferred-field/a.odin":
		text = "package p\nCell :: struct($T: typeid) #align(64) { value: Missing }\n"
	case "/retained-poly-deferred-field-wrapped/a.odin":
		text = "package p\nCell :: (struct($T: typeid) #align((64)) { value: (Missing) })\n"
	case "/retained-poly-align/b.odin", "/retained-poly-align-wrapped/b.odin", "/retained-poly-align-invalid/b.odin",
	     "/retained-poly-align-shadow/b.odin", "/retained-poly-align-cell/b.odin",
	     "/retained-poly-align-value/b.odin", "/retained-poly-align-value-wrapped/b.odin",
	     "/retained-poly-align-boolean/b.odin", "/retained-poly-align-boolean-wrapped/b.odin",
	     "/retained-poly-align-power/b.odin", "/retained-poly-align-power-wrapped/b.odin",
	     "/retained-poly-align-large/b.odin", "/retained-poly-align-large-wrapped/b.odin",
	     "/retained-poly-deferred-field/b.odin", "/retained-poly-deferred-field-wrapped/b.odin":
		text = "package p\n"
	case "/retained-panic/a.odin":
		text = "package p\n#panic(\"message\")\n"
	case "/retained-panic/b.odin":
		text = "package p\n"
	case "/retained/a.odin":
		text = "package p\nwhen 1 == 1 { Selected :: later } else { Ignored :: Missing }\n"
	case "/retained/b.odin":
		text = "package p\nFLAG :: true\nlater :: 7\n"
	case "/retained-metadata/a.odin":
		text = "package p\nwhen ODIN_VENDOR == \"selected\" { A :: 1 } else { A :: Missing }\nwhen (ODIN_COMPILE_TIMESTAMP == 123) { B :: 2 } else { B :: Missing }\n"
	case "/retained-metadata/b.odin":
		text = "package p\n"
	case "/retained-policy/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nwhen ODIN_DEBUG { A :: 1 } else { A :: Missing }\nwhen ODIN_DEFAULT_TO_NIL_ALLOCATOR { B :: 1 } else { B :: Missing }\nwhen !ODIN_DEFAULT_TO_PANIC_ALLOCATOR { C :: 1 } else { C :: Missing }\nwhen __ODIN_LLVM_F16_SUPPORTED { D :: 1 } else { D :: Missing }\nE :: i.Fast_Math_Flag\n"
	case "/retained-policy/b.odin":
		text = "package p\n"
	case "/retained-unknown/a.odin":
		text = "package p\nwhen Unknown { Selected :: 2 } else { Ignored :: 3 }\n"
	case "/retained-unknown/b.odin":
		text = "package p\nlater :: 7\n"
	case "/retained-foreign-when/a.odin":
		text = "package p\nforeign { when true { selected: int } else { inactive: int } }\n"
	case "/retained-foreign-when/b.odin":
		text = "package p\n"
	case "/retained-intrinsic/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nX :: 1\n"
	case "/retained-intrinsic/b.odin":
		text = "package p\n"
	case "/retained-intrinsic-atomic/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nX :: i.Atomic_Memory_Order\nY :: (i.Atomic_Memory_Order)\n"
	case "/retained-intrinsic-atomic/b.odin":
		text = "package p\n"
	case "/retained-intrinsic-fast/a.odin", "/retained-intrinsic-fast-unknown/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nX :: i.Fast_Math_Flag\nY :: (i.Fast_Math_Flags)\n"
	case "/retained-intrinsic-fast/b.odin", "/retained-intrinsic-fast-unknown/b.odin":
		text = "package p\n"
	case "/retained-import-when/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nwhen i.type_is_integer(int) { X :: 1 }\n"
	case "/retained-import-when-shadow/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nwhen i.type_is_integer(int) { X :: 1 }\nwhen false { i :: 1 }\n"
	case "/retained-package-inventory/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nwhen !i.is_package_imported(\"p\") { X :: Missing }\nwhen !i.is_package_imported(\"runtime\") { Y :: Missing }\nwhen i.is_package_imported(\"i\") { Z :: Missing }\nwhen i.is_package_imported(\"intrinsics\") { W :: Missing }\n"
	case "/retained-policy-init/a.odin":
		text = "package p\n@(init) f :: proc() {}\n"
	case "/retained-policy-fini/a.odin":
		text = "package p\n@(fini) f :: proc() {}\n"
	case "/retained-policy-init-unknown/a.odin":
		text = "package p\n@(init) f :: proc(x: Missing) {}\n"
	case "/retained-import-when/b.odin", "/retained-import-when-shadow/b.odin", "/retained-package-inventory/b.odin",
	     "/retained-policy-init/b.odin", "/retained-policy-fini/b.odin", "/retained-policy-init-unknown/b.odin":
		text = "package p\n"
	case "/retained-builtin/a.odin":
		text = "package p\nimport b \"base:builtin\"\nX :: 1\n"
	case "/retained-builtin/b.odin":
		text = "package p\nimport \"base:builtin\"\nY :: 2\n"
	case "/retained-builtin-missing/a.odin":
		text = "package p\nimport b \"base:builtin\"\nX :: b.ODIN_NO_ENTRY_POINT\n"
	case "/retained-builtin-missing/b.odin":
		text = "package p\n"
	case "/retained-order/a.odin":
		text = "package p\nwhen 1 == 1 { Selected :: Missing }\nLater :: 1 / 0\n"
	case "/retained-order/b.odin":
		text = "package p\n"
	case "/retained-enum/a.odin":
		text = "package p\nfirst :: E.One\nE :: enum u8 {Zero, One = 7}\n"
	case "/retained-enum/b.odin":
		text = "package p\n"
	case "/retained-census/a.odin":
		text = "package p\nmain :: proc() { x := proc() {}; _ = x }\nwhen 1 == 0 { inactive :: proc() {} }\n"
	case "/retained-census/b.odin":
		text = "package p\n#assert(true)\n"
	case "/retained-census-import/a.odin":
		text = "package p\n@(require) import i \"base:intrinsics\"\n"
	case "/retained-census-import/b.odin":
		text = "package p\n#assert(true)\nmain :: proc() {}\n"
	case "/retained-directive/a.odin":
		text = "package p\n#assert(false)\n"
	case "/retained-directive/b.odin":
		text = "package p\nLater :: 2\n"
	case "/retained-true-directive/a.odin":
		text = "package p\n#assert(true)\n"
	case "/retained-true-directive/b.odin":
		text = "package p\nLater :: 2\n"
	case "/retained-signatures/a.odin":
		text = "package p\nsimple :: proc() {}\ntyped :: proc(x: int) {}\nwrapped :: (proc() {})\n@(private) hidden :: proc() {}\nforeign { foreign_func :: proc() --- }\n"
	case "/retained-signatures/b.odin":
		text = "package p\n"
	case "/retained-bodies/a.odin":
		text = "package p\nempty :: proc() {}\nreturned :: proc() { return }\ndeferred :: proc() { unknown() }\nlocal :: proc() { x := 1; _ = x }\nnested :: proc() { { unknown() } }\n"
	case "/retained-bodies/b.odin":
		text = "package p\n"
	case "/retained-stack-obligation/a.odin":
		text = "package p\nf :: proc() { x: [512][513]u8; _ = x }\n"
	case "/retained-stack-obligation/b.odin":
		text = "package p\n"
	case "/retained-result-stack/a.odin":
		text = "package p\nf :: proc() -> (out: [512][513]u8) { return }\n"
	case "/retained-result-stack/b.odin":
		text = "package p\n"
	case "/retained-loop-obligation/a.odin":
		text = "package p\nf :: proc() { x: u8; for (x >= (0)) { break } }\n"
	case "/retained-loop-signed/a.odin":
		text = "package p\nf :: proc() { x: int; for x >= 0 { break } }\n"
	case "/retained-loop-reverse/a.odin":
		text = "package p\nf :: proc() { x: u8; for 0 <= x { break } }\n"
	case "/retained-loop-nonzero/a.odin":
		text = "package p\nf :: proc() { x: u8; for x >= 1 { break } }\n"
	case "/retained-loop-obligation/b.odin", "/retained-loop-signed/b.odin",
	     "/retained-loop-nonzero/b.odin", "/retained-loop-reverse/b.odin":
		text = "package p\n"
	case "/retained-typeid-default/a.odin":
		text = "package p\nf :: proc(p: typeid = nil) {}\n"
	case "/retained-typeid-default-wrapped/a.odin":
		text = "package p\nf :: proc(p: (typeid) = (nil)) {}\n"
	case "/retained-typeid-default/b.odin", "/retained-typeid-default-wrapped/b.odin":
		text = "package p\n"
	case "/retained-body-diagnostic/a.odin":
		text = "package p\nf :: proc() { #assert(false) }\n"
	case "/retained-body-diagnostic/b.odin":
		text = "package p\n"
	case "/retained-body-warning/a.odin":
		text = "package p\nf :: proc() { x: int; _ = size_of(&x) }\n"
	case "/retained-body-warning/b.odin":
		text = "package p\n"
	case "/retained-return-constant/a.odin":
		text = "package p\nf :: proc() -> int { return 1; after :: 3 }\n"
	case "/retained-return-constant/b.odin":
		text = "package p\n"
	case "/retained-branch-constants/a.odin":
		text = "package p\nf :: proc(b: bool) -> int { if b { return 1; a :: 3 } else { return 2; a :: 4 } }\ng :: proc(x: int) -> int { switch x { case 0: return 1; a :: 3; case: return 2; a :: 4 } }\n"
	case "/retained-branch-constants/b.odin":
		text = "package p\n"
	case "/retained-body-census/a.odin":
		text = "package p\nfirst :: proc() { #assert(false); unknown() }\ndiagnostic :: proc() { #assert(false) }\nclean :: proc() { x := struct {}{}; _ = x }\nsecond :: proc() { x :: []any{}; _ = x }\n"
	case "/retained-body-census/b.odin":
		text = "package p\n"
	case "/retained-body-file-policy/a.odin":
		text = "#+vet cast\npackage p\nouter :: proc() { unknown() }\n"
	case "/retained-body-nested-policy/a.odin":
		text = "package p\nouter :: proc() { @(no_instrumentation) inner :: proc() {}; inner() }\n"
	case "/retained-body-file-policy/b.odin", "/retained-body-nested-policy/b.odin":
		text = "package p\n"
	case "/retained-shadow/a.odin":
		text = "package p\ntyped :: proc(x: int) {}\n"
	case "/retained-shadow/b.odin":
		text = "package p\nint :: 1\n"
	case "/retained-conditional-shadow/a.odin":
		text = "package p\ntyped :: proc(x: int) {}\n"
	case "/retained-conditional-shadow/b.odin":
		text = "package p\nwhen true { int :: 1 }\n"
	case "/retained-using/a.odin":
		text = "package p\ntyped :: proc(x: int) {}\n"
	case "/retained-using/b.odin":
		text = "package p\nusing item: int\n"
	case "/retained-generic/a.odin":
		text = "package p\nBox :: struct(T: typeid) {field: Unknown}\n"
	case "/retained-generic/b.odin":
		text = "package p\n"
	case:
		return graph_test_read(path, output)
	}
	if len(output) < len(text) {return 0, .Too_Large}
	copy(output, text)
	return len(text), .None
}

@(test)
graph_retained_body_census_isolates_findings :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-body-census", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	normal, normal_error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, normal_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, normal.stage, semantic.Retained_Program_Stage.Bodies)
	records: [3]semantic.Retained_Body_Census_Record
	census := semantic.Retained_Body_Census{records = records[:]}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator, census = &census)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result, normal)
	if !testing.expect_value(t, census.count, 3) {return}
	testing.expect(t, !records[0].diagnostic && records[1].diagnostic && !records[2].diagnostic)
	testing.expectf(t, records[0].diagnostic_count > 0, "first body diagnostics: %v", records[0].diagnostic_count)
	testing.expectf(t, records[1].diagnostic_count > 0, "diagnostic body diagnostics: %v", records[1].diagnostic_count)
	testing.expectf(t, records[2].diagnostic_count == 0, "last body diagnostics: %v", records[2].diagnostic_count)
	testing.expect_value(t, records[0].result.first_kind, syntax.Kind.Call_Expression)
	testing.expect_value(t, records[2].result.first_kind, syntax.Kind.Composite_Expression)
	testing.expect(t, records[1].result.first.file == records[1].procedure.file &&
	                  records[1].result.first.start > records[1].procedure.start &&
	                  records[1].result.first.start < records[2].procedure.start)
	testing.expect(t, records[0].origin.procedure != "" && records[0].origin.file != "" && records[0].origin.line > 0)
	testing.expect(t, records[1].origin.procedure == "" && records[1].origin.line == 0)
	testing.expect(t, records[2].origin.procedure != "" && records[2].origin.file != "" && records[2].origin.line > 0)
	for record, index in records {
		snapshot := graph.files[int(record.procedure.file) - 1].unit.snapshot
		view, view_error := source.view(snapshot)
		if !testing.expect(t, view_error == .None && source.validate_span(snapshot, record.procedure) == .None) {return}
		names := [?]string{"first", "diagnostic", "second"}
		testing.expect_value(t, view.text[int(record.procedure.start):int(record.procedure.end)], names[index])
	}
	testing.expect_value(t, graph.finding_count, 0)
	small := semantic.Retained_Body_Census{records = records[:1]}
	_, small_error := graph_retained_program(&graph, default_check_description(), context.allocator, census = &small)
	testing.expect_value(t, small_error, semantic.Error.Exhausted)
	testing.expect_value(t, small.count, 1)
}

@(test)
graph_retained_body_census_reports_procedure_gates :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-body-file-policy", "/retained-body-nested-policy"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {
			graph_free(&graph)
			return
		}
		records: [2]semantic.Retained_Body_Census_Record
		census := semantic.Retained_Body_Census{records = records[:]}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, census = &census)
		if testing.expect(t, error == .Uncovered_Construct && result.stage == .Bodies && census.count == 1) {
			if path == "/retained-body-nested-policy" {
				testing.expect_value(t, records[0].result.first_kind, syntax.Kind.Call_Expression)
				testing.expect_value(t, records[0].origin.procedure, "retained_expr_call_inner")
				testing.expect(t, records[0].result.first.start > records[0].procedure.start)
			} else {
				testing.expect_value(t, records[0].result.first_kind, syntax.Kind.Procedure_Expression)
				testing.expect_value(t, records[0].origin.procedure, "retained_check_procedure_body")
			}
		}
		graph_free(&graph)
	}
}

@(test)
graph_retained_program_resolves_conditional_sources_by_dependency :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-when-cross", .Completeness},
		{"/retained-when-inactive", .Completeness},
		{"/retained-when-file", .Completeness},
		{"/retained-when-cycle", .When},
		{"/retained-when-missing", .When},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {
			graph_free(&graph)
			return
		}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, example.stage)
		graph_free(&graph)
	}
}

@(test)
graph_retained_orders_loaded_package_dependencies :: proc(t: ^testing.T) {
	packages := [?]Graph_Package{
		{path = "/project"}, {path = "/libs/base/runtime"}, {path = "/libs/base/leaf"},
		{path = "/libs/core/a"}, {path = "/libs/core/b"},
	}
	files := [?]Graph_File{
		{package_index = 0}, {package_index = 1}, {package_index = 2},
		{package_index = 3}, {package_index = 4},
	}
	links := [?]Graph_Link{{3, 0, 0}, {4, 0, 1}, {2, 3, 0}, {2, 4, 0}, {3, 0, 2}}
	graph := Package_Graph{
		packages = packages[:], package_count = len(packages),
		files = files[:], file_count = len(files), links = links[:], link_count = len(links), runtime_index = 1,
	}
	order: [5]int
	if testing.expect_value(t, graph_retained_package_order(&graph, order[:], context.allocator), semantic.Error.None) {
		testing.expect_value(t, order, [5]int{1, 2, 3, 4, 0})
	}
	cycle_packages := [?]Graph_Package{
		{path = "/libs/base/runtime"}, {path = "/a"}, {path = "/b"},
	}
	cycle_files := [?]Graph_File{{package_index = 0}, {package_index = 1}, {package_index = 2}}
	cycle_links := [?]Graph_Link{{2, 1, 0}, {2, 1, 1}, {1, 2, 0}}
	cycle := Package_Graph{
		packages = cycle_packages[:], package_count = len(cycle_packages),
		files = cycle_files[:], file_count = len(cycle_files),
		links = cycle_links[:], link_count = len(cycle_links), runtime_index = 0,
	}
	cycle_order: [3]int
	if testing.expect_value(t, graph_retained_package_order(&cycle, cycle_order[:], context.allocator), semantic.Error.None) {
		testing.expect_value(t, cycle_order, [3]int{0, 1, 2})
	}
}

@(test)
graph_retained_program_replays_resolved_type_declarations :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-replay", "/retained-replay-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	}
}

// Reference: m3fmt_generic_alias and its wrapped form.
@(test)
graph_retained_program_resolves_generic_procedure_aliases :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-generic-alias", "/retained-generic-alias-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	}
}

@(test)
graph_retained_generic_procedure_alias_use_fails_closed :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-generic-alias-use", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Bodies)
}

// Reference: m3fmt_group_record_variadic and m3fmt_group_variadic_duplicate.
@(test)
graph_retained_generic_record_overloads_distinguish_parameters :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-record-overload", .Completeness},
		{"/retained-record-overload-wrapped", .Completeness},
		{"/retained-variadic-overload-duplicate", .Resolution},
		{"/retained-record-overload-duplicate", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, example.stage)
	}
}

@(test)
graph_retained_program_resolves_uninitialized_variables :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-uninitialized", "/retained-uninitialized-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	}
}

@(test)
graph_retained_program_does_not_accept_empty_union_variables :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-empty-variable", "/retained-empty-variable-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
	}
}

@(test)
graph_retained_program_resolves_selected_when_variables :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-when-variable", "/retained-when-variable-wrapped", "/retained-when-variable-attribute"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness
		if path == "/retained-when-variable-attribute" {expected = .Resolution}
		testing.expect_value(t, result.stage, expected)
	}
}

@(test)
graph_retained_program_checks_generic_record_alignment :: proc(t: ^testing.T) {
	for path in ([?]string{
		"/retained-poly-align", "/retained-poly-align-wrapped", "/retained-poly-align-invalid",
		"/retained-poly-align-shadow", "/retained-poly-align-cell",
		"/retained-poly-deferred-field", "/retained-poly-deferred-field-wrapped",
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness
		if path == "/retained-poly-align-invalid" || path == "/retained-poly-align-shadow" {expected = .Resolution}
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
		if path == "/retained-poly-align-invalid" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		}
	}
}

@(test)
graph_retained_program_reports_generic_alignment_errors :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, start: int}{
		{"/retained-poly-align-value", len("package p\nalignment: int\nCell :: struct($T: typeid) #align")},
		{"/retained-poly-align-value-wrapped", len("package p\nalignment: (int)\nCell :: (struct($T: typeid) #align")},
		{"/retained-poly-align-boolean", len("package p\nCell :: struct($T: typeid) #align")},
		{"/retained-poly-align-boolean-wrapped", len("package p\nCell :: (struct($T: typeid) #align")},
		{"/retained-poly-align-power", len("package p\nCell :: struct($T: typeid) #align")},
		{"/retained-poly-align-power-wrapped", len("package p\nCell :: (struct($T: typeid) #align")},
		{"/retained-poly-align-large", len("package p\nCell :: struct($T: typeid) #align")},
		{"/retained-poly-align-large-wrapped", len("package p\nCell :: (struct($T: typeid) #align")},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
		testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		testing.expect_value(t, result.first.start, u64(example.start))
	}
}

@(test)
graph_retained_program_checks_runtime_builtin_generic_records :: proc(t: ^testing.T) {
	for example in ([?]struct {root, path: string, covered: bool}{
		{"/runtime-builtin", "/retained-runtime-builtin", true},
		{"/runtime-builtin-wrapped", "/retained-runtime-builtin-wrapped", true},
		{"/runtime-builtin-extra", "/retained-runtime-builtin-extra", false},
		{"/libs", "/retained-user-builtin-record", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, example.root, example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_caller_location_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, covered: bool}{
		{"/retained-location-default", true}, {"/retained-location-default-wrapped", true},
		{"/retained-location-wrong", false}, {"/retained-location-outside", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_infers_parameter_default_types :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, covered: bool}{
		{"/retained-location-inferred", true}, {"/retained-location-inferred-wrapped", true},
		{"/retained-location-inferred-nil", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_folds_constant_bit_sets :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, covered: bool}{
		{"/retained-constant-set", true}, {"/retained-constant-set-wrapped", true},
		{"/retained-constant-set-range", true}, {"/retained-constant-set-bounds", false},
		{"/retained-constant-set-or", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_receives_default_subtarget :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	bits: [vet_end + 18]u8
	for &value in bits {value = '0'}
	for full in ([?]bool{false, true}) {
		flags: [7]semantic.Retained_Universe_Flag_Value
		encoded := string(bits[:]) if full else string(bits[:4])
		_, _, metadata, ok := graph_retained_options(encoded, &flags)
		if !testing.expect(t, ok) {return}
		testing.expect_value(t, metadata.subtarget, semantic.Retained_Platform_Subtarget.Default if full else .Unknown)
		for path in ([?]string{"/retained-subtarget", "/retained-subtarget-wrapped"}) {
			fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
			graph := graph_create(fs, context.allocator)
			defer graph_free(&graph)
			graph.options.no_entry_point = true
			budget := diagnostic.Budget{limit = 36}
			graph.budget = &budget
			graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
			if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
			if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
			result, error := graph_retained_program(&graph, default_check_description(), context.allocator, metadata = metadata)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness if full else .Resolution)
		}
	}
}

@(test)
graph_retained_program_checks_entry_signature :: proc(t: ^testing.T) {
	for path in ([?]string{"/entry-signature", "/entry-signature-wrapped", "/entry-convention", "/entry-convention-wrapped"}) {
		for no_entry in ([2]bool{false, true}) {
			fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
			graph := graph_create(fs, context.allocator)
			defer graph_free(&graph)
			graph.options.no_entry_point = no_entry
			budget := diagnostic.Budget{limit = 36}
			graph.budget = &budget
			graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
			if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
			if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
			result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness if no_entry else .Resolution)
			if !no_entry {testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)}
		}
	}
}

@(test)
graph_retained_program_receives_optimization_mode :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	for debug in ([?]bool{false, true}) {
		bits: [vet_end + 18]u8
		for &value in bits {value = '0'}
		if debug {bits[vet_end + 8] = '1'}
		flags: [7]semantic.Retained_Universe_Flag_Value
		_, _, metadata, ok := graph_retained_options(string(bits[:]), &flags)
		if !testing.expect(t, ok) {return}
		testing.expect_value(t, metadata.optimization, semantic.Retained_Optimization_Mode.None if debug else .Minimal)
		path := "/retained-opt-none" if debug else "/retained-opt-minimal"
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, metadata = metadata)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	}
}

@(test)
graph_retained_generic_feature_signature_reaches_call_policy :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-generic-feature", "/retained-generic-feature-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		for proven in ([2]bool{false, true}) {
			result, error := graph_retained_program(&graph, default_check_description(), context.allocator,
				target_features_proven = proven, target_feature_mode = .Default)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness if proven else .Bodies)
			testing.expect_value(t, result.first_kind, syntax.Kind.File if proven else .Call_Expression)
		}
	}
}

@(test)
graph_retained_program_checks_require_results_attributes :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage, first: syntax.Kind}{
		{"/retained-require-results", .Completeness, .File},
		{"/retained-require-results-wrapped", .Completeness, .File},
		{"/retained-inline-conditional", .Completeness, .File},
		{"/retained-inline-conditional-wrapped", .Completeness, .File},
		{"/retained-require-conditions", .Completeness, .File},
		{"/retained-require-conditions-wrapped", .Completeness, .File},
		{"/retained-require-void", .Resolution, .Value_Declaration},
		{"/retained-require-extra", .Resolution, .Procedure_Expression},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, example.expected)
		testing.expect_value(t, result.first_kind, example.first)
	}
}

@(private="package", require_results)
graph_retained_f16_supported :: proc(description: target.Description) -> bool {
	return description.architecture != "wasm32" && description.architecture != "wasm64p32" &&
	       !(description.operating_system == "darwin" && description.architecture == "amd64")
}

@(private="package", require_results)
graph_retained_f16_policy :: proc(description: target.Description, metadata: semantic.Retained_Universe_Metadata, flags: []semantic.Retained_Universe_Flag_Value, reference_proven: bool) -> semantic.Retained_Universe_Metadata {
	if !reference_proven || !target.valid_description(description) || len(flags) <= len(metadata.flags) {return metadata}
	for flag in metadata.flags {
		if flag.flag == .LLVM_F16_Supported {return metadata}
	}
	copy(flags, metadata.flags)
	flags[len(metadata.flags)] = {.LLVM_F16_Supported, graph_retained_f16_supported(description)}
	result := metadata
	result.flags = flags[:len(metadata.flags) + 1]
	return result
}

@(test)
graph_retained_f16_policy_requires_reference_evidence :: proc(t: ^testing.T) {
	flags: [2]semantic.Retained_Universe_Flag_Value
	unknown := graph_retained_f16_policy(target.windows_amd64(), {}, flags[:], false)
	testing.expect_value(t, len(unknown.flags), 0)
	windows := graph_retained_f16_policy(target.windows_amd64(), {}, flags[:], true)
	if testing.expect_value(t, len(windows.flags), 1) {
		testing.expect(t, windows.flags[0].flag == .LLVM_F16_Supported && windows.flags[0].value)
	}
	wasm := graph_retained_f16_policy(target.js_wasm32(), {}, flags[:], true)
	if testing.expect_value(t, len(wasm.flags), 1) {
		testing.expect(t, wasm.flags[0].flag == .LLVM_F16_Supported && !wasm.flags[0].value)
	}
	explicit := [?]semantic.Retained_Universe_Flag_Value{{.LLVM_F16_Supported, false}}
	preserved := graph_retained_f16_policy(target.windows_amd64(), {flags = explicit[:]}, flags[:], true)
	testing.expect(t, len(preserved.flags) == 1 && !preserved.flags[0].value)
}

@(test)
graph_retained_program_checks_f16_capability :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, wasm: bool}{
		{"/retained-f16", false}, {"/retained-f16-wrapped", false},
		{"/retained-f16-wasm", true}, {"/retained-f16-wasm-wrapped", true},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		config := Build_Config{"js", "wasm32"} if example.wasm else Build_Config{"windows", "amd64"}
		description := target.js_wasm32() if example.wasm else default_check_description()
		if !graph.tool_failure {graph_load(&graph, ".odin", config, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		flags: [9]semantic.Retained_Universe_Flag_Value
		metadata := graph_retained_f16_policy(description, {}, flags[:], true)
		result, error := graph_retained_program(&graph, description, context.allocator, metadata = metadata)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(private="package", require_results)
graph_retained_module_policy :: proc(description: target.Description, metadata: semantic.Retained_Universe_Metadata, flags: []semantic.Retained_Universe_Flag_Value, reference_proven: bool) -> semantic.Retained_Universe_Metadata {
	if !reference_proven || !target.valid_description(description) ||
	   (metadata.optimization != .None && metadata.optimization != .Minimal) ||
	   len(metadata.flags) == 0 || len(flags) <= len(metadata.flags) {return metadata}
	for flag in metadata.flags {
		if flag.flag == .Use_Separate_Modules {return metadata}
	}
	copy(flags, metadata.flags)
	flags[len(metadata.flags)] = {
		.Use_Separate_Modules, description.architecture != "wasm32" && description.architecture != "wasm64p32",
	}
	result := metadata
	result.flags = flags[:len(metadata.flags) + 1]
	return result
}

@(test)
graph_retained_module_policy_requires_reference_and_complete_options :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	full: [vet_end + 18]u8
	for &value in full {value = '0'}
	base_flags: [7]semantic.Retained_Universe_Flag_Value
	_, _, metadata, ok := graph_retained_options(string(full[:]), &base_flags)
	if !testing.expect(t, ok) {return}
	output: [8]semantic.Retained_Universe_Flag_Value
	unknown := graph_retained_module_policy(target.windows_amd64(), metadata, output[:], false)
	testing.expect_value(t, len(unknown.flags), 7)
	fast := metadata
	fast.optimization = .Speed
	unknown = graph_retained_module_policy(target.windows_amd64(), fast, output[:], true)
	testing.expect_value(t, len(unknown.flags), 7)
	short := graph_retained_module_policy(target.windows_amd64(), {}, output[:], true)
	testing.expect_value(t, len(short.flags), 0)
	windows := graph_retained_module_policy(target.windows_amd64(), metadata, output[:], true)
	if testing.expect_value(t, len(windows.flags), 8) {
		testing.expect(t, windows.flags[7].flag == .Use_Separate_Modules && windows.flags[7].value)
	}
	wasm := graph_retained_module_policy(target.js_wasm32(), metadata, output[:], true)
	if testing.expect_value(t, len(wasm.flags), 8) {
		testing.expect(t, wasm.flags[7].flag == .Use_Separate_Modules && !wasm.flags[7].value)
	}
}

@(test)
graph_retained_program_checks_separate_modules :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, wasm: bool}{
		{"/retained-separate-modules", false}, {"/retained-separate-modules-wrapped", false},
		{"/retained-separate-modules-wasm", true}, {"/retained-separate-modules-wasm-wrapped", true},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		config := Build_Config{"js", "wasm32"} if example.wasm else Build_Config{"windows", "amd64"}
		description := target.js_wasm32() if example.wasm else default_check_description()
		if !graph.tool_failure {graph_load(&graph, ".odin", config, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
		bits: [vet_end + 18]u8
		for &value in bits {value = '0'}
		flags: [7]semantic.Retained_Universe_Flag_Value
		_, _, metadata, ok := graph_retained_options(string(bits[:]), &flags)
		if !testing.expect(t, ok) {return}
		extended: [8]semantic.Retained_Universe_Flag_Value
		metadata = graph_retained_module_policy(description, metadata, extended[:], true)
		result, error := graph_retained_program(&graph, description, context.allocator, metadata = metadata)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_fails_closed_on_literal_and_parameter_limits :: proc(t: ^testing.T) {
	for path in ([?]string{
		"/retained-probe-unnamed", "/retained-probe-unnamed-wrapped",
		"/retained-probe-shared", "/retained-probe-shared-wrapped",
		"/retained-probe-exponent", "/retained-probe-exponent-wrapped",
		"/retained-probe-fraction", "/retained-probe-fraction-wrapped",
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expectf(t, error == .Uncovered_Construct, "%s: error %v, stage %v, first %v", path, error, result.stage, result.first_kind)
	}
}

@(test)
graph_retained_program_consumes_required_optional_results :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-required-exit", "/retained-required-exit-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_if_initializers :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-if-init", "/retained-if-init-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_infers_context_values :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-context-infer", "/retained-context-infer-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-context-default", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_cold_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-cold-procedure", .Completeness}, {"/retained-cold-procedure-wrapped", .Completeness},
		{"/retained-cold-invalid", .Bodies}, {"/retained-cold-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-cold-invalid" {
			testing.expect_value(t, result.first.start, u64(44))
			testing.expect_value(t, result.first.end, u64(50))
		} else if example.path == "/retained-cold-invalid-wrapped" {
			testing.expect_value(t, result.first.start, u64(45))
			testing.expect_value(t, result.first.end, u64(53))
		}
	}
}

@(test)
graph_retained_program_reports_bodyless_local_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, offset: u64}{
		{"/retained-local-bodyless", 51}, {"/retained-local-bodyless-wrapped", 56},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Bodies)
		testing.expect_value(t, result.first.start, example.offset)
		testing.expect_value(t, result.first.end, example.offset)
	}
}

@(test)
graph_retained_program_checks_multipointer_indices :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-multipointer-index", .Completeness}, {"/retained-multipointer-index-wrapped", .Completeness},
		{"/retained-multipointer-index-negative", .Completeness}, {"/retained-multipointer-index-negative-wrapped", .Completeness},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_multipointer_slices :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-multipointer-slice", .Completeness}, {"/retained-multipointer-slice-wrapped", .Completeness},
		{"/retained-multipointer-negative", .Bodies}, {"/retained-multipointer-negative-wrapped", .Bodies},
		{"/retained-multipointer-reversed", .Bodies}, {"/retained-multipointer-reversed-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_caller_expression_capture :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-caller-capture", .Completeness}, {"/retained-caller-capture-wrapped", .Completeness},
		{"/retained-caller-index", .Bodies}, {"/retained-caller-index-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_infers_multi_value_types :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-multi-inferred", .Completeness}, {"/retained-multi-inferred-wrapped", .Completeness},
		{"/retained-multi-empty-union", .Bodies}, {"/retained-multi-empty-union-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_cstring_pointer_casts :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-cstring-cast", .Completeness}, {"/retained-cstring-cast-wrapped", .Completeness},
		{"/retained-cstring-cast-invalid", .Bodies}, {"/retained-cstring-cast-invalid-wrapped", .Bodies},
		{"/retained-cstring-cast-constant", .Bodies}, {"/retained-cstring-cast-constant-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_compound_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-compound-field", .Completeness}, {"/retained-compound-field-wrapped", .Completeness},
		{"/retained-compound-field-zero", .Bodies}, {"/retained-compound-field-zero-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.stage == .Bodies {
			testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Expression)
		}
	}
}

@(test)
graph_retained_program_checks_pointer_casts :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-pointer-cast", .Completeness}, {"/retained-pointer-cast-wrapped", .Completeness},
		{"/retained-pointer-cast-invalid", .Bodies}, {"/retained-pointer-cast-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_intrinsic_statements :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-intrinsic-statement", "/retained-intrinsic-statement-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_target_convention_calls :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-convention-call", "/retained-convention-call-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_discarded_calls :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-discard-call", .Completeness}, {"/retained-discard-call-wrapped", .Completeness},
		{"/retained-discard-call-required", .Bodies}, {"/retained-discard-call-required-wrapped", .Bodies},
		{"/retained-discard-call-transformed", .Bodies}, {"/retained-discard-call-transformed-wrapped", .Bodies},
		{"/retained-discard-call-when", .Bodies}, {"/retained-discard-call-when-wrapped", .Bodies},
		{"/retained-discard-call-auto", .Bodies}, {"/retained-discard-call-auto-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_diverging_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage, point: string}{
		{"/retained-diverging-body", .Completeness, ""}, {"/retained-diverging-body-wrapped", .Completeness, ""},
		{"/retained-diverging-fallthrough", .Bodies, "}"}, {"/retained-diverging-fallthrough-wrapped", .Bodies, "}"},
		{"/retained-diverging-return", .Bodies, "return"}, {"/retained-diverging-return-wrapped", .Bodies, "return"},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.point != "" {
			testing.expect_value(t, result.first.start, result.first.end)
			for file in graph.files[:graph.file_count] {
				view, view_error := source.view(file.unit.snapshot)
				if view_error != .None || view.file != result.first.file {continue}
				start := int(result.first.start)
				if testing.expect(t, start >= 0 && start + len(example.point) <= len(view.text)) {
					testing.expect_value(t, view.text[start:start + len(example.point)], example.point)
				}
			}
		}
	}
}

@(test)
graph_retained_program_checks_pointer_field_assignments :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-field-assignment", .Completeness}, {"/retained-field-assignment-wrapped", .Completeness},
		{"/retained-bit-field-write", .Bodies}, {"/retained-bit-field-write-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_pointer_assignments :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-pointer-assignment", .Completeness}, {"/retained-pointer-assignment-wrapped", .Completeness},
		{"/retained-pointer-parameter-assign", .Bodies}, {"/retained-pointer-parameter-assign-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_local_constructed_types :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-local-type", "/retained-local-type-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_uninitialized_locals :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-local-uninitialized", "/retained-local-uninitialized-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_runtime_composites :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-runtime-composite", .Completeness}, {"/retained-runtime-composite-wrapped", .Completeness},
		{"/retained-runtime-composite-invalid", .Bodies}, {"/retained-runtime-composite-invalid-wrapped", .Bodies},
		{"/retained-empty-slice", .Completeness}, {"/retained-empty-slice-wrapped", .Completeness},
		{"/retained-any-slice-constant", .Bodies}, {"/retained-any-slice-constant-wrapped", .Bodies},
		{"/retained-simd-broadcast", .Completeness}, {"/retained-simd-broadcast-wrapped", .Completeness},
		{"/retained-simd-broadcast-invalid", .Bodies}, {"/retained-simd-broadcast-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_runtime_equality :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-runtime-equality", .Completeness}, {"/retained-runtime-equality-wrapped", .Completeness},
		{"/retained-runtime-equality-invalid", .Bodies}, {"/retained-runtime-equality-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_runtime_transmutes :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-runtime-transmute", .Completeness}, {"/retained-runtime-transmute-wrapped", .Completeness},
		{"/retained-runtime-transmute-tagged", .Completeness}, {"/retained-runtime-transmute-tagged-wrapped", .Completeness},
		{"/retained-runtime-transmute-invalid", .Bodies}, {"/retained-runtime-transmute-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_runtime_integer_casts :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-runtime-cast", "/retained-runtime-cast-wrapped",
	                       "/retained-cast-comparison", "/retained-cast-comparison-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_infers_checked_local_types :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-local-inferred", .Completeness}, {"/retained-local-inferred-wrapped", .Completeness},
		{"/retained-local-empty-union", .Bodies}, {"/retained-local-empty-union-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_nil_returns :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-nil-return", .Completeness}, {"/retained-nil-return-wrapped", .Completeness},
		{"/retained-nil-return-invalid", .Bodies}, {"/retained-nil-return-invalid-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_nil_comparisons :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-nil-comparison", .Completeness}, {"/retained-nil-comparison-wrapped", .Completeness},
		{"/retained-nil-comparison-invalid", .Bodies}, {"/retained-nil-comparison-invalid-wrapped", .Bodies},
		{"/retained-nil-comparison-ordered", .Bodies}, {"/retained-nil-comparison-ordered-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_parameterized_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-body-signature", .Completeness}, {"/retained-body-signature-wrapped", .Completeness},
		{"/retained-body-signature-missing", .Resolution}, {"/retained-body-signature-missing-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_bodies_before_foreign_completeness :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-foreign-pending-body", "/retained-foreign-pending-body-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Bodies && result.first_kind == .Procedure_Expression && result.first.end - result.first.start == 7, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_context_scope :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-context-init", .Completeness}, {"/retained-context-init-wrapped", .Completeness},
		{"/retained-context-before", .Bodies}, {"/retained-context-before-wrapped", .Bodies},
		{"/retained-context-nested", .Bodies}, {"/retained-context-nested-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-context-default", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.stage == .Bodies {
			testing.expectf(t, result.first_kind == .Procedure_Expression, "%s: first %v at %v", example.path, result.first_kind, result.first)
		}
	}
}

@(test)
graph_retained_program_checks_file_instrumentation :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-file-no-instrumentation", .Completeness}, {"/retained-file-no-instrumentation-wrapped", .Completeness},
		{"/retained-file-instrumentation-override", .Completeness}, {"/retained-file-instrumentation-override-wrapped", .Completeness},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_explicit_calling_convention_bodies :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-body-convention", "/retained-body-convention-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_directive_statements :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-directive-statement", .Completeness}, {"/retained-directive-statement-wrapped", .Completeness},
		{"/retained-directive-transformed", .Bodies}, {"/retained-directive-transformed-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_no_sanitize_attributes :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-no-sanitize-generic", .Completeness}, {"/retained-no-sanitize-generic-wrapped", .Completeness},
		{"/retained-no-sanitize-procedure", .Completeness}, {"/retained-no-sanitize-procedure-wrapped", .Completeness},
		{"/retained-no-sanitize-value", .Resolution}, {"/retained-no-sanitize-value-wrapped", .Resolution},
		{"/retained-no-sanitize-missing", .Resolution}, {"/retained-no-sanitize-missing-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-no-sanitize-value" {
			testing.expect_value(t, result.first.start, u64(32))
			testing.expect_value(t, result.first.end, u64(36))
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		} else if example.path == "/retained-no-sanitize-value-wrapped" {
			testing.expect_value(t, result.first.start, u64(32))
			testing.expect_value(t, result.first.end, u64(38))
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		} else if example.path == "/retained-no-sanitize-missing" {
			testing.expect_value(t, result.first.start, u64(32))
			testing.expect_value(t, result.first.end, u64(39))
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		} else if example.path == "/retained-no-sanitize-missing-wrapped" {
			testing.expect_value(t, result.first.start, u64(32))
			testing.expect_value(t, result.first.end, u64(41))
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		}
	}
}

@(test)
graph_retained_program_checks_generic_simd_signatures :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-generic-simd-signature", "/retained-generic-simd-signature-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_generic_target_features :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-target-feature-generic", .Completeness}, {"/retained-target-feature-generic-wrapped", .Completeness},
		{"/retained-target-feature-generic-call", .Bodies}, {"/retained-target-feature-generic-call-wrapped", .Bodies},
		{"/retained-target-feature-generic-invalid", .Resolution}, {"/retained-target-feature-generic-invalid-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, target_feature_mode = .Default)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_target_feature_declarations :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-target-feature-private", .Completeness}, {"/retained-target-feature-private-wrapped", .Completeness},
		{"/retained-target-feature-call", .Bodies}, {"/retained-target-feature-call-wrapped", .Bodies},
		{"/retained-target-feature-disabled", .Resolution}, {"/retained-target-feature-disabled-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, target_feature_mode = .Default)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-target-feature-private" {
			unknown, unknown_error := graph_retained_program(&graph, default_check_description(), context.allocator)
			testing.expect_value(t, unknown_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, unknown.stage, semantic.Retained_Program_Stage.Resolution)
			strict, strict_error := graph_retained_program(&graph, default_check_description(), context.allocator, target_feature_mode = .Default_Strict)
			testing.expect_value(t, strict_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, strict.stage, semantic.Retained_Program_Stage.Resolution)
		}
	}
}

@(test)
graph_retained_program_checks_constant_sequences :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, accepted: bool}{
		{"/retained-constant-compound-sequence", true}, {"/retained-constant-compound-sequence-wrapped", true},
		{"/retained-constant-compound-short", true}, {"/retained-constant-compound-short-wrapped", true},
		{"/retained-constant-compound-over", false}, {"/retained-constant-compound-over-wrapped", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.accepted else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_private_constructed_types :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, accepted: bool}{
		{"/retained-private-constructed-simd", true}, {"/retained-private-constructed-simd-wrapped", true},
		{"/retained-private-constructed-record", true}, {"/retained-private-constructed-record-wrapped", true},
		{"/retained-private-constructed-enum", true}, {"/retained-private-constructed-enum-wrapped", true},
		{"/retained-private-constructed-selected", true}, {"/retained-private-constructed-selected-wrapped", true},
		{"/retained-private-constructed-unknown", false}, {"/retained-private-constructed-unknown-wrapped", false},
		{"/retained-private-constructed-cross", false}, {"/retained-private-constructed-cross-wrapped", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.accepted else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-private-constructed-cross" || example.path == "/retained-private-constructed-cross-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Identifier_Expression)
		}
	}
}

@(test)
graph_retained_program_checks_procedure_optimization :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, accepted: bool}{
		{"/retained-procedure-optimization", true}, {"/retained-procedure-optimization-wrapped", true},
		{"/retained-procedure-optimization-none", true}, {"/retained-procedure-optimization-none-wrapped", true},
		{"/retained-procedure-optimization-inline", false}, {"/retained-procedure-optimization-inline-wrapped", false},
		{"/retained-procedure-optimization-invalid", false}, {"/retained-procedure-optimization-invalid-wrapped", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.accepted else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_private_type_aliases :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, accepted: bool}{
		{"/retained-private-type-alias", true}, {"/retained-private-type-alias-wrapped", true},
		{"/retained-private-type-alias-selected", true}, {"/retained-private-type-alias-selected-wrapped", true},
		{"/retained-private-type-alias-unknown", false}, {"/retained-private-type-alias-unknown-wrapped", false},
		{"/retained-private-type-alias-cross", false}, {"/retained-private-type-alias-cross-wrapped", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.accepted else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-private-type-alias-cross" || example.path == "/retained-private-type-alias-cross-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Identifier_Expression)
		}
	}
}

@(test)
graph_retained_program_checks_instrumentation_policy :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-no-instrumentation", .Completeness}, {"/retained-no-instrumentation-wrapped", .Completeness},
		{"/retained-instrumentation-enabled", .Completeness}, {"/retained-instrumentation-enabled-wrapped", .Completeness},
		{"/retained-instrumentation-invalid", .Resolution}, {"/retained-instrumentation-invalid-wrapped", .Resolution},
		{"/retained-instrumentation-required", .Completeness}, {"/retained-instrumentation-required-wrapped", .Completeness},
		{"/retained-instrumentation-call", .Resolution}, {"/retained-instrumentation-call-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-instrumentation-call" || example.path == "/retained-instrumentation-call-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Call_Expression)
		}
	}
}

@(test)
graph_retained_program_checks_procedure_linkage :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage, first: syntax.Kind}{
		{"/retained-procedure-link", .Completeness, .File}, {"/retained-procedure-link-wrapped", .Completeness, .File},
		{"/retained-procedure-require-false", .Completeness, .File}, {"/retained-procedure-require-false-wrapped", .Completeness, .File},
		{"/retained-procedure-link-reserved", .Completeness, .Value_Declaration}, {"/retained-procedure-link-reserved-wrapped", .Completeness, .Value_Declaration},
		{"/retained-procedure-link-duplicate", .Completeness, .Value_Declaration}, {"/retained-procedure-link-duplicate-wrapped", .Completeness, .Value_Declaration},
		{"/retained-procedure-require-invalid", .Resolution, .Value_Declaration}, {"/retained-procedure-require-invalid-wrapped", .Resolution, .Value_Declaration},
		{"/retained-procedure-export", .Completeness, .File}, {"/retained-procedure-export-wrapped", .Completeness, .File},
		{"/retained-procedure-link-affixes", .Completeness, .File}, {"/retained-procedure-link-affixes-wrapped", .Completeness, .File},
		{"/retained-procedure-link-conflict", .Resolution, .Procedure_Expression}, {"/retained-procedure-link-conflict-wrapped", .Resolution, .Procedure_Expression},
		{"/retained-procedure-require-inline", .Completeness, .File}, {"/retained-procedure-require-inline-wrapped", .Completeness, .File},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage && result.first_kind == example.first, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-procedure-require-invalid" {
			testing.expect_value(t, result.first.start, u64(20))
			testing.expect_value(t, result.first.end, u64(21))
		} else if example.path == "/retained-procedure-require-invalid-wrapped" {
			testing.expect_value(t, result.first.start, u64(20))
			testing.expect_value(t, result.first.end, u64(23))
		}
	}
}

@(test)
graph_retained_program_checks_record_patterns :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, accepted: bool}{
		{"/retained-record-pattern-box", true}, {"/retained-record-pattern-box-wrapped", true},
		{"/retained-record-pattern-pair", true}, {"/retained-record-pattern-pair-wrapped", true},
		{"/retained-record-pattern-value", true}, {"/retained-record-pattern-value-wrapped", true},
		{"/retained-record-pattern-box-call", true}, {"/retained-record-pattern-box-call-wrapped", true},
		{"/retained-record-pattern-pair-call", true}, {"/retained-record-pattern-pair-call-wrapped", true},
		{"/retained-record-pattern-value-call", true}, {"/retained-record-pattern-value-call-wrapped", true},
		{"/retained-record-pattern-prior", true}, {"/retained-record-pattern-prior-wrapped", true},
		{"/retained-record-pattern-named", true}, {"/retained-record-pattern-named-wrapped", true},
		{"/retained-record-pattern-duplicate", false}, {"/retained-record-pattern-duplicate-wrapped", false},
		{"/retained-record-pattern-few", false}, {"/retained-record-pattern-few-wrapped", false},
		{"/retained-record-pattern-many", false}, {"/retained-record-pattern-many-wrapped", false},
		{"/retained-record-pattern-value-for-type", false}, {"/retained-record-pattern-value-for-type-wrapped", false},
		{"/retained-record-pattern-type-for-value", false}, {"/retained-record-pattern-type-for-value-wrapped", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.accepted else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if !example.accepted {testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)}
	}
}

@(test)
graph_retained_program_checks_deferred_procedure_attributes :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage, call: bool}{
		{"/retained-deferred-procedure", .Completeness, false}, {"/retained-deferred-procedure-wrapped", .Completeness, false},
		{"/retained-deferred-procedure-call", .Bodies, true}, {"/retained-deferred-procedure-call-wrapped", .Bodies, true},
		{"/retained-deferred-procedure-mismatch", .Resolution, false}, {"/retained-deferred-procedure-mismatch-wrapped", .Resolution, false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.call {testing.expect_value(t, result.first_kind, syntax.Kind.Call_Expression)}
	}
}

@(test)
graph_retained_program_checks_lifecycle_signatures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-lifecycle", .Completeness}, {"/retained-lifecycle-wrapped", .Completeness},
		{"/retained-lifecycle-parameter", .Resolution}, {"/retained-lifecycle-parameter-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_selected_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-selected-procedure", .Completeness}, {"/retained-selected-procedure-wrapped", .Completeness},
		{"/retained-selected-procedure-body", .Bodies}, {"/retained-selected-procedure-body-wrapped", .Bodies},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_integer_conversion_calls :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-integer-conversion", .Completeness}, {"/retained-integer-conversion-wrapped", .Completeness},
		{"/retained-integer-conversion-overflow", .Resolution}, {"/retained-integer-conversion-overflow-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.stage == .Resolution {testing.expect_value(t, result.first_kind, syntax.Kind.Call_Expression)}
	}
}

@(test)
graph_retained_program_resolves_import_aliases :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, stage: semantic.Retained_Program_Stage}{
		{"/retained-import-alias", .Completeness}, {"/retained-import-alias-wrapped", .Completeness},
		{"/retained-import-alias-value", .Bodies}, {"/retained-import-alias-value-wrapped", .Bodies},
		{"/retained-import-alias-conditional", .Resolution}, {"/retained-import-alias-conditional-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_resolves_procedure_aliases :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-proc-alias", .Completeness}, {"/retained-proc-alias-wrapped", .Completeness},
		{"/retained-proc-alias-attribute", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_applies_procedure_checking_tags :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, global_disabled, covered: bool}{
		{"/retained-proc-no-bounds", false, true}, {"/retained-proc-no-bounds-wrapped", false, true},
		{"/retained-proc-bounds-override", false, false}, {"/retained-proc-bounds-tag", true, false},
		{"/retained-proc-global-no-bounds", true, false}, {"/retained-proc-nested-bounds", false, false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		root := "/runtime-context-default" if example.path == "/retained-proc-nested-bounds" else "/libs"
		graph_prepare(&graph, platform.Environment{graph_test_environment}, root, example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		flags := [?]semantic.Retained_Universe_Flag_Value{{.No_Bounds_Check, example.global_disabled}}
		metadata := semantic.Retained_Universe_Metadata{flags = flags[:]}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator, metadata = metadata)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Bodies
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if !example.covered {testing.expect_value(t, result.first_kind, syntax.Kind.Index_Expression)}
	}
}

@(test)
graph_retained_program_checks_explicit_type_parameters :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-generic-type-parameter", "/retained-generic-type-parameter-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_resolves_local_builtin_aliases :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-builtin-alias-local", "/retained-builtin-alias-local-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_resolves_builtin_aliases :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage, builtin: bool}{
		{"/retained-builtin-alias", .Completeness, false}, {"/retained-builtin-alias-wrapped", .Completeness, false},
		{"/retained-builtin-alias-attribute", .Resolution, false}, {"/retained-builtin-alias-unknown-call", .Bodies, true},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		testing.expect_value(t, result.first_is_builtin, example.builtin)
	}
}

@(test)
graph_retained_program_checks_private_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-private-proc", .Completeness}, {"/retained-private-proc-wrapped", .Completeness},
		{"/retained-private-proc-required", .Completeness}, {"/retained-private-proc-cross-file", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_prepares_diverging_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-diverging", .Completeness}, {"/retained-diverging-wrapped", .Completeness},
		{"/retained-diverging-required", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-diverging-required" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
		}
	}
}

@(test)
graph_retained_program_checks_private_variables :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, covered: bool}{
		{"/retained-private-var", true}, {"/retained-private-var-wrapped", true},
		{"/retained-private-var-unknown", false}, {"/retained-private-var-cross-file", false},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if example.covered else .Resolution
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_prepares_inlined_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {root, path: string, expected: semantic.Retained_Program_Stage}{
		{"/libs", "/retained-inline", .Completeness}, {"/libs", "/retained-inline-wrapped", .Completeness},
		{"/libs", "/retained-inline-conflict", .Bodies}, {"/runtime-inline", "/retained-inline-runtime", .Completeness},
		{"/libs", "/retained-inline-local", .Completeness}, {"/libs", "/retained-inline-local-wrapped", .Completeness},
		{"/libs", "/retained-inline-call", .Completeness}, {"/libs", "/retained-inline-call-wrapped", .Completeness},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, example.root, example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_reports_inline_call_conflict :: proc(t: ^testing.T) {
	for example in ([?]struct {path, prefix, call: string}{
		{"/retained-inline-call-conflict", "package p\nf :: #force_no_inline proc \"contextless\" (x: int) -> int {return x}\ng :: proc \"contextless\" (x: int) -> int {return #force_inline ", "f(x)"},
		{"/retained-inline-call-conflict-wrapped", "package p\nf :: (#force_no_inline (proc \"contextless\" (x: int) -> int {return x}))\ng :: proc \"contextless\" (x: int) -> int {return (#force_inline ", "(f)((x))"},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Bodies)
		testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Expression)
		testing.expect_value(t, result.first.start, u64(len(example.prefix)))
		testing.expect_value(t, result.first.end, u64(len(example.prefix) + len(example.call)))
	}
}

@(test)
graph_retained_program_checks_optional_assertion_declarations :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-assertion-multi", "/retained-assertion-multi-wrapped", "/retained-assertion-union", "/retained-assertion-union-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_trials_slice_groups :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, ambiguous: bool}{
		{"/retained-group-slice", false}, {"/retained-group-slice-wrapped", false},
		{"/retained-group-slice-expression", false}, {"/retained-group-slice-expression-wrapped", false},
		{"/retained-group-common-hint", false}, {"/retained-group-common-hint-wrapped", false},
		{"/retained-group-hint-arity", false}, {"/retained-group-hint-arity-wrapped", false},
		{"/retained-group-slice-direct", false},
		{"/retained-group-slice-rank", false}, {"/retained-group-slice-rank-wrapped", false},
		{"/retained-group-slice-rank-bound", false}, {"/retained-group-slice-rank-bound-wrapped", false},
		{"/retained-group-slice-string", false}, {"/retained-group-slice-string-wrapped", false},
		{"/retained-group-string-direct", false},
		{"/retained-group-slice-ambiguous", true}, {"/retained-group-slice-ambiguous-wrapped", true},
		{"/retained-group-enum-constraint", true}, {"/retained-group-enum-constraint-wrapped", true},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Bodies if example.ambiguous else .Completeness
		testing.expectf(t, result.stage == expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.ambiguous {testing.expect_value(t, result.first_kind, syntax.Kind.Call_Expression)}
	}
}

// Reference: m3generics_group_deferred_selector and its wrapped form.
@(test)
graph_retained_program_preserves_deferred_group_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, kind: syntax.Kind}{
		{"/retained-group-deferred-selector", .Implicit_Selector_Expression},
		{"/retained-group-deferred-selector-wrapped", .Parenthesized_Expression},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Bodies)
		testing.expect_value(t, result.first_kind, example.kind)
	}
}

@(test)
graph_retained_program_defers_generic_procedure_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-deferred", .Completeness}, {"/retained-generic-deferred-wrapped", .Completeness},
		{"/retained-generic-deferred-missing", .Resolution}, {"/retained-generic-deferred-duplicate", .Resolution},
		{"/retained-generic-deferred-unknown", .Resolution}, {"/retained-generic-deferred-entry", .Resolution},
		{"/retained-generic-deferred-call", .Bodies}, {"/retained-generic-deferred-bad-value", .Resolution},
		{"/retained-generic-specialization-self", .Resolution}, {"/retained-generic-specialization-self-wrapped", .Resolution},
		{"/retained-generic-specialization-outer", .Completeness}, {"/retained-generic-specialization-outer-wrapped", .Completeness},
		{"/retained-generic-specialization-group", .Completeness}, {"/retained-generic-specialization-group-wrapped", .Completeness},
		{"/retained-generic-specialization-duplicate", .Resolution}, {"/retained-generic-specialization-duplicate-wrapped", .Resolution},
		{"/retained-generic-specialization-alias", .Resolution}, {"/retained-generic-specialization-alias-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = example.path != "/retained-generic-deferred-entry"
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-generic-specialization-duplicate" || example.path == "/retained-generic-specialization-duplicate-wrapped" ||
		   example.path == "/retained-generic-specialization-alias" || example.path == "/retained-generic-specialization-alias-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)
		}
	}
}

@(test)
graph_retained_program_defers_flagged_generic_headers :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-flagged", .Completeness}, {"/retained-generic-flagged-wrapped", .Completeness},
		{"/retained-generic-flagged-invalid", .Resolution}, {"/retained-generic-flagged-invalid-wrapped", .Resolution},
		{"/retained-generic-flagged-shadow", .Resolution}, {"/retained-generic-flagged-shadow-wrapped", .Resolution},
		{"/retained-generic-flagged-alias", .Completeness}, {"/retained-generic-flagged-alias-wrapped", .Completeness},
		{"/retained-generic-flagged-type-shadow", .Resolution}, {"/retained-generic-flagged-type-shadow-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_generic_capacities :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-capacity", .Completeness}, {"/retained-generic-capacity-wrapped", .Completeness},
		{"/retained-generic-capacity-value", .Completeness}, {"/retained-generic-capacity-value-wrapped", .Completeness},
		{"/retained-generic-capacity-invalid", .Resolution}, {"/retained-generic-capacity-invalid-wrapped", .Resolution},
		{"/retained-generic-capacity-specialized", .Resolution}, {"/retained-generic-capacity-specialized-wrapped", .Resolution},
		{"/retained-generic-capacity-typeid", .Resolution}, {"/retained-generic-capacity-typeid-wrapped", .Resolution},
		{"/retained-generic-capacity-constrained", .Resolution}, {"/retained-generic-capacity-constrained-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_polymorphic_soa :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-soa", .Completeness}, {"/retained-generic-soa-wrapped", .Completeness},
		{"/retained-generic-soa-previous", .Completeness}, {"/retained-generic-soa-previous-wrapped", .Completeness},
		{"/retained-generic-soa-concrete", .Resolution}, {"/retained-generic-soa-concrete-wrapped", .Resolution},
		{"/retained-generic-soa-typeid", .Resolution}, {"/retained-generic-soa-typeid-wrapped", .Resolution},
		{"/retained-generic-soa-fixed-capacity", .Resolution}, {"/retained-generic-soa-fixed-capacity-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-soa", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_generic_aggregate_groups :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-aggregate-group", .Completeness}, {"/retained-generic-aggregate-group-wrapped", .Completeness},
		{"/retained-generic-aggregate-capacity-duplicate", .Resolution}, {"/retained-generic-aggregate-capacity-duplicate-wrapped", .Resolution},
		{"/retained-generic-aggregate-soa-duplicate", .Resolution}, {"/retained-generic-aggregate-soa-duplicate-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-soa", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.expected == .Resolution {testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)}
	}
}

@(test)
graph_retained_program_defers_generic_named_results :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-named-result", .Completeness}, {"/retained-generic-named-result-wrapped", .Completeness},
		{"/retained-generic-named-result-duplicate", .Resolution}, {"/retained-generic-named-result-duplicate-wrapped", .Resolution},
		{"/retained-generic-named-result-blank", .Resolution}, {"/retained-generic-named-result-blank-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_no_alias_parameters :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-no-alias", .Completeness}, {"/retained-no-alias-wrapped", .Completeness},
		{"/retained-no-alias-invalid", .Resolution}, {"/retained-no-alias-invalid-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_generic_maps :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-map", .Completeness}, {"/retained-generic-map-wrapped", .Completeness},
		{"/retained-generic-map-previous", .Completeness}, {"/retained-generic-map-previous-wrapped", .Completeness},
		{"/retained-generic-map-invalid", .Resolution}, {"/retained-generic-map-invalid-wrapped", .Resolution},
		{"/retained-generic-map-shadow", .Resolution}, {"/retained-generic-map-shadow-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-map", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", "/retained-generic-map", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
}

@(test)
graph_retained_program_checks_generic_map_groups :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-map-group", .Completeness}, {"/retained-generic-map-group-wrapped", .Completeness},
		{"/retained-generic-map-group-value", .Completeness}, {"/retained-generic-map-group-value-wrapped", .Completeness},
		{"/retained-generic-map-group-duplicate", .Resolution}, {"/retained-generic-map-group-duplicate-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-map", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.expected == .Resolution {testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)}
	}
}

@(test)
graph_retained_program_defers_generic_enum_results :: proc(t: ^testing.T) {
	for path in ([?]string{"/retained-generic-enum-result", "/retained-generic-enum-result-wrapped"}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%s: stage %v, first %v at %v", path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_concrete_groups :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-concrete-group", .Completeness}, {"/retained-concrete-group-wrapped", .Completeness},
		{"/retained-concrete-group-distinct", .Completeness}, {"/retained-concrete-group-distinct-wrapped", .Completeness},
		{"/retained-concrete-group-duplicate", .Resolution}, {"/retained-concrete-group-duplicate-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-group", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_generic_context_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-context-default", .Completeness}, {"/retained-generic-context-default-wrapped", .Completeness},
		{"/retained-generic-contextless-default", .Resolution}, {"/retained-generic-contextless-default-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-group", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_generic_optional_results :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-optional-alloc", .Completeness}, {"/retained-generic-optional-alloc-wrapped", .Completeness},
		{"/retained-optional-forward", .Completeness}, {"/retained-optional-forward-wrapped", .Completeness},
		{"/retained-generic-optional-bool", .Completeness}, {"/retained-generic-optional-bool-wrapped", .Completeness},
		{"/retained-generic-optional-wrong", .Resolution}, {"/retained-generic-optional-wrong-wrapped", .Resolution},
		{"/retained-generic-optional-typeid", .Resolution}, {"/retained-generic-optional-typeid-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-group", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_defers_specialized_typeid :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-specialized-typeid", .Completeness}, {"/retained-specialized-typeid-wrapped", .Completeness},
		{"/retained-specialized-typeid-optional", .Completeness}, {"/retained-specialized-typeid-optional-wrapped", .Completeness},
		{"/retained-specialized-typeid-self", .Resolution}, {"/retained-specialized-typeid-self-wrapped", .Resolution},
		{"/retained-specialized-typeid-duplicate", .Resolution}, {"/retained-specialized-typeid-duplicate-wrapped", .Resolution},
		{"/retained-specialized-typeid-parenthesized", .Resolution}, {"/retained-specialized-typeid-parenthesized-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_concrete_any_int :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-concrete-any-int", .Completeness}, {"/retained-concrete-any-int-wrapped", .Completeness},
		{"/retained-concrete-any-int-invalid", .Resolution}, {"/retained-concrete-any-int-invalid-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_specialized_typeid_groups :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-specialized-typeid-group", .Completeness}, {"/retained-specialized-typeid-group-wrapped", .Completeness},
		{"/retained-specialized-typeid-group-mixed", .Completeness}, {"/retained-specialized-typeid-group-mixed-wrapped", .Completeness},
		{"/retained-specialized-typeid-group-duplicate", .Resolution}, {"/retained-specialized-typeid-group-duplicate-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.expected == .Resolution {testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)}
	}
}

@(test)
graph_retained_program_defers_no_broadcast_templates :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-no-broadcast", .Completeness}, {"/retained-generic-no-broadcast-wrapped", .Completeness},
		{"/retained-generic-no-broadcast-value", .Completeness}, {"/retained-generic-no-broadcast-value-wrapped", .Completeness},
		{"/retained-generic-no-broadcast-invalid", .Resolution}, {"/retained-generic-no-broadcast-invalid-wrapped", .Resolution},
		{"/retained-generic-no-broadcast-group", .Resolution}, {"/retained-generic-no-broadcast-group-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-generic-no-broadcast-group" || example.path == "/retained-generic-no-broadcast-group-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)
		}
	}
}

@(test)
graph_retained_program_defers_variadic_templates :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-variadic", .Completeness}, {"/retained-generic-variadic-wrapped", .Completeness},
		{"/retained-generic-variadic-invalid", .Resolution}, {"/retained-generic-variadic-invalid-wrapped", .Resolution},
		{"/retained-generic-variadic-group", .Resolution}, {"/retained-generic-variadic-group-wrapped", .Resolution},
		{"/retained-generic-variadic-group-distinct", .Completeness}, {"/retained-generic-variadic-group-distinct-wrapped", .Completeness},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-location", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
		if example.path == "/retained-generic-variadic-group" || example.path == "/retained-generic-variadic-group-wrapped" {
			testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Group)
		}
	}
}

@(test)
graph_retained_program_defers_generic_bit_sets :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-generic-bit-set", .Completeness}, {"/retained-generic-bit-set-wrapped", .Completeness},
		{"/retained-generic-bit-set-ignored", .Completeness}, {"/retained-generic-bit-set-ignored-wrapped", .Completeness},
		{"/retained-generic-bit-set-unbound", .Resolution}, {"/retained-generic-bit-set-unbound-wrapped", .Resolution},
		{"/retained-generic-bit-set-invalid", .Resolution}, {"/retained-generic-bit-set-invalid-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_caller_expression_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-caller-expression", .Completeness}, {"/retained-caller-expression-wrapped", .Completeness},
		{"/retained-caller-expression-empty", .Completeness}, {"/retained-caller-expression-empty-wrapped", .Completeness},
		{"/retained-caller-expression-future", .Resolution}, {"/retained-caller-expression-future-wrapped", .Resolution},
		{"/retained-caller-expression-argument", .Resolution}, {"/retained-caller-expression-argument-wrapped", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_thread_local_variables :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-thread-local", .Completeness}, {"/retained-thread-local-wrapped", .Completeness},
		{"/retained-thread-local-invalid", .Resolution}, {"/retained-thread-local-init", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_resolves_selected_types :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-when-type", .Completeness}, {"/retained-when-type-wrapped", .Completeness},
		{"/retained-when-type-attribute", .Resolution}, {"/retained-when-type-missing", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_context_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {path: string, expected: semantic.Retained_Program_Stage}{
		{"/retained-context-default", .Completeness}, {"/retained-context-default-wrapped", .Completeness},
		{"/retained-context-default-contextless", .Resolution}, {"/retained-default-parameter", .Resolution},
		{"/retained-default-expression", .Resolution}, {"/retained-context-default-nested", .Resolution},
		{"/retained-context-result-default", .Resolution},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/runtime-context-default", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_checks_disabled_procedures :: proc(t: ^testing.T) {
	for example in ([?]struct {root, path: string, expected: semantic.Retained_Program_Stage}{
		{"/libs", "/retained-disabled-false", .Completeness}, {"/libs", "/retained-disabled-wrapped", .Completeness},
		{"/libs", "/retained-disabled-true", .Resolution}, {"/libs", "/retained-disabled-result", .Resolution},
		{"/runtime-disabled", "/retained-disabled-runtime", .Completeness},
	}) {
		fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, example.root, example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.expected, "%s: stage %v, first %v at %v", example.path, result.stage, result.first_kind, result.first)
	}
}

@(test)
graph_retained_program_uses_complete_package_inventory :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-package-inventory", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {return}
	result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
}

@(test)
graph_retained_program_applies_init_fini_policy :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	for example in ([?]struct {path: string, unknown: bool}{
		{"/retained-policy-init", false}, {"/retained-policy-fini", false},
		{"/retained-policy-init-unknown", true},
	}) {
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		graph.options.disable_init_fini = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", example.path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && !graph_retained_has_error(&graph)) {
			graph_free(&graph)
			return
		}
		result, error := graph_retained_program(&graph, default_check_description(), context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
		if example.unknown {
			testing.expect_value(t, result.first_kind, syntax.Kind.Identifier_Expression)
		} else {
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
			testing.expect_value(t, result.first.start, u64(18))
			testing.expect_value(t, result.first.end, u64(19))
		}
		graph_free(&graph)
	}
}

@(test)
graph_retained_checks_selected_declarations_and_fails_closed :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	for path in ([?]string{"/retained", "/retained-unknown", "/retained-intrinsic", "/retained-intrinsic-atomic", "/retained-intrinsic-fast", "/retained-intrinsic-fast-unknown", "/retained-import-when", "/retained-import-when-shadow", "/retained-builtin", "/retained-builtin-missing", "/retained-order", "/retained-enum", "/retained-census", "/retained-census-import", "/retained-directive", "/retained-true-directive", "/retained-signatures", "/retained-bodies", "/retained-shadow", "/retained-conditional-shadow", "/retained-using", "/retained-foreign-when", "/retained-generic", "/multi", "/explicit"}) {
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expectf(t, !graph.tool_failure && graph.finding_count == 0,
			"graph %s failed: %s (%d findings)", path, graph.tool_message, graph.finding_count) {
			for finding in graph.findings[:graph.finding_count] {
				testing.expectf(t, false, "graph finding: %s", finding.message.message)
			}
			graph_free(&graph)
			return
		}
		messages: [8]diagnostic.Message
		labels: [16]diagnostic.Label
		notes: [16]string
		text: [4096]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
		builtins: [16]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = builtins[:]}
		coverage := make([]Retained_Graph_Package_Coverage, graph.package_count, context.allocator)
		if !testing.expect_value(t, len(coverage), graph.package_count) {graph_free(&graph); return}
		result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator, coverage, true, fast_math_known = path == "/retained-intrinsic-fast")
		testing.expectf(t, error == .Uncovered_Construct, "graph %s returned %v", path, error)
		testing.expectf(t, result.pending_collection_complete, "graph %s did not complete pending collection", path)
		switch path {
		case "/retained-generic":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.resolved, 0)
		case "/retained":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.files, 3)
			testing.expect_value(t, result.whens, 1)
			testing.expect_value(t, coverage[0].whens_attempted, u64(1))
			testing.expect_value(t, coverage[0].whens_checked, u64(1))
			testing.expect_value(t, result.declarations, 3)
			testing.expect_value(t, result.resolved, 3)
			testing.expect_value(t, coverage[0].resolution_attempted, u64(3))
			testing.expect_value(t, coverage[0].resolution_checked, u64(3))
			testing.expect_value(t, coverage[0].resolution_attempted_kinds[int(semantic.Symbol_Kind.Constant)], u64(3))
			testing.expect_value(t, coverage[0].resolution_checked_kinds[int(semantic.Symbol_Kind.Constant)], u64(3))
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, report.node_total, u64(0))
		case "/multi":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Names)
			testing.expect(t, result.first.file != 0)
		case "/retained-unknown":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.When)
			testing.expect_value(t, result.declarations, 1)
			testing.expect_value(t, result.resolved, 0)
			testing.expect_value(t, result.first_kind, syntax.Kind.When_Statement)
			testing.expect_value(t, coverage[0].whens_attempted, u64(1))
			testing.expect_value(t, coverage[0].whens_checked, u64(0))
		case "/retained-foreign-when":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.whens, 1)
			testing.expect_value(t, result.declarations, 1)
			testing.expect_value(t, coverage[0].whens_attempted, u64(1))
			testing.expect_value(t, coverage[0].whens_checked, u64(1))
		case "/retained-intrinsic":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.resolved, 1)
			testing.expect_value(t, report.builtin_total, u64(0))
		case "/retained-intrinsic-atomic":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.resolved, 2)
		case "/retained-intrinsic-fast":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.resolved, 2)
		case "/retained-intrinsic-fast-unknown":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.resolved, 0)
		case "/retained-import-when":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.whens, 1)
			testing.expect_value(t, result.resolved, 1)
		case "/retained-import-when-shadow":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.When)
			testing.expect_value(t, result.resolved, 0)
		case "/retained-builtin":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 2)
			testing.expect_value(t, result.direct_imports, 2)
			testing.expect_value(t, result.resolved, 2)
		case "/retained-builtin-missing":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, sink.message_count, 0)
		case "/retained-order":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.first.start, u64(24))
			testing.expect_value(t, sink.message_count, 0)
		case "/retained-enum":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.resolved, 2)
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, report.node_total, u64(0))
		case "/retained-census":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.first_kind, syntax.Kind.File)
			testing.expect_value(t, coverage[0].files, 2)
			testing.expect_value(t, coverage[0].blocked_bodies, u64(3))
			testing.expect_value(t, coverage[0].syntax_kinds[int(syntax.Kind.Procedure_Expression)], u64(3))
			testing.expect(t, coverage[0].syntax_first[int(syntax.Kind.Procedure_Expression)].file != 0)
			testing.expect_value(t, coverage[0].source_procedures, u64(1))
			testing.expect(t, coverage[0].first_source_procedure.file != 0)
			testing.expect_value(t, coverage[0].signatures_attempted, u64(1))
			testing.expect_value(t, coverage[0].signatures_prepared, u64(1))
			testing.expect(t, coverage[0].first_blocked_body.file != 0)
			testing.expect_value(t, coverage[0].collection_kinds[int(syntax.Kind.Expression_Statement)], u64(1))
			testing.expect_value(t, coverage[0].collection_first[int(syntax.Kind.Expression_Statement)], coverage[0].first_collection)
			testing.expect(t, coverage[0].first_collection.file != 0)
			testing.expect_value(t, coverage[0].first_collection_kind, syntax.Kind.Expression_Statement)
			testing.expect_value(t, coverage[graph.runtime_index].blocked_bodies, u64(0))
			testing.expect_value(t, coverage[graph.runtime_index].walk_rank, 1)
			testing.expect_value(t, coverage[0].walk_rank, 2)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Procedure_Expression)], u64(0))
			plain_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
			plain_report := semantic.Uncovered_Report{builtins = builtins[:]}
			plain, plain_error := graph_retained_probe(&graph, default_check_description(), &plain_sink, &plain_report, context.allocator)
			testing.expect_value(t, plain_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, plain.stage, Retained_Graph_Stage.Collection)
			testing.expect_value(t, plain.first_kind, syntax.Kind.Expression_Statement)
		case "/retained-census-import":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, coverage[0].attributed_imports, u64(1))
			testing.expect(t, coverage[0].first_attributed_import.file != 0)
			testing.expect_value(t, coverage[0].nested_imports, u64(0))
			testing.expect_value(t, coverage[0].blocked_bodies, u64(1))
			testing.expect_value(t, coverage[0].source_procedures, u64(1))
			testing.expect_value(t, coverage[0].collection_kinds[int(syntax.Kind.Expression_Statement)], u64(1))
			plain_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
			plain_report := semantic.Uncovered_Report{builtins = builtins[:]}
			plain, plain_error := graph_retained_probe(&graph, default_check_description(), &plain_sink, &plain_report, context.allocator)
			testing.expect_value(t, plain_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, plain.stage, Retained_Graph_Stage.Imports)
			testing.expect(t, !plain.pending_collection_complete)
			testing.expect_value(t, plain.first_kind, syntax.Kind.Import_Declaration)
		case "/retained-directive":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Directives)
			testing.expect_value(t, result.first_kind, syntax.Kind.Expression_Statement)
			testing.expect_value(t, result.resolved, 1)
			testing.expect_value(t, result.directives_attempted, 1)
			testing.expect_value(t, result.directives_checked, 0)
			testing.expect_value(t, coverage[0].directives_attempted, u64(1))
			testing.expect_value(t, coverage[0].directives_checked, u64(0))
			plain_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
			plain_report := semantic.Uncovered_Report{builtins = builtins[:]}
			plain, plain_error := graph_retained_probe(&graph, default_check_description(), &plain_sink, &plain_report, context.allocator)
			testing.expect_value(t, plain_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, plain.stage, Retained_Graph_Stage.Collection)
		case "/retained-true-directive":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.resolved, 1)
			testing.expect_value(t, result.directives_attempted, 1)
			testing.expect_value(t, result.directives_checked, 1)
			testing.expect_value(t, coverage[0].directives_checked, u64(1))
			testing.expect_value(t, sink.message_count, 0)
			plain_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
			plain_report := semantic.Uncovered_Report{builtins = builtins[:]}
			plain, plain_error := graph_retained_probe(&graph, default_check_description(), &plain_sink, &plain_report, context.allocator)
			testing.expect_value(t, plain_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, plain.stage, Retained_Graph_Stage.Collection)
		case "/retained-signatures":
			testing.expect_value(t, coverage[0].source_procedures, u64(3))
			testing.expect_value(t, coverage[0].signatures_attempted, u64(3))
			testing.expect_value(t, coverage[0].signatures_prepared, u64(2))
			testing.expect_value(t, coverage[0].signature_kinds[int(syntax.Kind.Procedure_Type)], u64(1))
		case "/retained-bodies":
			testing.expect_value(t, coverage[0].signatures_attempted, u64(5))
			testing.expect_value(t, coverage[0].signatures_prepared, u64(5))
			testing.expect_value(t, coverage[0].bodies_attempted, u64(2))
			testing.expect_value(t, coverage[0].bodies_checked, u64(2))
			testing.expect_value(t, coverage[0].bodies_deferred, u64(3))
		case "/retained-shadow":
			testing.expect_value(t, coverage[0].signatures_attempted, u64(1))
			testing.expect_value(t, coverage[0].signatures_prepared, u64(0))
		case "/retained-conditional-shadow", "/retained-using":
			testing.expect_value(t, coverage[0].signatures_attempted, u64(1))
			testing.expect_value(t, coverage[0].signatures_prepared, u64(0))
			if path == "/retained-using" {
				testing.expect_value(t, coverage[0].collection_kinds[int(syntax.Kind.Value_Declaration)], u64(1))
			}
		case "/explicit":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.first_kind, syntax.Kind.File)
			testing.expect_value(t, report.node_total, u64(0))
		}
		delete(coverage)
		graph_free(&graph)
	}
}

// Reference: m3decl_universe_identity and m3decl_universe_integer_default.
@(test)
graph_retained_uses_injected_universe_metadata :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-metadata", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0) {return}
	for known in ([?]bool{false, true}) {
		messages: [8]diagnostic.Message
		text: [4096]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		report: semantic.Uncovered_Report
		strings := [?]semantic.Retained_Universe_String_Value{{.Vendor, "selected"}}
		metadata := semantic.Retained_Universe_Metadata{}
		if known {
			metadata.strings = strings[:]
			metadata.compile_timestamp_known = true
			metadata.compile_timestamp = 123
		}
		result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator, nil, false, &metadata)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		if known {
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.whens, 2)
			testing.expect_value(t, result.resolved, 2)
		} else {
			testing.expect_value(t, result.stage, Retained_Graph_Stage.When)
		}
	}
}

// Reference: m3decl_universe_policy_enabled, m3decl_allocator_nil, m3decl_universe_f16 and m3decl_intrinsics_fast_math.
@(test)
graph_retained_census_composes_selected_policy :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	graph.options.no_entry_point = true
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained-policy", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0) {return}
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	bits: [vet_end + 15]u8
	for &value in bits {value = '0'}
	bits[vet_end + 8], bits[vet_end + 13] = '1', '1'
	policy_flags: [7]semantic.Retained_Universe_Flag_Value
	_, _, policy, ok := graph_retained_options(string(bits[:]), &policy_flags)
	if !testing.expect(t, ok) {return}
	flags: [10]semantic.Retained_Universe_Flag_Value
	metadata := graph_retained_census_metadata(default_check_description(), &flags, policy)
	for mode in 0..<3 {
		messages: [8]diagnostic.Message
		text: [4096]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		report: semantic.Uncovered_Report
		empty := semantic.Retained_Universe_Metadata{}
		supplied := &metadata
		if mode == 0 {supplied = &empty}
		result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator, nil, false, supplied, mode == 2)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		switch mode {
		case 0:
			testing.expect_value(t, result.stage, Retained_Graph_Stage.When)
		case 1:
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.whens, 4)
		case 2:
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.whens, 4)
			testing.expect_value(t, result.resolved, 5)
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}

@(test)
graph_retained_reports_missing_entry_without_authorizing_compilation :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	graph := graph_create(fs, context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/retained", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	report: semantic.Uncovered_Report
	result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Graph_Stage.Entry)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Undefined entry point procedure 'main'")
		testing.expect_value(t, messages[0].primary, result.first)
	}
}

@(private="package", require_results)
graph_retained_options :: proc(encoded: string, flags: ^[7]semantic.Retained_Universe_Flag_Value) -> (semantic.Check_Options, semantic.Retained_Source_Location_Policy, semantic.Retained_Universe_Metadata, bool) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	if len(encoded) != 4 && len(encoded) != vet_end && len(encoded) != vet_end + 5 && len(encoded) != vet_end + 8 && len(encoded) != vet_end + 15 && len(encoded) != vet_end + 18 {
		return {}, .Unknown, {}, false
	}
	for value in encoded {
		if value != '0' && value != '1' {return {}, .Unknown, {}, false}
	}
	options := semantic.Check_Options{
		no_entry_point = encoded[0] == '1', strict_style = encoded[1] == '1',
		warnings_as_errors = encoded[3] == '1',
	}
	if encoded[2] == '1' {
		options.vet = {.Unused_Variables, .Unused_Imports, .Shadowing, .Using_Statement, .Deprecated, .Cast, .When_Shadowing}
	}
	for value, index in encoded[4:min(len(encoded), vet_end)] {
		if value == '1' {options.vet += {semantic.Vet_Flag(index)}}
	}
	if len(encoded) > vet_end {
		options.no_rtti = encoded[vet_end] == '1'
		for value, index in encoded[vet_end + 1:vet_end + 5] {
			if value == '0' {continue}
			if options.integer_division_by_zero != .Unspecified {return {}, .Unknown, {}, false}
			options.integer_division_by_zero = semantic.Integer_Division_By_Zero(index + 1)
		}
	}
	location := semantic.Retained_Source_Location_Policy.Unknown
	if len(encoded) >= vet_end + 8 {
		for value, index in encoded[vet_end + 5:vet_end + 8] {
			if value == '0' {continue}
			if location != .Unknown {return {}, .Unknown, {}, false}
			location = semantic.Retained_Source_Location_Policy(index + 1)
		}
	}
	metadata: semantic.Retained_Universe_Metadata
	if len(encoded) >= vet_end + 15 {
		policy := encoded[vet_end + 8:vet_end + 15]
		if flags == nil || policy[5] == '1' && policy[6] == '1' {return {}, .Unknown, {}, false}
		flag_names := [?]semantic.Retained_Universe_Flag{.Debug, .Disable_Assert, .No_Bounds_Check, .No_Type_Assert, .Foreign_Error_Procedures}
		for flag, index in flag_names {
			flags[index] = {flag, policy[index] == '1'}
		}
		flags[5], flags[6] = {.Test, false}, {.No_CRT, false}
		metadata.flags = flags[:]
		metadata.bedrock_known = true
		metadata.build_mode = .Executable
		metadata.subtarget = .Default
		metadata.optimization = .None if policy[0] == '1' else .Minimal
		metadata.sanitizer_known = true
		metadata.nil_allocator_known, metadata.panic_allocator_known = true, true
		metadata.nil_allocator, metadata.panic_allocator = policy[5] == '1', policy[6] == '1'
	}
	if len(encoded) == vet_end + 18 {
		options.bedrock = encoded[vet_end + 15] == '1'
		options.disable_non_constant_globals = options.bedrock || encoded[vet_end + 16] == '1'
		options.disable_init_fini = options.bedrock || encoded[vet_end + 17] == '1'
		if options.bedrock {
			options.no_rtti = true
			metadata.bedrock = true
			metadata.nil_allocator = true
		}
	}
	return options, location, metadata, true
}

@(private="package", require_results)
graph_retained_option_string :: proc(data: []u8, offset: ^int) -> (string, bool) {
	if offset^ < 0 || offset^ > len(data) || len(data) - offset^ < 4 {return "", false}
	size := u32(data[offset^]) | u32(data[offset^ + 1]) << 8 |
	        u32(data[offset^ + 2]) << 16 | u32(data[offset^ + 3]) << 24
	offset^ += 4
	if u64(size) > u64(len(data) - offset^) || size == 0 {return "", false}
	value := string(data[offset^:offset^ + int(size)])
	offset^ += int(size)
	return value, true
}

@(private="package", require_results)
graph_retained_string_options :: proc(data: []u8, definitions: ^[dynamic]semantic.Definition, attributes, vet_packages, collections: ^[dynamic]string) -> bool {
	offset := 0
	for offset < len(data) {
		kind := data[offset]
		offset += 1
		name, ok := graph_retained_option_string(data, &offset)
		if !ok {return false}
		switch kind {
		case 'D':
			value, valid := graph_retained_option_string(data, &offset)
			if !valid {return false}
			for item in definitions^ {
				if item.name == name {return false}
			}
			if append(definitions, semantic.Definition{name, value}) != 1 {return false}
		case 'A':
			if append(attributes, name) != 1 {return false}
		case 'V':
			if append(vet_packages, name) != 1 {return false}
		case 'C':
			prefix := "-collection:"
			if len(name) <= len(prefix) || name[:len(prefix)] != prefix {return false}
			equal := len(prefix)
			for equal < len(name) && name[equal] != '=' {equal += 1}
			if equal == len(prefix) || equal >= len(name) - 1 ||
			   !graph_import_implicit_name_supported(name[len(prefix):equal]) {return false}
			if append(collections, name) != 1 {return false}
		case:
			return false
		}
	}
	return true
}

@(private="package", require_results)
graph_retained_read_options :: proc(files: platform.File_System, path: string, allocator: mem.Allocator) -> ([]u8, int, bool) {
	size := 256
	for {
		data := make([]u8, size, allocator)
		if len(data) != size {return nil, 0, false}
		count, error := files.read_file(path, data)
		if error == .None {return data, count, true}
		delete(data, allocator)
		if error != .Too_Large || size > max(int) / 2 {return nil, 0, false}
		size *= 2
	}
}

@(test)
graph_retained_string_options_preserve_values :: proc(t: ^testing.T) {
	data := []u8{'D', 1, 0, 0, 0, 'X', 3, 0, 0, 0, 'a', '=', 'b', 'A', 1, 0, 0, 0, 'Y', 'V', 1, 0, 0, 0, 'p',
	             'C', 15, 0, 0, 0, '-', 'c', 'o', 'l', 'l', 'e', 'c', 't', 'i', 'o', 'n', ':', 'c', '=', '.'}
	definitions: [dynamic]semantic.Definition
	attributes: [dynamic]string
	vet_packages: [dynamic]string
	collections: [dynamic]string
	defer delete(definitions)
	defer delete(attributes)
	defer delete(vet_packages)
	defer delete(collections)
	if !testing.expect(t, graph_retained_string_options(data, &definitions, &attributes, &vet_packages, &collections)) {return}
	testing.expect_value(t, definitions[0].name, "X")
	testing.expect_value(t, definitions[0].value, "a=b")
	testing.expect_value(t, attributes[0], "Y")
	testing.expect_value(t, vet_packages[0], "p")
	testing.expect_value(t, collections[0], "-collection:c=.")
	bad := []u8{'A', 2, 0, 0, 0, 'X'}
	testing.expect(t, !graph_retained_string_options(bad, &definitions, &attributes, &vet_packages, &collections))
}

@(test)
graph_retained_options_preserve_individual_vet_flags :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	bits: [vet_end + 8]u8
	for &value in bits {value = '0'}
	bits[0], bits[3] = '1', '1'
	bits[4 + int(semantic.Vet_Flag.Style)] = '1'
	bits[4 + int(semantic.Vet_Flag.Unused_Imports)] = '1'
	bits[vet_end], bits[vet_end + 2] = '1', '1'
	bits[vet_end + 6] = '1'
	flags: [7]semantic.Retained_Universe_Flag_Value
	options, location, metadata, ok := graph_retained_options(string(bits[:]), &flags)
	testing.expect(t, ok && options.no_entry_point && options.warnings_as_errors)
	testing.expect(t, .Style in options.vet && .Unused_Imports in options.vet)
	testing.expect(t, .Unused_Variables not_in options.vet && .Cast not_in options.vet)
	testing.expect(t, options.no_rtti && options.integer_division_by_zero == .Zero)
	testing.expect_value(t, location, semantic.Retained_Source_Location_Policy.Filename)
	testing.expect(t, len(metadata.flags) == 0 && !metadata.nil_allocator_known &&
	                  !metadata.bedrock_known && metadata.build_mode == .Unknown && !metadata.sanitizer_known)
	bits[vet_end + 1] = '1'
	_, _, _, duplicate := graph_retained_options(string(bits[:]), &flags)
	testing.expect(t, !duplicate)
	_, _, _, invalid := graph_retained_options("001x", &flags)
	testing.expect(t, !invalid)
}

@(test)
graph_retained_options_forward_universe_policy :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	bits: [vet_end + 15]u8
	for &value in bits {value = '0'}
	bits[vet_end + 8], bits[vet_end + 10], bits[vet_end + 12], bits[vet_end + 13] = '1', '1', '1', '1'
	flags: [7]semantic.Retained_Universe_Flag_Value
	_, _, metadata, ok := graph_retained_options(string(bits[:]), &flags)
	if !testing.expect(t, ok && len(metadata.flags) == 7) {return}
	testing.expect(t, metadata.flags[0].flag == .Debug && metadata.flags[0].value)
	testing.expect(t, metadata.flags[1].flag == .Disable_Assert && !metadata.flags[1].value)
	testing.expect(t, metadata.flags[2].flag == .No_Bounds_Check && metadata.flags[2].value)
	testing.expect(t, metadata.flags[4].flag == .Foreign_Error_Procedures && metadata.flags[4].value)
	testing.expect(t, metadata.flags[5].flag == .Test && !metadata.flags[5].value)
	testing.expect(t, metadata.flags[6].flag == .No_CRT && !metadata.flags[6].value)
	testing.expect(t, metadata.bedrock_known && !metadata.bedrock)
	testing.expect_value(t, metadata.build_mode, semantic.Retained_Build_Mode.Executable)
	testing.expect(t, metadata.sanitizer_known && metadata.sanitizer_mask == 0)
	testing.expect(t, metadata.nil_allocator_known && metadata.nil_allocator && metadata.panic_allocator_known && !metadata.panic_allocator)
	bits[vet_end + 14] = '1'
	_, _, _, valid := graph_retained_options(string(bits[:]), &flags)
	testing.expect(t, !valid)
}

@(test)
graph_retained_options_forward_bedrock_and_independent_policies :: proc(t: ^testing.T) {
	vet_end :: 4 + int(semantic.Vet_Flag.When_Shadowing) + 1
	bits: [vet_end + 18]u8
	for &value in bits {value = '0'}
	bits[vet_end + 14] = '1'
	bits[vet_end + 15] = '1'
	flags: [7]semantic.Retained_Universe_Flag_Value
	options, _, metadata, ok := graph_retained_options(string(bits[:]), &flags)
	testing.expect(t, ok && options.bedrock && options.no_rtti &&
	                  options.disable_init_fini && options.disable_non_constant_globals)
	testing.expect(t, metadata.bedrock_known && metadata.bedrock && metadata.nil_allocator &&
	                  metadata.panic_allocator)
	bits[vet_end + 15] = '0'
	bits[vet_end + 17] = '1'
	options, _, metadata, ok = graph_retained_options(string(bits[:]), &flags)
	testing.expect(t, ok && !options.bedrock && !options.no_rtti && options.disable_init_fini &&
	                  !options.disable_non_constant_globals && !metadata.bedrock && !metadata.nil_allocator)
}

@(private="package", require_results)
graph_retained_target_description :: proc(config: Build_Config, selected: string) -> (target.Description, bool) {
	if selected == "" {return check_description_for_config(config)}
	description: target.Description
	switch selected {
	case "windows_amd64": description = target.windows_amd64()
	case "linux_arm64": description = target.linux_arm64()
	case "js_wasm32": description = target.js_wasm32()
	case "freestanding_amd64_win64": description = target.freestanding_amd64_win64()
	case: return {}, false
	}
	if description.operating_system != config.os || description.architecture != config.arch {return {}, false}
	return description, true
}

@(test)
graph_retained_target_selection :: proc(t: ^testing.T) {
	cases := [?]struct {name, os, arch: string}{
		{"windows_amd64", "windows", "amd64"},
		{"linux_arm64", "linux", "arm64"},
		{"js_wasm32", "js", "wasm32"},
		{"freestanding_amd64_win64", "freestanding", "amd64"},
	}
	for item in cases {
		selected, ok := graph_retained_target_description({item.os, item.arch}, item.name)
		testing.expect(t, ok && selected.operating_system == item.os && selected.architecture == item.arch)
		_, mismatch := graph_retained_target_description({"windows", "amd64"}, item.name)
		testing.expect_value(t, mismatch, item.name == "windows_amd64")
	}
	_, ok := graph_retained_target_description({"freestanding", "amd64"}, "freestanding_amd64")
	testing.expect(t, !ok)
}

when #config(THOR_M3_COVERAGE, false) {
	@(test)
	graph_retained_development :: proc(t: ^testing.T) {
		root_storage, input_storage, suffix_storage, os_storage, arch_storage, target_storage, output_storage, option_storage, limit_storage, json_storage, string_storage, style_storage, panic_storage, intrinsic_storage, feature_storage, base_feature_storage, reference_storage, census_storage: [8192]u8
		environment := platform.default_environment()
		root_size, root_error := environment.read("THOR_M3_ROOT", root_storage[:])
		input_size, input_error := environment.read("THOR_M3_INPUT", input_storage[:])
		suffix_size, suffix_error := environment.read("THOR_M3_SUFFIX", suffix_storage[:])
		os_size, os_error := environment.read("THOR_M3_OS", os_storage[:])
		arch_size, arch_error := environment.read("THOR_M3_ARCH", arch_storage[:])
		target_size, target_error := environment.read("THOR_M3_TARGET", target_storage[:])
		output_size, output_error := environment.read("THOR_M3_OUTPUT", output_storage[:])
		census_size, census_error := environment.read("THOR_M3_BODY_CENSUS", census_storage[:])
		if census_error == .None {
			if !testing.expect(t, census_size > 0 && output_error == .None && output_size > 0) {return}
		} else if !testing.expect(t, census_error == .Not_Found) {return}
		option_size, option_error := environment.read("THOR_M3_OPTIONS", option_storage[:])
		limit_size, limit_error := environment.read("THOR_M3_ERROR_LIMIT", limit_storage[:])
		json_size, json_error := environment.read("THOR_M3_JSON_ERRORS", json_storage[:])
		string_size, string_error := environment.read("THOR_M3_STRING_OPTIONS", string_storage[:])
		style_size, style_error := environment.read("THOR_M3_ERROR_POS_STYLE", style_storage[:])
		panic_size, panic_error := environment.read("THOR_M3_PANIC_POLICY", panic_storage[:])
		intrinsic_size, intrinsic_error := environment.read("THOR_M3_INTRINSICS_PROFILE", intrinsic_storage[:])
		feature_size, feature_error := environment.read("THOR_M3_TARGET_FEATURES", feature_storage[:])
		base_feature_size, base_feature_error := environment.read("THOR_M3_BASE_FEATURES", base_feature_storage[:])
		reference_size, reference_error := environment.read("THOR_M3_REFERENCE_SHA256", reference_storage[:])
		if !testing.expect(t, root_error == .None && input_error == .None && suffix_error == .None &&
		                      os_error == .None && arch_error == .None &&
		                      root_size > 0 && input_size > 0 && suffix_size > 0 && os_size > 0 && arch_size > 0) {return}
		config := Build_Config{string(os_storage[:os_size]), string(arch_storage[:arch_size])}
		selected := string(target_storage[:target_size]) if target_error == .None else ""
		description, description_ok := graph_retained_target_description(config, selected)
		if !testing.expect(t, description_ok) {return}
		if base_feature_error == .None {
			if !testing.expect(t, base_feature_size > 0 && base_feature_storage[0] == '1') {return}
			description.feature_defaults_known = true
			description.feature_defaults = string(base_feature_storage[1:base_feature_size])
		} else if !testing.expect(t, base_feature_error == .Not_Found) {return}
		if feature_error == .None {
			description.feature_overrides = string(feature_storage[:feature_size])
			if !target.valid_description(description) {
				graph: Package_Graph
				if output_error == .None && output_size > 0 {
					testing.expect(t, graph_retained_write_result(string(output_storage[:output_size]), &graph, 4, {}))
				} else {
					testing.expect(t, false)
				}
				return
			}
		} else if !testing.expect(t, feature_error == .Not_Found) {
			return
		}
		if !target.valid_description(description) {
			graph: Package_Graph
			if output_error == .None && output_size > 0 {
				testing.expect(t, graph_retained_write_result(string(output_storage[:output_size]), &graph, 4, {}))
			} else {
				testing.expect(t, false)
			}
			return
		}
		intrinsics: semantic.Retained_Intrinsics_Metadata
		if intrinsic_error == .None {
			profile, valid := graph_retained_intrinsics_profile(string(intrinsic_storage[:intrinsic_size]), description)
			if !testing.expect(t, valid) {return}
			intrinsics = profile
		} else if !testing.expect(t, intrinsic_error == .Not_Found) {return}
		target_features_proven := false
		if reference_error == .None {
			target_features_proven = graph_retained_feature_profile(description, string(reference_storage[:reference_size]))
		} else if !testing.expect(t, reference_error == .Not_Found) {
			return
		}
		definitions: [dynamic]semantic.Definition
		attributes: [dynamic]string
		vet_packages: [dynamic]string
		collections: [dynamic]string
		string_data: []u8
		defer {
			delete(definitions)
			delete(attributes)
			delete(vet_packages)
			delete(collections)
			if string_data != nil {delete(string_data)}
		}
		graph := graph_create(platform.default_file_system(), context.allocator)
		defer graph_free(&graph)
		budget := diagnostic.Budget{limit = 36}
		location := semantic.Retained_Source_Location_Policy.Unknown
		metadata: semantic.Retained_Universe_Metadata
		panic_policy := semantic.Retained_Panic_Policy.Unknown
		policy_flags: [7]semantic.Retained_Universe_Flag_Value
		module_flags: [8]semantic.Retained_Universe_Flag_Value
		f16_flags: [9]semantic.Retained_Universe_Flag_Value
		if option_error == .None {
			options, selected_location, selected_metadata, options_ok := graph_retained_options(string(option_storage[:option_size]), &policy_flags)
			if !testing.expect(t, options_ok) {return}
			graph.options = options
			graph.warnings_as_errors = options.warnings_as_errors
			location = selected_location
			metadata = selected_metadata
		}
		metadata = graph_retained_module_policy(description, metadata, module_flags[:], target_features_proven)
		metadata = graph_retained_f16_policy(description, metadata, f16_flags[:], target_features_proven)
		feature_mode := semantic.Retained_Target_Feature_Mode.Unknown
		if target_features_proven && option_error == .None && metadata.build_mode != .Unknown {
			feature_mode = .Default
		}
		if style_error == .None {
			switch string(style_storage[:style_size]) {
			case "default": metadata.error_pos_style = .Default
			case "unix": metadata.error_pos_style = .Unix
			case: testing.expect(t, false); return
			}
		} else if !testing.expect(t, style_error == .Not_Found) {
			return
		}
		if panic_error == .None {
			switch string(panic_storage[:panic_size]) {
			case "report": panic_policy = .Report
			case "ignore": panic_policy = .Ignore
			case: testing.expect(t, false); return
			}
		} else if !testing.expect(t, panic_error == .Not_Found) {
			return
		}
		if string_error == .None {
			if !testing.expect(t, string_size > 0) {return}
			string_count: int
			read_ok: bool
			string_data, string_count, read_ok = graph_retained_read_options(
				platform.default_file_system(), string(string_storage[:string_size]), context.allocator,
			)
			if !testing.expect(t, read_ok && graph_retained_string_options(string_data[:string_count], &definitions, &attributes, &vet_packages, &collections)) {return}
			graph.options.definitions = definitions[:]
			graph.options.custom_attributes = attributes[:]
			graph.options.custom_attributes_present = len(attributes) > 0
			graph.options.vet_packages = vet_packages[:]
			graph.options.vet_packages_present = len(vet_packages) > 0
		} else if !testing.expect(t, string_error == .Not_Found) {
			return
		}
		if limit_error == .None {
			if !testing.expect(t, limit_size > 0) {return}
			limit := 0
			for value in limit_storage[:limit_size] {
				if !testing.expect(t, value >= '0' && value <= '9' && limit <= (max(int) - int(value - '0')) / 10) {return}
				limit = limit * 10 + int(value - '0')
			}
			if !testing.expect(t, limit > 0) {return}
			budget.limit = limit
		}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, string(root_storage[:root_size]), string(input_storage[:input_size]), collections[:])
		if !graph.tool_failure {graph_load(&graph, string(suffix_storage[:suffix_size]), config, true, true)}
		if output_error == .None && output_size > 0 {
			output := string(output_storage[:output_size])
			if graph.tool_failure {
				testing.expect(t, graph_retained_write_result(output, &graph, 2, {}))
				return
			}
			if graph_retained_has_error(&graph) {
				if census_error == .None {
					testing.expectf(t, false, "body census input has source or graph findings")
					return
				}
				if json_error == .None {
					if !testing.expect(t, json_size == 1 && (json_storage[0] == '0' || json_storage[0] == '1')) {return}
				} else if !testing.expect(t, json_error == .Not_Found) {return}
				testing.expect(t, graph_retained_write_errors(output, &graph, json_error == .None && json_storage[0] == '1', metadata.error_pos_style == .Unix))
				return
			}
			census: semantic.Retained_Body_Census
			census_ptr: ^semantic.Retained_Body_Census
			if census_error == .None {
				capacity := 0
				for file in graph.files[:graph.file_count] {
					if file.unit.excluded || file.unit.front_parsed == nil {continue}
					count := len((^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes)
					if !testing.expect(t, count <= max(int) - capacity) {return}
					capacity += count
				}
				census.records = make([]semantic.Retained_Body_Census_Record, capacity, context.allocator)
				if !testing.expect(t, len(census.records) == capacity) {return}
				census_ptr = &census
			}
			defer if census.records != nil {delete(census.records)}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
			defer mem.dynamic_arena_destroy(&arena)
			published := semantic.Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena)}
			result, error := graph_retained_program(&graph, description, context.allocator, location, metadata, panic_policy, intrinsics, target_features_proven, feature_mode, census_ptr, &published)
			if !testing.expectf(t, error == .Uncovered_Construct || error == .None && result.completed, "program check returned %v", error) {return}
			if census_ptr != nil {
				if !testing.expect(t, graph_retained_write_body_census(string(census_storage[:census_size]), &graph, census)) {return}
			}
			if result.completed {
				if json_error == .None {
					if !testing.expect(t, json_size == 1 && (json_storage[0] == '0' || json_storage[0] == '1')) {return}
				} else if !testing.expect(t, json_error == .Not_Found) {return}
				json_output := json_error == .None && json_storage[0] == '1'
				for message in published.messages[:published.message_count] {
					snapshot: source.Snapshot
					if message.primary.file != 0 {
						index := int(message.primary.file) - 1
						if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
						snapshot = graph.files[index].unit.snapshot
					}
					rendered := message
					if !json_output && snapshot != nil &&
					   message.code != "SEM060" && message.code != "SEM061" &&
					   message.code != "SEM062" && message.code != "SEM063" &&
					   message.code != "SEM_NAMED_ASSIGNMENT" && message.code != "SEM_SCALAR_CAST" &&
					   message.code != "SEM_RECORD_ARGUMENT" && message.code != "SEM_SINGLE_ENUM_SWITCH" {
						prefix := "Error: "
						if message.severity == .Warning {prefix = "Warning: "}
						if message.severity == .Info {prefix = "Info: "}
						parts := [?]string{prefix, message.message}
						rendered.message = graph_text(&graph, parts[:])
					}
					graph_add_finding(&graph, rendered, snapshot, false, true)
				}
				if !testing.expect(t, !graph.tool_failure) {return}
				testing.expect(t, graph_retained_write_errors(output, &graph, json_output, metadata.error_pos_style == .Unix, result.has_errors))
				return
			}
			testing.expect(t, graph_retained_write_result(output, &graph, 0, result))
			return
		}
		if !testing.expectf(t, !graph.tool_failure && graph.finding_count == 0, "graph loading failed: %s (%d findings)", graph.tool_message, graph.finding_count) {return}
		program_result, program_error := graph_retained_program(&graph, description, context.allocator, location, metadata, panic_policy, intrinsics, target_features_proven, feature_mode)
		testing.expectf(t, program_error == .Uncovered_Construct || program_error == .None && program_result.completed, "retained program returned %v at %v", program_error, program_result.stage)
		total := 0
		for file in graph.files[:graph.file_count] {
			if file.unit.excluded || file.unit.front_parsed == nil {continue}
			count := len((^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes)
			if count > max(int) - total {testing.expect(t, false); return}
			total += count
		}
		if total > max(int) / 256 {testing.expect(t, false); return}
		capacity := max(1, total)
		messages := make([]diagnostic.Message, capacity, context.allocator)
		labels := make([]diagnostic.Label, capacity, context.allocator)
		notes := make([]string, capacity, context.allocator)
		text := make([]u8, capacity * 256, context.allocator)
		builtins := make([]semantic.Builtin_Uncovered, capacity, context.allocator)
		coverage := make([]Retained_Graph_Package_Coverage, graph.package_count, context.allocator)
		defer {
			if messages != nil {delete(messages)}
			if labels != nil {delete(labels)}
			if notes != nil {delete(notes)}
			if text != nil {delete(text)}
			if builtins != nil {delete(builtins)}
			if coverage != nil {delete(coverage)}
		}
		if !testing.expect(t, len(messages) == capacity && len(labels) == capacity && len(notes) == capacity &&
		                      len(text) == capacity * 256 && len(builtins) == capacity &&
		                      len(coverage) == graph.package_count) {return}
		sink := semantic.Retained_Diagnostic_Sink{messages = messages, labels = labels, notes = notes, text = text}
		report := semantic.Uncovered_Report{builtins = builtins}
		census_flags: [10]semantic.Retained_Universe_Flag_Value
		census_metadata := graph_retained_census_metadata(description, &census_flags, metadata)
		result, error := graph_retained_probe(&graph, description, &sink, &report, context.allocator, coverage, supplied_universe = &census_metadata, fast_math_known = true, panic_policy = panic_policy, target_features_proven = target_features_proven)
		when #config(THOR_M3_GROUP_BENCH, false) {
			if !testing.expectf(t, result.group_benchmark_error == .None, "group benchmark: %v", result.group_benchmark_error) {return}
			path_storage: [8192]u8
			path_size, path_error := environment.read("THOR_M3_BENCH_OUTPUT", path_storage[:])
			if !testing.expect(t, path_error == .None && path_size > 0) {return}
			record := [?]i64{
				result.group_benchmark_total, result.group_benchmark_peak, i64(graph.package_count),
				i64(result.files), i64(result.declarations),
			}
			bytes := ([^]u8)(rawptr(&record[0]))[:size_of(record)]
			testing.expect(t, os.write_entire_file(string(path_storage[:path_size]), bytes) == nil)
			return
		}
		testing.expectf(t, false, "retained graph: stage=%v error=%v packages=%d files=%d declarations=%d pending_collection_complete=%v imports=%d direct_imports=%d links=%d whens=%d resolved=%d directives_attempted=%d directives_checked=%d findings=%d uncovered=%d uncovered_nodes=%d uncovered_builtins=%d",
			result.stage, error, graph.package_count, result.files, result.declarations, result.pending_collection_complete, result.imports, result.direct_imports, result.links,
			result.whens, result.resolved, result.directives_attempted, result.directives_checked, sink.message_count, result.uncovered, report.node_total, report.builtin_total)
		for stats, i in coverage {
			path := graph.packages[i].path
			testing.expectf(t, false, "retained package: %s walk_rank=%d files=%d collected=%d",
				path, stats.walk_rank, stats.files, stats.declarations)
			for count, kind in stats.syntax_kinds {
				if count == 0 {continue}
				span := stats.syntax_first[kind]
				index := int(span.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, span.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package syntax-only: %s kind=%v possible_owner=%s count=%d first=%s:%d:%d",
					path, syntax.Kind(kind), graph_retained_syntax_owner(syntax.Kind(kind)), count, view.name, position.line, position.column)
			}
			if stats.whens_attempted != 0 || stats.resolution_attempted != 0 {
				testing.expectf(t, false, "retained package declaration probes: %s when_attempted=%d when_checked=%d resolution_attempted=%d resolution_checked=%d",
					path, stats.whens_attempted, stats.whens_checked, stats.resolution_attempted, stats.resolution_checked)
			}
			for count, kind in stats.resolution_attempted_kinds {
				if count == 0 {continue}
				testing.expectf(t, false, "retained package resolution: %s kind=%v owner=declaration_resolution attempted=%d checked=%d",
					path, semantic.Symbol_Kind(kind), count, stats.resolution_checked_kinds[kind])
			}
			for count, kind in stats.collection_kinds {
				if count != 0 {
					owner := "declaration_collection"
					if syntax.Kind(kind) == .Expression_Statement {owner = "decl_defer_expr_directive"}
					span := stats.collection_first[kind]
					index := int(span.file) - 1
					if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
					snapshot := graph.files[index].unit.snapshot
					view, view_error := source.view(snapshot)
					position, position_error := source.locate(snapshot, span.start)
					if !testing.expect(t, view_error == .None && position_error == .None) {return}
					testing.expectf(t, false, "retained package collection: %s kind=%v owner=%s count=%d first=%s:%d:%d",
						path, syntax.Kind(kind), owner, count, view.name, position.line, position.column)
				}
			}
			if stats.first_collection.file != 0 {
				index := int(stats.first_collection.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, stats.first_collection.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package collection first: %s kind=%v %s:%d:%d",
					path, stats.first_collection_kind, view.name, position.line, position.column)
			}
			imports := [?]struct{count: u64, first: source.Span, owner: string}{
				{stats.attributed_imports, stats.first_attributed_import, "declaration_import_attributes"},
				{stats.nested_imports, stats.first_nested_import, "declaration_nested_import"},
			}
			for imp in imports {
				if imp.count == 0 {continue}
				index := int(imp.first.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, imp.first.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package potential blocker: %s kind=Import_Declaration owner=%s count=%d first=%s:%d:%d",
					path, imp.owner, imp.count, view.name, position.line, position.column)
			}
			if stats.source_procedures != 0 {
				index := int(stats.first_source_procedure.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, stats.first_source_procedure.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package source procedures: %s owner=declaration_collection count=%d first=%s:%d:%d",
					path, stats.source_procedures, view.name, position.line, position.column)
			}
			if stats.signatures_attempted != 0 {
				testing.expectf(t, false, "retained package signature probes: %s attempted=%d prepared=%d",
					path, stats.signatures_attempted, stats.signatures_prepared)
			}
			for count, kind in stats.signature_kinds {
				if count == 0 {continue}
				span := stats.signature_first[kind]
				index := int(span.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, span.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package signature blocked: %s kind=%v owner=decl_scope_or_expr_signature count=%d first=%s:%d:%d",
					path, syntax.Kind(kind), count, view.name, position.line, position.column)
			}
			if stats.bodies_attempted != 0 || stats.bodies_deferred != 0 {
				testing.expectf(t, false, "retained package body probes: %s attempted=%d checked=%d deferred=%d",
					path, stats.bodies_attempted, stats.bodies_checked, stats.bodies_deferred)
			}
			for count, kind in stats.body_kinds {
				if count == 0 {continue}
				span := stats.body_first[kind]
				index := int(span.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, span.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package body blocked: %s kind=%v owner=stmt_procedure_body count=%d first=%s:%d:%d",
					path, syntax.Kind(kind), count, view.name, position.line, position.column)
			}
			if stats.directives_attempted != 0 {
				testing.expectf(t, false, "retained package directives: %s attempted=%d checked=%d",
					path, stats.directives_attempted, stats.directives_checked)
			}
			if stats.blocked_bodies != 0 {
				index := int(stats.first_blocked_body.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, stats.first_blocked_body.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "retained package potential blocker: %s kind=Block_Statement owner=decl_expr_signature_then_stmt_body count=%d first=%s:%d:%d",
					path, stats.blocked_bodies, view.name, position.line, position.column)
			}
		}
		if result.first.file != 0 {
			index := int(result.first.file) - 1
			if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
			snapshot := graph.files[index].unit.snapshot
			view, view_error := source.view(snapshot)
			position, position_error := source.locate(snapshot, result.first.start)
			if !testing.expect(t, view_error == .None && position_error == .None) {return}
			testing.expectf(t, false, "retained graph stop: %v %s:%d:%d offset=%d", result.first_kind, view.name, position.line, position.column, result.first.start)
		}
		for message in messages[:sink.message_count] {
			index := int(message.primary.file) - 1
			if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
			snapshot := graph.files[index].unit.snapshot
			view, view_error := source.view(snapshot)
			position, position_error := source.locate(snapshot, message.primary.start)
			if !testing.expect(t, view_error == .None && position_error == .None) {return}
			testing.expectf(t, false, "retained graph finding: %v %s:%d:%d: %s", message.severity, view.name, position.line, position.column, message.message)
			for label in message.labels {
				label_index := int(label.span.file) - 1
				if !testing.expect(t, label_index >= 0 && label_index < graph.file_count) {return}
				label_snapshot := graph.files[label_index].unit.snapshot
				label_view, label_view_error := source.view(label_snapshot)
				label_position, label_position_error := source.locate(label_snapshot, label.span.start)
				if !testing.expect(t, label_view_error == .None && label_position_error == .None) {return}
				testing.expectf(t, false, "retained graph label: %s:%d:%d: %s", label_view.name, label_position.line, label_position.column, label.message)
			}
			for note in message.notes {testing.expectf(t, false, "retained graph note: %s", note)}
		}
		for count, i in report.node_counts {
			if count == 0 {continue}
			span := report.node_first[i]
			index := int(span.file) - 1
			if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
			snapshot := graph.files[index].unit.snapshot
			view, view_error := source.view(snapshot)
			position, position_error := source.locate(snapshot, span.start)
			if !testing.expect(t, view_error == .None && position_error == .None) {return}
			testing.expectf(t, false, "retained graph uncovered: %v %d %s:%d:%d", syntax.Kind(i), count, view.name, position.line, position.column)
			if count == 1 {
				package_index := graph.files[index].package_index
				if !testing.expect(t, package_index >= 0 && package_index < graph.package_count) {return}
				owner := "semantic_dispatch"
				if syntax.Kind(i) == .Procedure_Expression {owner = "decl_or_expr_procedure"}
				testing.expectf(t, false, "retained package attempted: %s kind=%v owner=%s count=1",
					graph.packages[package_index].path, syntax.Kind(i), owner)
			}
		}
		for builtin in report.builtins[:report.builtin_count] {
			index := int(builtin.first.file) - 1
			if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
			snapshot := graph.files[index].unit.snapshot
			view, view_error := source.view(snapshot)
			position, position_error := source.locate(snapshot, builtin.first.start)
			if !testing.expect(t, view_error == .None && position_error == .None) {return}
			testing.expectf(t, false, "retained graph uncovered builtin: %d %d %s:%d:%d", builtin.id, builtin.count, view.name, position.line, position.column)
			if builtin.count == 1 {
				package_index := graph.files[index].package_index
				if !testing.expect(t, package_index >= 0 && package_index < graph.package_count) {return}
				testing.expectf(t, false, "retained package attempted: %s builtin=%d owner=builtins count=1",
					graph.packages[package_index].path, builtin.id)
			}
		}
	}
}
