package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_directive_uncalled and m3expr_directive_unknown.
@(test)
retained_directive_diagnostics_from_parsed_source :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nf :: proc() {\n _ = #config\n _ = #missing\n _ = #line\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Basic_Directive {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		expected := ""
		switch spelling {
		case "#config": expected = "'#config' must be used as a call"
		case "#missing": expected = "Unknown directive: #missing"
		case "#line":
		case: continue
		}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if spelling == "#line" {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			hash_id, hash_error := syntax.first_child(tree, input.node)
			hash, hash_node_error := syntax.node(tree, hash_id)
			testing.expect_value(t, hash_error, syntax.Error.None)
			testing.expect_value(t, hash_node_error, syntax.Error.None)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, hash.span)
			testing.expect_value(t, messages[0].message, expected)
			input.diagnostics = nil
			_, without_sink := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
			input.diagnostics = &sink
		}
		found += 1
	}
	testing.expect_value(t, found, 3)
}
