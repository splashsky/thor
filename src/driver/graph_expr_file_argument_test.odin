package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_file_argument and m3directive_file_argument_wrapped.
@(test)
retained_file_directive_argument_diagnostics :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(s: string) {\n" +
		"    _ = #load(123)\n" +
		"    _ = #load((s))\n" +
		"    _ = #load_hash(\"a\", 123)\n" +
		"    _ = #load_hash((123), \"a\")\n" +
		"    _ = #load_directory(123)\n" +
		"    _ = #load_directory((s))\n" +
		"    _ = #exists(123)\n" +
		"    _ = #exists((s))\n" +
		"    _ = #load_hash(\"a\", \"crc32\")\n}\n"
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
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	string_symbol, lookup_error := semantic.lookup_name(artifact, universe, "string")
	if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
	string_type, type_error := semantic.symbol_type(artifact, string_symbol)
	if !testing.expect_value(t, type_error, semantic.Error.None) {return}
	s, symbol_error := semantic.artifact_symbol(artifact, "s", scope, .Variable, string_type, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, s, .Variable), semantic.Error.None) {return}
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	expected := [?]struct {message: string, line, column, end_column: u64}{
		{"'#load' expected a constant string, got untyped integer", 3, 15, 18},
		{"'#load' expected a constant string argument", 4, 15, 18},
		{"'#load_hash' expected a constant string, got untyped string", 5, 25, 28},
		{"'#load_hash' expected a constant string, got untyped integer", 6, 20, 25},
		{"'#load_directory' expected a constant string, got untyped integer", 7, 25, 28},
		{"'#load_directory' expected a constant string argument", 8, 25, 28},
		{"'#exists' expected a constant string argument", 9, 17, 20},
		{"'#exists' expected a constant string argument", 10, 17, 20},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if found == len(expected) {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			found += 1
			continue
		}
		if !testing.expect(t, found < len(expected)) ||
		   !testing.expect_value(t, error, semantic.Error.None) {return}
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
		found += 1
	}
	testing.expect_value(t, found, len(expected) + 1)
}
