package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3runtime_shift and m3runtime_shift_bounds with wrapped forms.
@(test)
retained_runtime_shifts_from_parsed_source :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(x: u8, n: uint) {\n" +
		" _ = x >> 4\n _ = (x) >> (4)\n _ = x << n\n" +
		" _ = x >> -1\n _ = (x) >> (-1)\n" +
		" _ = x << 1025\n _ = (x) << (1025)\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, _ := semantic.artifact_scope(artifact, pkg, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	u8_symbol, _ := semantic.lookup_name(artifact, scope, "u8")
	uint_symbol, _ := semantic.lookup_name(artifact, scope, "uint")
	u8_type, _ := semantic.symbol_type(artifact, u8_symbol)
	uint_type, _ := semantic.symbol_type(artifact, uint_symbol)
	x, _ := semantic.artifact_symbol(artifact, "x", scope, .Variable, u8_type, false, {})
	n, _ := semantic.artifact_symbol(artifact, "n", scope, .Variable, uint_type, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Variable), semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	expected := [?]struct {message, amount: string}{
		{}, {}, {},
		{"Shift amount '-1' cannot be negative", "-1"},
		{"Shift amount '(-1)' cannot be negative", "(-1)"},
		{"Shift amount '1025' must be <= 1024", "1025"},
		{"Shift amount '(1025)' must be <= 1024", "(1025)"},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Binary_Expression {continue}
		if !testing.expect(t, found < len(expected)) {return}
		messages: [2]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = syntax.Node_ID(i + 1),
			snapshot = bundle.snapshot, description = description, scratch = context.allocator,
			diagnostics = &sink, number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		if expected[found].message == "" {
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Value)
			testing.expect_value(t, value.type, u8_type)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, expected[found].message)
				span := messages[0].primary
				testing.expect_value(t, view.text[int(span.start):int(span.end)], expected[found].amount)
			}
		}
		found += 1
	}
	testing.expect_value(t, found, len(expected))
}
