package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_expand_alias_variable.
@(test)
retained_builtin_alias_dispatch_after_callee_check :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nf :: proc() {\n _ = expand_to_tuple(x)\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	int_symbol, lookup_error := semantic.lookup_name(artifact, scope, "int")
	if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
	integer, integer_error := semantic.symbol_type(artifact, int_symbol)
	if !testing.expect_value(t, integer_error, semantic.Error.None) {return}
	array, array_error := semantic.artifact_array(artifact, integer, 1)
	if !testing.expect_value(t, array_error, semantic.Error.None) {return}
	x, symbol_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, array, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Value), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	call: syntax.Node_ID
	for node, i in nodes {
		if node.kind == .Call_Expression && view.text[int(node.span.start):int(node.span.end)] == "expand_to_tuple(x)" {
			call = syntax.Node_ID(i + 1)
			break
		}
	}
	if !testing.expect(t, call != 0) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = call, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	builtins: [4]semantic.Builtin_Uncovered
	report := semantic.Uncovered_Report{builtins = builtins[:]}
	result, error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
	testing.expect_value(t, result.type, integer)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	callee, callee_error := syntax.first_child(tree, call)
	callee_node, callee_node_error := syntax.node(tree, callee)
	testing.expect_value(t, callee_error, syntax.Error.None)
	testing.expect_value(t, callee_node_error, syntax.Error.None)
	testing.expect_value(t, messages[0].primary, callee_node.span)
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
	sink.message_count, sink.text_count = 0, 0
	direct, direct_error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Expand_Values), &report)
	testing.expect_value(t, direct_error, semantic.Error.None)
	testing.expect_value(t, direct.mode, semantic.Addressing_Mode.Value)
	testing.expect_value(t, direct.type, integer)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].primary, callee_node.span)
	testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
	input.diagnostics = nil
	_, no_sink_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
}
