package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

@(private="package")
Retained_Graph_Stage :: enum {
	Collection,
	Imports,
	Names,
	When,
	Resolution,
	Entry,
	Completeness,
}

@(private="package")
Retained_Graph_Probe :: struct {
	stage: Retained_Graph_Stage,
	files, declarations, imports, direct_imports, links, whens, resolved: int,
	uncovered: u64,
	first: source.Span,
	first_kind: syntax.Kind,
}

@(private="package")
Retained_Graph_File :: struct {
	tree: syntax.Tree,
	declarations: []semantic.Collected_Declaration,
	count: int,
}

@(private="package", require_results)
graph_retained_names :: proc(artifact: semantic.Artifact, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (source.Span, bool, semantic.Error) {
	count, error := semantic.validate_names(artifact, messages, labels, text)
	if error != .None {return {}, false, error}
	if count != 0 {return messages[0].primary, true, .None}
	return {}, false, .None
}

@(private="package", require_results)
graph_retained_probe :: proc(graph: ^Package_Graph, description: target.Description, diagnostics: ^semantic.Retained_Diagnostic_Sink, report: ^semantic.Uncovered_Report, allocator: mem.Allocator) -> (result: Retained_Graph_Probe, error: semantic.Error) {
	if graph == nil || graph.tool_failure || graph.finding_count != 0 ||
	   graph.package_count == 0 || graph.runtime_index < 0 || graph.runtime_index >= graph.package_count ||
	   diagnostics == nil || diagnostics.message_count != 0 || diagnostics.label_count != 0 ||
	   diagnostics.note_count != 0 || diagnostics.text_count != 0 ||
	   report == nil || report.node_total != 0 || report.builtin_total != 0 || report.builtin_count != 0 ||
	   allocator.procedure == nil {
		return {}, .Invalid_Value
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
	if init_error := semantic.retained_initialize_universe(checker, universe, description, graph.options); init_error != .None {
		return result, init_error
	}
	packages := make([]semantic.Scope_ID, graph.package_count, allocator)
	files := make([]semantic.Scope_ID, graph.file_count, allocator)
	retained := make([]Retained_Graph_File, graph.file_count, allocator)
	contexts := make([]semantic.Retained_Declaration_File, graph.file_count, allocator)
	order := make([]int, graph.file_count, allocator)
	defer {
		for &file in retained {
			if file.tree != nil {syntax.destroy_tree(&file.tree)}
			if file.declarations != nil {delete(file.declarations, allocator)}
		}
		if packages != nil {delete(packages, allocator)}
		if files != nil {delete(files, allocator)}
		if retained != nil {delete(retained, allocator)}
		if contexts != nil {delete(contexts, allocator)}
		if order != nil {delete(order, allocator)}
	}
	if len(packages) != graph.package_count || len(files) != graph.file_count ||
	   len(retained) != graph.file_count || len(contexts) != graph.file_count || len(order) != graph.file_count {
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
	order_count, context_count, node_count, text_count, direct_imports := 0, 0, 0, 0, 0
	first_import: source.Span
	for package_index in 0..<graph.package_count {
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
			contexts[context_count] = {
				file = view.file, scope = files[file_index], snapshot = unit.snapshot, tree = tree,
				number_reader = {user_data = unit, decode = graph_decode_number_literal},
				text_reader = {user_data = unit, decode = graph_decode_text_literal},
			}
			context_count += 1
			for node in nodes {
				if node.kind != .Import_Declaration {continue}
				if node.parent != 1 {
					result.stage, result.first, result.first_kind = .Imports, node.span, node.kind
					return result, .Uncovered_Construct
				}
				if first_import.file == 0 {first_import = node.span}
				direct_imports += 1
			}
		}
	}
	result.files = order_count
	result.direct_imports, result.links = direct_imports, graph.link_count
	if order_count == 0 {return result, .Invalid_Value}
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		collected, collect_error := semantic.collect_retained_pending_file_declarations(
			artifact, packages[file.package_index], files[file_index], file.unit.snapshot,
			owner.tree, owner.declarations, {user_data = &file.unit, decode = graph_decode_text_literal},
		)
		owner.count = collected.count
		result.declarations += collected.count
		if collect_error != .None {return result, collect_error}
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
		}
	}
	if result.first.file != 0 {return result, .Uncovered_Construct}
	result.stage = .Imports
	result.imports, error = graph_collect_imports(graph, checker, packages, files)
	if error != .None {return result, error}
	intrinsics := semantic.Scope_ID(0)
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
			if imp.path != "base:intrinsics" && imp.path != "core:intrinsics" {
				result.first, result.first_kind = span, .Import_Declaration
				return result, .Uncovered_Construct
			}
			if intrinsics == 0 {
				intrinsics, error = semantic.artifact_scope(artifact, universe, .Package)
				if error != .None {return result, error}
				if init_error := semantic.retained_initialize_intrinsics(checker, intrinsics); init_error != .None {return result, init_error}
			}
			name := imp.alias if imp.has_alias else "intrinsics"
			_, import_error := semantic.collect_retained_import(checker, files[file_index], intrinsics, name, span)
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
	for file_index in order[:order_count] {
		file := &graph.files[file_index]
		owner := &retained[file_index]
		input := semantic.Retained_Check_Input{
			checker = checker, tree = owner.tree, scope = files[file_index], snapshot = file.unit.snapshot,
			description = description, options = graph.options, scratch = allocator,
			diagnostics = diagnostics, declaration_files = contexts[:context_count],
			number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
			text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
		}
		item, item_error := syntax.first_child(owner.tree, 1)
		if item_error != .None {return result, .Invalid_Value}
		for item != 0 {
			node, node_error := syntax.node(owner.tree, item)
			if node_error != .None {return result, .Invalid_Value}
			if node.kind == .When_Statement {
				result.stage = .When
				input.node = item
				count, when_error := semantic.retained_collect_when(input, owner.declarations[owner.count:], report)
				owner.count += count
				result.declarations += count
				result.whens += 1
				if when_error != .None {result.first, result.first_kind = node.span, node.kind; return result, when_error}
				if diagnostics.message_count != 0 {
					result.first, result.first_kind = diagnostics.messages[0].primary, node.kind
					return result, .Uncovered_Construct
				}
				first, duplicate, name_error = graph_retained_names(artifact, name_messages, name_labels, name_text)
				if name_error != .None {return result, name_error}
				if duplicate {result.stage, result.first, result.first_kind = .Names, first, .Name; return result, .Uncovered_Construct}
			}
			item, item_error = syntax.next_sibling(owner.tree, item)
			if item_error != .None {return result, .Invalid_Value}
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
			_, resolve_error := semantic.retained_resolve_declaration(input, declaration.symbol, report)
			if resolve_error != .None {result.first, result.first_kind = node.span, node.kind; return result, resolve_error}
			if diagnostics.message_count != 0 {
				result.first, result.first_kind = diagnostics.messages[0].primary, node.kind
				return result, .Uncovered_Construct
			}
			result.resolved += 1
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
	if path != "/retained" && path != "/retained-unknown" && path != "/retained-intrinsic" &&
	   path != "/retained-order" && path != "/retained-enum" {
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
	case "/retained/a.odin":
		text = "package p\nwhen FLAG { Selected :: later } else { Ignored :: Missing }\n"
	case "/retained/b.odin":
		text = "package p\nFLAG :: true\nlater :: 7\n"
	case "/retained-unknown/a.odin":
		text = "package p\nwhen Unknown { Selected :: 2 } else { Ignored :: 3 }\n"
	case "/retained-unknown/b.odin":
		text = "package p\nlater :: 7\n"
	case "/retained-intrinsic/a.odin":
		text = "package p\nimport i \"base:intrinsics\"\nX :: 1\n"
	case "/retained-intrinsic/b.odin":
		text = "package p\n"
	case "/retained-order/a.odin":
		text = "package p\nwhen true { Selected :: Missing }\nLater :: 1 / 0\n"
	case "/retained-order/b.odin":
		text = "package p\n"
	case "/retained-enum/a.odin":
		text = "package p\nfirst :: E.One\nE :: enum u8 {Zero, One = 7}\n"
	case "/retained-enum/b.odin":
		text = "package p\n"
	case:
		return graph_test_read(path, output)
	}
	if len(output) < len(text) {return 0, .Too_Large}
	copy(output, text)
	return len(text), .None
}

@(test)
graph_retained_checks_selected_declarations_and_fails_closed :: proc(t: ^testing.T) {
	fs := platform.File_System{graph_retained_test_list, graph_retained_test_read, graph_test_canonical, platform.hash_bytes}
	for path in ([?]string{"/retained", "/retained-unknown", "/retained-intrinsic", "/retained-order", "/retained-enum", "/multi", "/explicit"}) {
		graph := graph_create(fs, context.allocator)
		graph.options.no_entry_point = true
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", path, nil)
		if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
		if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0) {graph_free(&graph); return}
		messages: [8]diagnostic.Message
		labels: [16]diagnostic.Label
		notes: [16]string
		text: [4096]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
		builtins: [16]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = builtins[:]}
		result, error := graph_retained_probe(&graph, default_check_description(), &sink, &report, context.allocator)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		switch path {
		case "/retained":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.files, 3)
			testing.expect_value(t, result.whens, 1)
			testing.expect_value(t, result.declarations, 3)
			testing.expect_value(t, result.resolved, 3)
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
		case "/retained-intrinsic":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.resolved, 1)
			testing.expect_value(t, report.builtin_total, u64(0))
		case "/retained-order":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.first.start, u64(22))
			testing.expect_value(t, sink.message_count, 0)
		case "/retained-enum":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Completeness)
			testing.expect_value(t, result.resolved, 2)
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, report.node_total, u64(0))
		case "/explicit":
			testing.expect_value(t, result.stage, Retained_Graph_Stage.Resolution)
			testing.expect_value(t, result.imports, 1)
			testing.expect_value(t, result.first_kind, syntax.Kind.Value_Declaration)
			testing.expect(t, report.node_total != 0)
		}
		graph_free(&graph)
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

