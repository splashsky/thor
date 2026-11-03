package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// The reference accepts these implicit selectors by inferring the opposite operand's type.
@(test)
retained_implicit_context_fails_closed :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nE :: enum { A, B }\nf :: proc() {\n _ = E.A == (.A)\n _ = (.A) == E.B\n _ = (.A) if true else E.B\n _ = E.A if true else (.B)\n}\nbad :: +.A\nbad_call :: (.A)(1 / 0)\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	messages: [8]diagnostic.Message
	text: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Binary_Expression && node.kind != .Conditional_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if spelling != "E.A == (.A)" && spelling != "(.A) == E.B" &&
		   spelling != "(.A) if true else E.B" && spelling != "E.A if true else (.B)" {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		_, error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		found += 1
	}
	testing.expect_value(t, found, 4)
	for node, i in nodes {
		if node.kind != .Unary_Expression || view.text[int(node.span.start):int(node.span.end)] != "+.A" {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		_, error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Cannot determine type for implicit selector expression '.A'")
		}
		found += 1
	}
	testing.expect_value(t, found, 5)
	for node, i in nodes {
		if node.kind != .Call_Expression || view.text[int(node.span.start):int(node.span.end)] != "(.A)(1 / 0)" {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		_, error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		if testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[1].message, "Cannot determine type for implicit selector expression '.A'")
		}
		found += 1
	}
	testing.expect_value(t, found, 6)
}
