package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_unroll_argument and m3directive_unroll_argument_wrapped.
@(test)
retained_unroll_argument_findings_remain_uncovered :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(n: int) {\n" +
		"    #unroll(0) for i in 0..<4 {_ = i}\n" +
		"    #unroll((-2)) for i in 0..<4 {_ = i}\n" +
		"    #unroll(1+1024) for i in 0..<4 {_ = i}\n" +
		"    #unroll((false)) for i in 0..<4 {_ = i}\n" +
		"    #unroll(n) for i in 0..<4 {_ = i}\n" +
		"    #unroll(count=0, (3)) for i in 0..<4 {_ = i}\n" +
		"    #unroll(1) for i in 0..<4 {_ = i}\n" +
		"    #unroll((1024)) for i in 0..<4 {_ = i}\n}\n"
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
	int_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
	if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
	int_type, type_error := semantic.symbol_type(artifact, int_symbol)
	if !testing.expect_value(t, type_error, semantic.Error.None) {return}
	n, symbol_error := semantic.artifact_symbol(artifact, "n", scope, .Variable, int_type, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) {return}
	messages: [4]diagnostic.Message
	storage: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	Expected :: struct {message: string, line, column, end_column: u64}
	expected := [?][]Expected{
		{{"Expected a constant integer >= 1 for #unroll, got 0", 3, 13, 14}},
		{{"Expected a constant integer >= 1 for #unroll, got -2", 4, 13, 17}},
		{{"Too large of a value for #unroll, got 1025, expected <= 1024", 5, 13, 19}},
		{{"Expected a constant integer for #unroll, got '(false)'", 6, 13, 20}},
		{{"Expected a constant integer for #unroll, got 'n'", 7, 13, 14}},
		{
			{"#unroll only supports a single argument for the unroll per loop amount", 8, 22, 25},
			{"#unroll does not yet support named arguments", 8, 13, 20},
			{"Expected a constant integer >= 1 for #unroll, got 0", 8, 19, 20},
		},
		{},
		{},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Unroll_For_Statement {continue}
		if !testing.expect(t, found < len(expected)) {return}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		want := semantic.Error.Uncovered_Construct if found < 6 else semantic.Error.None
		testing.expect_value(t, semantic.check_retained_statement(input, &report), want)
		if testing.expect_value(t, sink.message_count, len(expected[found])) {
			for want, j in expected[found] {
				testing.expect_value(t, messages[j].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[j].message, want.message)
				start, start_error := source.locate(bundle.snapshot, messages[j].primary.start)
				end, end_error := source.locate(bundle.snapshot, messages[j].primary.end)
				testing.expect_value(t, start_error, source.Error.None)
				testing.expect_value(t, end_error, source.Error.None)
				testing.expect_value(t, start.line, want.line)
				testing.expect_value(t, start.column, want.column)
				testing.expect_value(t, end.column, want.end_column)
			}
		}
		input.diagnostics = nil
		testing.expect_value(t, semantic.check_retained_statement(input, &report), want)
		input.diagnostics = &sink
		found += 1
	}
	testing.expect_value(t, found, len(expected))
}
