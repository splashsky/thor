package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3directive_unroll_array and m3directive_unroll_array_wrapped.
@(test)
retained_unroll_checks_array_values :: proc(t: ^testing.T) {
	text := "package p\nf :: proc() {\n" +
		"#unroll for value, index in values {_, _ = value, index}\n" +
		"#unroll((2)) for value in (values) {_ = (value)}\n" +
		"#unroll(2) for value in empty {_ = value}\n" +
		"#unroll(2) for value in big {_ = value}\n" +
		"#unroll for value in empty {_ = value}\n" +
		"#unroll for value in big {_ = value}\n" +
		"#unroll(1024) for value in values {_ = value}\n" +
		"#unroll(2) for value, index in slice {_, _ = value, index}\n" +
		"#unroll((3)) for value in ((slice)) {_ = (value)}\n" +
		"#unroll for value in slice {_ = value}\n}\n"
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
	scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
	int_type, _ := semantic.symbol_type(artifact, int_symbol)
	for example in ([?]struct {name: string, count: u64}{{"values", 3}, {"empty", 0}, {"big", 1024}}) {
		array, array_error := semantic.artifact_array(artifact, int_type, example.count)
		if !testing.expect_value(t, array_error, semantic.Error.None) {return}
		symbol, symbol_error := semantic.artifact_symbol(artifact, example.name, scope, .Variable, array, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None) {return}
	}
	slice, slice_error := semantic.artifact_slice(artifact, int_type)
	if !testing.expect_value(t, slice_error, semantic.Error.None) {return}
	symbol, symbol_error := semantic.artifact_symbol(artifact, "slice", scope, .Variable, slice, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None) {return}
	messages: [2]diagnostic.Message
	notes: [1]string
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Unroll_For_Statement {continue}
		input.node = syntax.Node_ID(i + 1)
		sink = {messages = messages[:], notes = notes[:], text = storage[:]}
		report: semantic.Uncovered_Report
		want := semantic.Error.None if found < 4 || found == 7 || found == 8 else semantic.Error.Uncovered_Construct
		testing.expect_value(t, semantic.check_retained_statement(input, &report), want)
		count := 1 if found == 5 || found == 6 else 0
		if testing.expect_value(t, sink.message_count, count) && count == 1 {
			testing.expect_value(t, messages[0].message, "'#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth (1024 levels >= 1024 maximum levels)")
		}
		found += 1
	}
	testing.expect_value(t, found, 10)
}
