package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_file_arity and m3directive_file_arity_wrapped.
@(test)
retained_file_directive_arity_from_parsed_source :: proc(t: ^testing.T) {
	text := "package p\nf :: proc() {\n" +
		"    _ = #load()\n" +
		"    _ = #load((\"a\"), \"b\", \"c\")\n" +
		"    _ = #load_hash()\n" +
		"    _ = #load_hash((\"a\"))\n" +
		"    _ = #load_directory()\n" +
		"    _ = #load_directory((\"a\"), \"b\")\n" +
		"    _ = #exists()\n" +
		"    _ = #exists((\"a\"), \"b\")\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, _ := semantic.artifact_scope(artifact, 0, .Package)
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
	}
	expected := [?]struct {message: string, line, column, end_column: u64}{
		{"'#load' expects 1 or 2 arguments, got 0", 3, 15, 15},
		{"'#load' expects 1 or 2 arguments, got 3", 4, 15, 20},
		{"'#load_hash' expects 2 argument, got 0", 5, 20, 20},
		{"'#load_hash' expects 2 argument, got 1", 6, 20, 25},
		{"'#load_directory' expects 1 argument, got 0", 7, 25, 25},
		{"'#load_directory' expects 1 argument, got 2", 8, 25, 30},
		{"'#exists' expects 1 argument, got 0", 9, 17, 17},
		{"'#exists' expects 1 argument, got 2", 10, 27, 27},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		if !testing.expect(t, found < len(expected)) {return}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, 1) {return}
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].message, expected[found].message)
		start, start_error := source.locate(bundle.snapshot, messages[0].primary.start)
		end, end_error := source.locate(bundle.snapshot, messages[0].primary.end)
		testing.expect_value(t, start_error, source.Error.None)
		testing.expect_value(t, end_error, source.Error.None)
		testing.expect_value(t, start.line, expected[found].line)
		testing.expect_value(t, start.column, expected[found].column)
		testing.expect_value(t, end.column, expected[found].end_column)
		input.diagnostics = nil
		_, without_sink := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
		input.diagnostics = &sink
		found += 1
	}
	testing.expect_value(t, found, len(expected))
}
