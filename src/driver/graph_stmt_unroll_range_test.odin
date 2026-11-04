package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_unroll_range_invalid, m3directive_unroll_range_runtime,
// m3directive_unroll_range_depth, and their wrapped variants.
@(test)
retained_unroll_checks_range_before_body :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(n: int) {\n" +
		"    #unroll for i in 2..<1 {_ = i}\n" +
		"    #unroll(2) for i in ((1)..<(1)) {_ = i}\n" +
		"    #unroll for i in (0..<3) {_ = i}\n" +
		"    #unroll for i in n..<4 {_ = i}\n" +
		"    #unroll(2) for i in ((0)..=(n)) {_ = i}\n" +
		"    #unroll for i in 0..<1023 {_ = i}\n" +
		"    #unroll for i in 1..=1024 {_ = i}\n" +
		"    #unroll((2)) for i in (0..<1024) {_ = i}\n" +
		"    #unroll for i in 0..<2 {#unroll for j in 0..<1024 {_, _ = i, j}}\n}\n"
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
	n, _ := semantic.artifact_symbol(artifact, "n", scope, .Variable, int_type, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) {return}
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
		want := semantic.Error.None if found == 2 || found == 5 else semantic.Error.Uncovered_Construct
		testing.expect_value(t, semantic.check_retained_statement(input, &report), want)
		count := 0 if found == 2 || found == 5 || found >= 8 else 1
		if testing.expect_value(t, sink.message_count, count) && count == 1 {
			message := "Invalid interval range"
			if found >= 3 && found <= 4 {message = "Interval expressions must be constant"}
			if found >= 6 {
				message = "'#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth (1024 levels >= 1024 maximum levels)"
			}
			testing.expect_value(t, messages[0].message, message)
			position, position_error := source.locate(bundle.snapshot, messages[0].primary.start)
			testing.expect_value(t, position_error, source.Error.None)
			testing.expect_value(t, position.line, u64(found + 3))
			if found < 5 {
				testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
			} else {
				testing.expect_value(t, position.column, u64(6))
				testing.expect_value(t, messages[0].primary.end, node.span.end)
				if testing.expect_value(t, len(messages[0].notes), 1) {
					testing.expect_value(t, messages[0].notes[0], "\tUse a normal 'for' loop instead by removing the 'inline' prefix")
				}
			}
		}
		found += 1
	}
	testing.expect_value(t, found, 10)
}