when #config(THOR_M3_COVERAGE, false) {
	@(test)
	graph_retained_development :: proc(t: ^testing.T) {
		root_storage, input_storage, suffix_storage, os_storage, arch_storage: [8192]u8
		environment := platform.default_environment()
		root_size, root_error := environment.read("THOR_M3_ROOT", root_storage[:])
		input_size, input_error := environment.read("THOR_M3_INPUT", input_storage[:])
		suffix_size, suffix_error := environment.read("THOR_M3_SUFFIX", suffix_storage[:])
		os_size, os_error := environment.read("THOR_M3_OS", os_storage[:])
		arch_size, arch_error := environment.read("THOR_M3_ARCH", arch_storage[:])
		if !testing.expect(t, root_error == .None && input_error == .None && suffix_error == .None &&
		                      os_error == .None && arch_error == .None &&
		                      root_size > 0 && input_size > 0 && suffix_size > 0 && os_size > 0 && arch_size > 0) {return}
		config := Build_Config{string(os_storage[:os_size]), string(arch_storage[:arch_size])}
		description, description_ok := check_description_for_config(config)
		if !testing.expect(t, description_ok) {return}
		graph := graph_create(platform.default_file_system(), context.allocator)
		defer graph_free(&graph)
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, string(root_storage[:root_size]), string(input_storage[:input_size]), nil)
		if !graph.tool_failure {graph_load(&graph, string(suffix_storage[:suffix_size]), config, true)}
		if !testing.expectf(t, !graph.tool_failure && graph.finding_count == 0, "graph loading failed: %s (%d findings)", graph.tool_message, graph.finding_count) {return}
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
		defer {
			if messages != nil {delete(messages)}
			if labels != nil {delete(labels)}
			if notes != nil {delete(notes)}
			if text != nil {delete(text)}
			if builtins != nil {delete(builtins)}
		}
		if !testing.expect(t, len(messages) == capacity && len(labels) == capacity && len(notes) == capacity &&
		                      len(text) == capacity * 256 && len(builtins) == capacity) {return}
		sink := semantic.Retained_Diagnostic_Sink{messages = messages, labels = labels, notes = notes, text = text}
		report := semantic.Uncovered_Report{builtins = builtins}
		result, error := graph_retained_probe(&graph, description, &sink, &report, context.allocator)
		testing.expectf(t, false, "retained graph: stage=%v error=%v packages=%d files=%d declarations=%d imports=%d direct_imports=%d links=%d whens=%d resolved=%d findings=%d uncovered=%d uncovered_nodes=%d uncovered_builtins=%d",
			result.stage, error, graph.package_count, result.files, result.declarations, result.imports, result.direct_imports, result.links,
			result.whens, result.resolved, sink.message_count, result.uncovered, report.node_total, report.builtin_total)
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
		}
		for builtin in report.builtins[:report.builtin_count] {
			index := int(builtin.first.file) - 1
			if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
			snapshot := graph.files[index].unit.snapshot
			view, view_error := source.view(snapshot)
			position, position_error := source.locate(snapshot, builtin.first.start)
			if !testing.expect(t, view_error == .None && position_error == .None) {return}
			testing.expectf(t, false, "retained graph uncovered builtin: %d %d %s:%d:%d", builtin.id, builtin.count, view.name, position.line, position.column)
		}
	}
}
