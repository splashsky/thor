package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_inline_builtin.
@(test)
retained_builtin_inlining_policy_diagnostics_from_parsed_source :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nf :: proc(x: [1]int) {\n _ = #force_inline len(x)\n _ = #force_no_inline len(x)\n _ = #force_inline expand_to_tuple(x)\n _ = #force_inline len(3)\n _ = #must_tail len(x)\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, _ := semantic.artifact_scope(artifact, file, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	integer_symbol, _ := semantic.lookup_name(artifact, scope, "int")
	integer, _ := semantic.symbol_type(artifact, integer_symbol)
	array, array_error := semantic.artifact_array(artifact, integer, 1)
	if !testing.expect_value(t, array_error, semantic.Error.None) {return}
	x, x_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, array, false, {})
	if !testing.expect_value(t, x_error, semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Value), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	messages: [4]diagnostic.Message
	text: [512]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Policy_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		builtins: [4]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = builtins[:]}
		result, error := semantic.check_retained_expression(input, &report)
		if spelling == "#force_inline len(3)" {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Inlining operators are not allowed on built-in procedures")
			}
			found += 1
			continue
		}
		if spelling == "#must_tail len(x)" {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			found += 1
			continue
		}
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, result.provenance, syntax.Node_Ref{input.node, node.span})
		hash, _ := syntax.first_child(tree, input.node)
		name, _ := syntax.next_sibling(tree, hash)
		call, _ := syntax.next_sibling(tree, name)
		callee, _ := syntax.first_child(tree, call)
		callee_node, callee_error := syntax.node(tree, callee)
		call_node, call_node_error := syntax.node(tree, call)
		if !testing.expect_value(t, callee_error, syntax.Error.None) ||
		   !testing.expect_value(t, call_node_error, syntax.Error.None) {return}
		if spelling == "#force_inline expand_to_tuple(x)" {
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
			testing.expect_value(t, messages[0].primary, callee_node.span)
		} else {
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].primary, call_node.span)
			testing.expect_value(t, messages[0].message, "Inlining operators are not allowed on built-in procedures")
		}
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		input.diagnostics = nil
		_, no_sink := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, no_sink, semantic.Error.Uncovered_Construct)
		input.diagnostics = &sink
		found += 1
	}
	testing.expect_value(t, found, 5)
}
