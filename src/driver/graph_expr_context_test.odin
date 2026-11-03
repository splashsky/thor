package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_context_global.
@(test)
retained_parsed_context_reports_reference_global_error :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n\nbad :: context\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, scope_error := semantic.artifact_scope(artifact, 0, .File)
	if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	context_node: syntax.Node_ID
	for node, i in nodes {
		if node.kind == .Identifier_Expression && node.span.start == 18 && node.span.end == 25 &&
		   view.text[int(node.span.start):int(node.span.end)] == "context" {
			context_node = syntax.Node_ID(i + 1)
			break
		}
	}
	if !testing.expect(t, context_node != 0) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = context_node, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
		context_availability = .Unavailable,
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, messages[0].primary, source.Span{1, 18, 25})
	testing.expect_value(t, messages[0].message, "'context' is only allowed within procedures")
}
