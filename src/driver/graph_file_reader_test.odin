package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
graph_file_reader_test_read :: proc(path: string, output: []u8) -> (int, platform.File_Error) {
	switch path {
	case "/project/data.bin":
		bytes := "A\x00B\n"
		if len(output) < len(bytes) {return 0, .Too_Large}
		copy(output, bytes)
		return len(bytes), .None
	case "/project/empty.bin": return 0, .None
	case "/project/sub/data.bin": return 0, .Not_Found
	case "/project/missing.bin": return 0, .Not_Found
	case "/project/denied.bin": return 0, .IO
	}

	// Reference: m3directive_load, m3directive_load_wrapped, and their missing variants.
	@(test)
	graph_file_reader_loads_exact_bytes_and_reports_missing :: proc(t: ^testing.T) {
		text := "package p\nf :: proc() {\n" +
			"    _ = #load(\"data.bin\")\n" +
			"    _ = #load((\"data.bin\"), string)\n" +
			"    _ = #load(\"empty.bin\", string)\n" +
			"    _ = #load(\"missing.bin\")\n" +
			"    _ = #load(\"data.bin\", []u16)\n" +
			"    _ = #assert(#load(\"data.bin\", string) == \"A\\x00B\\n\")\n}\n"
		bundle := check_text("/project/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Package)
		description := default_check_description()
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
		string_symbol, lookup_error := semantic.lookup_name(artifact, universe, "string")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		string_type, type_error := semantic.symbol_type(artifact, string_symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		files := [?]Graph_File{{unit = {snapshot = bundle.snapshot}}}
		graph := graph_create(platform.File_System{read_file = graph_file_reader_test_read}, context.allocator)
		graph.files, graph.file_count = files[:], len(files)
		defer {
			graph.files, graph.file_count = nil, 0
			graph_free(&graph)
		}
		reader := Graph_File_Read_Context{graph = &graph}
		defer graph_file_reader_destroy(&reader)
		messages: [1]diagnostic.Message
		storage: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			file_reader = {user_data = &reader, read = graph_file_read},
		}
		found := 0
		first_call: syntax.Node_ID
		for node, i in nodes {
			if node.kind != .Call_Expression {continue}
			if found == 5 {break}
			input.node = syntax.Node_ID(i + 1)
			if found == 0 {first_call = input.node}
			report: semantic.Uncovered_Report
			operand, error := semantic.check_retained_expression(input, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			if found == 3 {
				testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
				if !testing.expect_value(t, sink.message_count, 1) {return}
				testing.expect_value(t, messages[0].message, "Failed to `#load` file: /project/missing.bin; file cannot be found")
				start, _ := source.locate(bundle.snapshot, messages[0].primary.start)
				testing.expect_value(t, start.line, u64(6))
				testing.expect_value(t, start.column, u64(9))
			} else {
				testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
				if found == 0 || found == 4 {
					info, info_error := semantic.type_info(artifact, operand.type)
					testing.expect_value(t, info_error, semantic.Error.None)
					testing.expect_value(t, info.kind, semantic.Type_Kind.Slice)
					if found == 4 {
						u16_symbol, symbol_error := semantic.lookup_name(artifact, universe, "u16")
						u16_type, u16_error := semantic.symbol_type(artifact, u16_symbol)
						equal, equal_error := semantic.types_equal(artifact, info.elem_a, u16_type)
						testing.expect_value(t, symbol_error, semantic.Error.None)
						testing.expect_value(t, u16_error, semantic.Error.None)
						testing.expect_value(t, equal_error, semantic.Error.None)
						testing.expect(t, equal)
					}
				} else {
					equal, equal_error := semantic.types_equal(artifact, operand.type, string_type)
					testing.expect_value(t, equal_error, semantic.Error.None)
					testing.expect(t, equal)
				}
				if found == 2 {
					buffer: [8]u8
					value, format_error := semantic.retained_exact_format(checker, operand.exact, 8, buffer[:], context.allocator)
					testing.expect_value(t, format_error, semantic.Error.None)
					testing.expect_value(t, value, `""`)
				}
			}
			found += 1
		}
		testing.expect_value(t, found, 5)
		input.node, input.expected_type = first_call, string_type
		context_report: semantic.Uncovered_Report
		context_operand, context_error := semantic.check_retained_expression(input, &context_report)
		testing.expect_value(t, context_error, semantic.Error.None)
		equal, equal_error := semantic.types_equal(artifact, context_operand.type, string_type)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
		input.expected_type = 0
		view, view_error := source.view(bundle.snapshot)
		if !testing.expect_value(t, view_error, source.Error.None) {return}
		assert_found := false
		for node, i in nodes {
			if node.kind != .Call_Expression {continue}
			spelling := view.text[int(node.span.start):int(node.span.end)]
			if len(spelling) < len("#assert(") || spelling[:len("#assert(")] != "#assert(" {continue}
			input.node = syntax.Node_ID(i + 1)
			sink.message_count, sink.text_count = 0, 0
			report: semantic.Uncovered_Report
			operand, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			testing.expect_value(t, sink.message_count, 0)
			assert_found = true
			break
		}
		testing.expect(t, assert_found)
		graph.fs.read_file = graph_file_reader_test_missing
		contents: [4]u8
		path: [32]u8
		cached, cached_error := graph_file_read(&reader, 1, "data.bin", .Contents, contents[:], path[:])
		testing.expect_value(t, cached_error, semantic.Error.None)
		testing.expect_value(t, cached.status, semantic.Retained_File_Read_Status.Found)
		testing.expect_value(t, string(contents[:]), "A\x00B\n")
		testing.expect_value(t, string(path[:cached.path_count]), "/project/data.bin")
		exists, exists_error := graph_file_read(&reader, 1, "data.bin", .Exists, nil, nil)
		testing.expect_value(t, exists_error, semantic.Error.None)
		testing.expect_value(t, exists.status, semantic.Retained_File_Read_Status.Found)
	}
	return 0, .Invalid_Path
}

@(private="package")
graph_file_reader_test_missing :: proc(path: string, output: []u8) -> (int, platform.File_Error) {
	return 0, .Not_Found
}

@(private="package")
graph_file_reader_test_invalid :: proc(user_data: rawptr, file: source.File_ID, path: string, mode: semantic.Retained_File_Read_Mode, contents, resolved_path: []u8) -> (semantic.Retained_File_Read_Result, semantic.Error) {
	return {status = .Found, content_count = 1}, .None
}

// Reference: m3directive_exists and m3directive_exists_wrapped.
@(test)
graph_file_reader_checks_exists_and_caches_proven_outcomes :: proc(t: ^testing.T) {
	text := "package p\nf :: proc() {\n" +
		"    _ = #exists(\"data.bin\")\n" +
		"    _ = #exists((\"missing.bin\"))\n" +
		"    _ = #exists(\"empty.bin\")\n" +
		"    _ = #exists(\"denied.bin\")\n}\n"
	bundle := check_text("/project/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	scope, _ := semantic.artifact_scope(artifact, universe, .Package)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	other, other_error := source.create_snapshot(2, "/project/sub/main.odin", "package p\n", context.allocator)
	if !testing.expect_value(t, other_error, source.Error.None) {return}
	defer source.destroy_snapshot(&other)
	files := [?]Graph_File{{unit = {snapshot = bundle.snapshot}}, {unit = {snapshot = other}}}
	graph := graph_create(platform.File_System{read_file = graph_file_reader_test_read}, context.allocator)
	graph.files, graph.file_count = files[:], len(files)
	defer {
		graph.files, graph.file_count = nil, 0
		graph_free(&graph)
	}
	reader := Graph_File_Read_Context{graph = &graph}
	defer graph_file_reader_destroy(&reader)
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		file_reader = {user_data = &reader, read = graph_file_read},
	}
	expected := [?]string{"true", "false", "true", ""}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		if !testing.expect(t, found < len(expected)) {return}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if expected[found] == "" {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, semantic.Error.None) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			buffer: [16]u8
			value, format_error := semantic.retained_exact_format(checker, operand.exact, 16, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, value, expected[found])
		}
		found += 1
	}
	testing.expect_value(t, found, len(expected))
	testing.expect_value(t, sink.message_count, 0)
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		input.file_reader = {}
		report: semantic.Uncovered_Report
		_, no_reader_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, no_reader_error, semantic.Error.Uncovered_Construct)
		input.file_reader.read = graph_file_reader_test_invalid
		_, invalid_reader_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, invalid_reader_error, semantic.Error.Invalid_Value)
		break
	}
	sub, sub_error := graph_file_read(&reader, 2, "data.bin", .Exists, nil, nil)
	testing.expect_value(t, sub_error, semantic.Error.None)
	testing.expect_value(t, sub.status, semantic.Retained_File_Read_Status.Not_Found)
	graph.fs.read_file = graph_file_reader_test_missing
	cached, cached_error := graph_file_read(&reader, 1, "data.bin", .Exists, nil, nil)
	testing.expect_value(t, cached_error, semantic.Error.None)
	testing.expect_value(t, cached.status, semantic.Retained_File_Read_Status.Found)
	unproven, unproven_error := graph_file_read(&reader, 1, "denied.bin", .Exists, nil, nil)
	testing.expect_value(t, unproven_error, semantic.Error.None)
	testing.expect_value(t, unproven.status, semantic.Retained_File_Read_Status.Unknown)
	missing_file, missing_file_error := graph_file_read(&reader, 3, "data.bin", .Exists, nil, nil)
	testing.expect_value(t, missing_file_error, semantic.Error.None)
	testing.expect_value(t, missing_file.status, semantic.Retained_File_Read_Status.Unknown)
}
