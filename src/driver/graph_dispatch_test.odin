package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_dispatch_reports_uncovered_nodes_and_builtins :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nx :: 1 + 2\nf :: proc() {return}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	scope, _ := semantic.artifact_scope(artifact, 0, .Package)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	literal, statement, call: syntax.Node_ID
	for node, i in nodes {
		if literal == 0 && node.kind == .Literal_Expression {literal = syntax.Node_ID(i + 1)}
		if statement == 0 && node.kind == .Return_Statement {statement = syntax.Node_ID(i + 1)}
		if call == 0 && node.kind == .Binary_Expression {call = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, literal != 0 && statement != 0 && call != 0) {return}
	builtins: [1]semantic.Builtin_Uncovered
	report := semantic.Uncovered_Report{builtins = builtins[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = literal,
		snapshot = bundle.snapshot, description = default_check_description(),
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		scratch = context.allocator,
	}
	operand, expression_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, expression_error, semantic.Error.None)
	testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
	testing.expect(t, operand.exact != 0)
	input.node = statement
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
	input.node = 1
	_, fallback_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, fallback_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, report.node_total, u64(2))
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Literal_Expression)], u64(0))
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Return_Statement)], u64(1))
	testing.expect_value(t, report.node_counts[int(syntax.Kind.File)], u64(1))
	input.node = call
	unknown := semantic.Builtin_ID(max(u32))
	other_unknown := semantic.Builtin_ID(max(u32) - 1)
	_, first_builtin_error := semantic.check_retained_builtin(input, unknown, &report)
	_, second_builtin_error := semantic.check_retained_builtin(input, unknown, &report)
	_, exhausted := semantic.check_retained_builtin(input, other_unknown, &report)
	testing.expect_value(t, first_builtin_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, second_builtin_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, exhausted, semantic.Error.Exhausted)
	testing.expect_value(t, report.builtin_total, u64(2))
	testing.expect_value(t, report.builtin_count, 1)
	testing.expect_value(t, builtins[0].id, unknown)
	testing.expect_value(t, builtins[0].count, u64(2))
	testing.expect_value(t, builtins[0].first, nodes[int(call) - 1].span)
	input.scope = 0
	_, invalid := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, invalid, semantic.Error.Invalid_Scope)
	testing.expect_value(t, report.node_total, u64(2))
	input.scope = scope
	input.snapshot = nil
	_, invalid_source := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, invalid_source, semantic.Error.Invalid_Value)
	testing.expect_value(t, report.node_total, u64(2))
	input.snapshot = bundle.snapshot
	input.expected_type = semantic.Type_ID(999)
	_, invalid_hint := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, invalid_hint, semantic.Error.Invalid_Type)
	testing.expect_value(t, report.node_total, u64(2))
}
