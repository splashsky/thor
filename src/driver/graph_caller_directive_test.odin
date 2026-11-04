package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3directive_caller_expression_call and m3directive_caller_expression_invalid_wrapped.
@(test)
retained_caller_expression_checks_call_arguments :: proc(t: ^testing.T) {
	text := "package p\nf :: proc() {_ = #caller_expression(); _ = #caller_expression(1); " +
		"_ = #caller_expression((1)); _ = #caller_expression(name); _ = #caller_expression(1, 2)}\n" +
		"g :: proc(s := #caller_expression()) {}\n"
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
	scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		sink = {messages = messages[:], text = storage[:]}
		report: semantic.Uncovered_Report
		result, error := semantic.check_retained_expression(input, &report)
		if found >= 3 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			testing.expect(t, result.type != 0)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{input.node, node.span})
			if found == 0 {
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "'#caller_expression' expected an identifier")
				callee, _ := syntax.first_child(tree, input.node)
				arguments, _ := syntax.next_sibling(tree, callee)
				argument, _ := syntax.first_child(tree, arguments)
				argument_node, _ := syntax.node(tree, argument)
				testing.expect_value(t, messages[0].primary, argument_node.span)
			}
		}
		found += 1
	}
	testing.expect_value(t, found, 6)
}

// Reference: m3directive_caller_expression_bare and m3directive_caller_expression_bare_wrapped.
@(test)
retained_caller_expression_rejects_nondefaults :: proc(t: ^testing.T) {
	text := "package p\nx :: #caller_expression\ny :: (#caller_expression)\nf :: proc(s := #caller_expression) {}\n"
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
	found := 0
	for node, i in nodes {
		if node.kind != .Basic_Directive {continue}
		input.node = syntax.Node_ID(i + 1)
		sink = {messages = messages[:], text = storage[:]}
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if found == 2 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
			testing.expect(t, operand.type != 0)
			testing.expect_value(t, operand.provenance, syntax.Node_Ref{input.node, node.span})
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary.start, node.span.start)
				testing.expect_value(t, messages[0].primary.end, node.span.start + 1)
				testing.expect_value(t, messages[0].message, "#caller_expression may only be used as a default argument parameter")
			}
		}
		found += 1
	}
	testing.expect_value(t, found, 3)
}
