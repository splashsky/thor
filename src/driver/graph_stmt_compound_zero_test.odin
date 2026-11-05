package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_compound_zero_reports_reference_error :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string}{
		{"package p\nmain :: proc() {value /= 0}\n", "Division by zero not allowed"},
		{"package p\nmain :: proc() {value %= 0}\n", "Division by zero through '%' not allowed"},
		{"package p\nmain :: proc() {value %%= 0}\n", "Division by zero through '%%' not allowed"},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		assignment, zero := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Assignment_Statement {assignment = syntax.Node_ID(i + 1)}
			if node.kind == .Literal_Expression {zero = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, assignment != 0 && zero != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		universe, universe_error := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, universe_error, semantic.Error.None) {return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		scope, scope_error := semantic.artifact_scope(artifact, universe, .Procedure)
		if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
		int_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		int_type, type_error := semantic.symbol_type(artifact, int_symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "value", scope, .Variable, int_type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Variable), semantic.Error.None)
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = assignment, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.None)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, nodes[int(zero) - 1].span)
		}
		input.diagnostics = nil
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		input.diagnostics = &sink
		input.options.integer_division_by_zero = .Zero
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.None)
		testing.expect_value(t, sink.message_count, 1)
	}
}
