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
	case "/project/data.bin": return 0, .Too_Large
	case "/project/empty.bin": return 0, .None
	case "/project/sub/data.bin": return 0, .Not_Found
	case "/project/missing.bin": return 0, .Not_Found
	case "/project/denied.bin": return 0, .IO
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
