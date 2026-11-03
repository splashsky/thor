package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_expand_alias_parenthesized, m3expr_expand_alias_mixed, m3expr_expand_alias_when, m3expr_expand_alias_autocast.
@(test)
retained_parsed_builtin_alias_reports_reference_error :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package main\n\nmain :: proc() {\n\t_ = (expand_to_tuple)([1]int{7})\n\t_ = expand_to_tuple(1, x = 2)\n\t_ = expand_values(1)\n\t_ = (auto_cast expand_to_tuple)([1]int{7})\n\t_ = (expand_to_tuple when true else expand_values)([1]int{7})\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	call, mixed_call, canonical_call, autocast_call, when_call: syntax.Node_ID
	for node, i in nodes {
		if node.kind == .Call_Expression && node.span.end <= u64(len(view.text)) {
			switch view.text[int(node.span.start):int(node.span.end)] {
			case "(expand_to_tuple)([1]int{7})": call = syntax.Node_ID(i + 1)
			case "expand_to_tuple(1, x = 2)": mixed_call = syntax.Node_ID(i + 1)
			case "expand_values(1)": canonical_call = syntax.Node_ID(i + 1)
			case "(auto_cast expand_to_tuple)([1]int{7})": autocast_call = syntax.Node_ID(i + 1)
			case "(expand_to_tuple when true else expand_values)([1]int{7})": when_call = syntax.Node_ID(i + 1)
			}
		}
	}
	if !testing.expect(t, call != 0) {return}
	if !testing.expect(t, mixed_call != 0) {return}
	if !testing.expect(t, canonical_call != 0) {return}
	if !testing.expect(t, autocast_call != 0) {return}
	if !testing.expect(t, when_call != 0) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	builtins: [4]semantic.Builtin_Uncovered
	report := semantic.Uncovered_Report{builtins = builtins[:]}
	_, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, messages[0].primary, source.Span{1, 36, 53})
	testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
	input.node = mixed_call
	sink.message_count = 0
	_, error = semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.node = canonical_call
	_, error = semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.node = autocast_call
	_, error = semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.node = when_call
	_, error = semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	callee_id, callee_error := syntax.first_child(tree, when_call)
	callee_node, callee_node_error := syntax.node(tree, callee_id)
	testing.expect_value(t, callee_error, syntax.Error.None)
	testing.expect_value(t, callee_node_error, syntax.Error.None)
	testing.expect_value(t, messages[0].primary, callee_node.span)
	testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
	input.node = call
	input.diagnostics = nil
	_, error = semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
}
