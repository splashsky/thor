package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3directive_assert_false and m3directive_assert_false_wrapped.
@(test)
retained_assert_reports_proven_package_failures :: proc(t: ^testing.T) {
	text := "package p\nx :: #assert(false)\ny :: #assert((false), (\"reason\"))\n" +
		"z :: #assert(true)\na :: #assert(false == true)\nf :: proc() {#assert(false)}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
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
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	expected := [?]string{
		"Compile time assertion: false",
		"Compile time assertion: (false) ((\"reason\"))",
		"", "", "",
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		callee, callee_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
		if callee_error != .None || callee == 0 {testing.expect(t, false); return}
		callee_node, callee_node_error := syntax.node(tree, callee)
		if callee_node_error != .None {testing.expect(t, false); return}
		if callee_node.kind != .Basic_Directive {continue}
		if !testing.expect(t, found < len(expected)) {return}
		input.node = syntax.Node_ID(i + 1)
		sink = {messages = messages[:], text = storage[:]}
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if found >= 3 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			testing.expect_value(t, operand.provenance, syntax.Node_Ref{input.node, node.span})
			if found < 2 && testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary, node.span)
				testing.expect_value(t, messages[0].message, expected[found])
			} else if found == 2 {
				testing.expect_value(t, sink.message_count, 0)
			}
			if found == 0 {
				input.diagnostics = nil
				_, no_sink_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
				input.diagnostics = &sink
			}
		}
		found += 1
	}
	testing.expect_value(t, found, len(expected))
}
