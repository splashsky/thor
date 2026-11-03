package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: assert_constant_reject and assert_nil_reject.
@(test)
retained_type_assertion_rejects_constant_and_untyped_values :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nf :: proc() {\n _ = (5).(int)\n _ = nil.(int)\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Type_Assertion_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		expected := ""
		switch spelling {
		case "(5).(int)": expected = "A type assertion cannot be applied to a constant expression: '(5)'"
		case "nil.(int)": expected = "A type assertion cannot be applied to an untyped expression: 'nil'"
		case: continue
		}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, 1) {return}
		child, child_error := syntax.first_child(tree, input.node)
		child_node, child_node_error := syntax.node(tree, child)
		testing.expect_value(t, child_error, syntax.Error.None)
		testing.expect_value(t, child_node_error, syntax.Error.None)
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, child_node.span)
		testing.expect_value(t, messages[0].message, expected)
		input.diagnostics = nil
		_, without_sink := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
		input.diagnostics = &sink
		found += 1
	}
	testing.expect_value(t, found, 2)
}
