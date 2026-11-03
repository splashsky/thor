package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
graph_declaration_coverage :: proc(t: ^testing.T) {
		root_storage, input_storage, suffix_storage, os_storage, arch_storage: [8192]u8
		root_size := copy(root_storage[:], "/libs")
		input_size := copy(input_storage[:], "/multi")
		suffix_size := copy(suffix_storage[:], ".odin")
		os_size := copy(os_storage[:], "windows")
		arch_size := copy(arch_storage[:], "amd64")
		fs := graph_test_fs()
		when #config(THOR_M3_COVERAGE, false) {
			environment := platform.default_environment()
			root_error, input_error, suffix_error, os_error, arch_error: platform.File_Error
			root_size, root_error = environment.read("THOR_M3_ROOT", root_storage[:])
			input_size, input_error = environment.read("THOR_M3_INPUT", input_storage[:])
			suffix_size, suffix_error = environment.read("THOR_M3_SUFFIX", suffix_storage[:])
			os_size, os_error = environment.read("THOR_M3_OS", os_storage[:])
			arch_size, arch_error = environment.read("THOR_M3_ARCH", arch_storage[:])
			if !testing.expect(t, root_error == .None && input_error == .None && suffix_error == .None &&
			                      os_error == .None && arch_error == .None &&
			                      root_size > 0 && input_size > 0 && suffix_size > 0 && os_size > 0 && arch_size > 0) {return}
			fs = platform.default_file_system()
		}
		root := string(root_storage[:root_size])
		input := string(input_storage[:input_size])
		suffix := string(suffix_storage[:suffix_size])
		config := Build_Config{string(os_storage[:os_size]), string(arch_storage[:arch_size])}
		graph := graph_create(fs, context.allocator)
		defer graph_free(&graph)
		budget := diagnostic.Budget{limit = 36}
		graph.budget = &budget
		graph_prepare(&graph, platform.Environment{graph_test_environment}, root, input, nil)
		if !graph.tool_failure {graph_load(&graph, suffix, config, true)}
		if !testing.expectf(t, !graph.tool_failure, "graph loading failed: %s", graph.tool_message) {return}
		for finding in graph.findings[:graph.finding_count] {
			testing.expectf(t, false, "graph finding: %s", finding.message.message)
		}
		if graph.finding_count != 0 {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		digits, exact_output: []u8
		defer if digits != nil {delete(digits)}
		defer if exact_output != nil {delete(exact_output)}
		universe, universe_error := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, universe_error, semantic.Error.None) {return}
		packages := make([]semantic.Scope_ID, graph.package_count, context.allocator)
		defer delete(packages)
		if !testing.expect(t, len(packages) == graph.package_count) {return}
		files := make([]semantic.Scope_ID, graph.file_count, context.allocator)
		defer delete(files)
		if !testing.expect(t, len(files) == graph.file_count) {return}
		for &pkg in packages {
			scope_error: semantic.Error
			pkg, scope_error = semantic.artifact_scope(artifact, universe, .Package)
			if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
		}
		first_counts: [int(syntax.Kind.Invalid) + 1]int
		first_path := ""
		first_span: source.Span
		first_position: source.Position
		first_kind := syntax.Kind.Invalid
		selected, names, constants, uncovered, text_size := 0, 0, 0, 0, 0
		order := make([]int, graph.file_count, context.allocator)
		defer delete(order)
		if !testing.expect(t, len(order) == graph.file_count) {return}
		order_count := 0
		for package_index in 0..<graph.package_count {
			for file_index := graph.file_count - 1; file_index >= 0; file_index -= 1 {
				if graph.files[file_index].package_index != package_index {continue}
				order[order_count] = file_index
				order_count += 1
			}
		}
		if !testing.expect_value(t, order_count, graph.file_count) {return}
		for file_index in order {
			file := &graph.files[file_index]
			unit := &file.unit
			if unit.excluded {continue}
			if !testing.expect(t, unit.front_parsed != nil && unit.complete && !unit.has_errors) {return}
			selected += 1
			file_scope, scope_error := semantic.artifact_scope(artifact, packages[file.package_index], .File)
			if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
			files[file_index] = file_scope
			nodes := (^Parsed_Unit_Data)(unit.front_parsed).file_nodes
			tree, tree_error := syntax.create_tree(unit.snapshot, unit.front_input[:unit.front_input_count], nodes, context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			collected := make([]semantic.Collected_Declaration, len(nodes), context.allocator)
			if len(collected) != len(nodes) {
				syntax.destroy_tree(&tree)
				testing.expect(t, false)
				return
			}
			reader := semantic.Text_Literal_Reader{user_data = unit, decode = graph_decode_text_literal}
			result, collect_error := semantic.collect_file_declarations(artifact, packages[file.package_index], file_scope, unit.snapshot, tree, collected, reader)
			if collect_error != .None {
				delete(collected)
				syntax.destroy_tree(&tree)
				testing.expect_value(t, collect_error, semantic.Error.None)
				return
			}
			names += result.count
			uncovered += result.uncovered
			view, view_error := source.view(unit.snapshot)
			if !testing.expect_value(t, view_error, source.Error.None) ||
			   !testing.expect(t, grow_buffer(&digits, max(1, len(view.text)), context.allocator)) ||
			   !testing.expect(t, grow_buffer(&exact_output, max(1, len(view.text)), context.allocator)) {
				delete(collected)
				syntax.destroy_tree(&tree)
				return
			}
			number_reader := semantic.Number_Literal_Reader{user_data = unit, decode = graph_decode_number_literal}
			for declaration in collected[:result.count] {
				kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
				if kind_error != .None {
					delete(collected)
					syntax.destroy_tree(&tree)
					testing.expect_value(t, kind_error, semantic.Error.None)
					return
				}
				if kind != .Constant {continue}
				for {
					_, covered, resolve_error := semantic.resolve_literal_declaration(checker, unit.snapshot, tree, declaration, number_reader, reader, digits, exact_output, context.allocator)
					if resolve_error == .Too_Small && len(exact_output) <= max(int) / 2 &&
					   grow_buffer(&exact_output, max(1, len(exact_output) * 2), context.allocator) {
						continue
					}
					if resolve_error != .None {
						delete(collected)
						syntax.destroy_tree(&tree)
						testing.expect_value(t, resolve_error, semantic.Error.None)
						return
					}
					if covered {constants += 1}
					break
				}
			}
			first := result.first
			kind := result.first_kind
			previous := syntax.Node_ID(0)
			for declaration in collected[:result.count] {
				if declaration.declaration == previous {continue}
				previous = declaration.declaration
				uncovered += 1
				node, node_error := syntax.node(tree, declaration.declaration)
				if node_error != .None {
					delete(collected)
					syntax.destroy_tree(&tree)
					testing.expect_value(t, node_error, syntax.Error.None)
					return
				}
				if first.id == 0 || node.span.start < first.span.start {
					first = {declaration.declaration, node.span}
					kind = .Value_Declaration
				}
			}
			if first.id != 0 {
				first_counts[int(kind)] += 1
				if first_path == "" {
					first_path, first_span, first_kind = view.name, first.span, kind
					position, position_error := source.locate(unit.snapshot, first.span.start)
					if !testing.expect_value(t, position_error, source.Error.None) {
						delete(collected)
						syntax.destroy_tree(&tree)
						return
					}
					first_position = position
				}
			}
			if len(view.text) > max(int) - text_size {
				delete(collected)
				syntax.destroy_tree(&tree)
				testing.expect(t, false)
				return
			}
			text_size += len(view.text)
			delete(collected)
			syntax.destroy_tree(&tree)
		}
		imports, import_error := graph_collect_imports(&graph, checker, packages, files)
		if !testing.expect_value(t, import_error, semantic.Error.None) {return}
		if imports > max(int) - names {testing.expect(t, false); return}
		bindings := names + imports
		if bindings > (max(int) - text_size) / 64 {testing.expect(t, false); return}
		messages := make([]diagnostic.Message, bindings, context.allocator)
		labels := make([]diagnostic.Label, bindings, context.allocator)
		text := make([]u8, text_size + 64 * bindings, context.allocator)
		defer delete(messages)
		defer delete(labels)
		defer delete(text)
		if !testing.expect(t, len(messages) == bindings && len(labels) == bindings && len(text) == text_size + 64 * bindings) {return}
		count, check_error := semantic.validate_names(artifact, messages, labels, text)
		if !testing.expect_value(t, check_error, semantic.Error.None) {return}
		when #config(THOR_M3_COVERAGE, false) {
			for message in messages[:count] {
				index := int(message.primary.file) - 1
				if !testing.expect(t, index >= 0 && index < graph.file_count) {return}
				snapshot := graph.files[index].unit.snapshot
				view, view_error := source.view(snapshot)
				position, position_error := source.locate(snapshot, message.primary.start)
				if !testing.expect(t, view_error == .None && position_error == .None) {return}
				testing.expectf(t, false, "collection diagnostic at %s:%d:%d: %s", view.name, position.line, position.column, message.message)
				for label in message.labels {
					label_index := int(label.span.file) - 1
					if !testing.expect(t, label_index >= 0 && label_index < graph.file_count) {return}
					label_snapshot := graph.files[label_index].unit.snapshot
					label_view, label_view_error := source.view(label_snapshot)
					label_position, label_position_error := source.locate(label_snapshot, label.span.start)
					if !testing.expect(t, label_view_error == .None && label_position_error == .None) {return}
					testing.expectf(t, false, "collection diagnostic label at %s:%d:%d: %s", label_view.name, label_position.line, label_position.column, label.message)
				}
			}
		}
		when !#config(THOR_M3_COVERAGE, false) {
			testing.expect_value(t, graph.package_count, 2)
			testing.expect_value(t, selected, 3)
			testing.expect_value(t, names, 2)
			if testing.expect_value(t, count, 1) {
				testing.expect_value(t, messages[0].message, "Redeclaration of 'a' in this scope")
				testing.expect_value(t, messages[0].primary.file, source.File_ID(1))
				if testing.expect_value(t, len(messages[0].labels), 1) {
					testing.expect_value(t, messages[0].labels[0].span.file, source.File_ID(2))
				}
			}
			testing.expect_value(t, uncovered, 2)
			testing.expect_value(t, first_counts[int(syntax.Kind.Value_Declaration)], 2)
			testing.expect_value(t, first_kind, syntax.Kind.Value_Declaration)
			testing.expect(t, first_path != "" && first_span.start > 0 && first_position.line > 0)
		} else {
			testing.expectf(t, false, "collection coverage: packages=%d files=%d names=%d imports=%d exact_literals=%d diagnostics=%d uncovered=%d first=%v %s:%d:%d offset=%d", graph.package_count, selected, names, imports, constants, count, uncovered, first_kind, first_path, first_position.line, first_position.column, first_span.start)
			for _ in 0..<len(first_counts) {
				best, frequency := 0, 0
				for candidate, i in first_counts {
					if candidate > frequency {best, frequency = i, candidate}
				}
				if frequency == 0 {break}
				testing.expectf(t, false, "first uncovered per file: %v %d", syntax.Kind(best), frequency)
				first_counts[best] = 0
			}
		}
}
