package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_nonboolean_condition_reports_reference_diagnostic :: proc(t: ^testing.T) {
	text := "package p\nmain :: proc() {for 1 {}}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	block, condition := syntax.Node_ID(0), syntax.Node_ID(0)
	for node, i in nodes {
		if block == 0 && node.kind == .Block_Statement {block = syntax.Node_ID(i + 1)}
		if node.kind == .Literal_Expression {condition = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, block != 0 && condition != 0) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	messages: [2]diagnostic.Message
	buffer: [128]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
		description = default_check_description(), diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Non-boolean condition in 'for' statement")
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, nodes[int(condition) - 1].span)
	}
	input.diagnostics = nil
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
}
