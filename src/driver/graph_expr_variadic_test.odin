package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3expr_nonfinal_variadic_basic and m3expr_nonfinal_variadic_named.
@(test)
retained_nonfinal_variadic_binds_named_and_spread_arguments :: proc(t: ^testing.T) {
	for example in ([?]struct {call: string, wrong_tail: bool, expected: semantic.Error}{
		{"f()", false, .None},
		{"f(x, x, tail = y)", false, .None},
		{"(f)((x), tail = (y))", false, .None},
		{"f(..s, tail = y)", false, .None},
		{"f(items = s, tail = y)", false, .None},
		{"f(items = s)", false, .None},
		{"f(x, tail = y)", true, .Uncovered_Construct},
	}) {
		prefix := "package p\nf :: proc(items: ..int, tail: int = 1) -> int {return tail}\nu :: proc() { _ = "
		suffix := " }\n"
		text := make([]u8, len(prefix) + len(example.call) + len(suffix))
		defer delete(text)
		at := copy(text, prefix)
		at += copy(text[at:], example.call)
		copy(text[at:], suffix)
		bundle := check_text("input.odin", string(text), context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		call, signature_node := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Type && signature_node == 0 {signature_node = syntax.Node_ID(i + 1)}
			if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, call != 0 && signature_node != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		messages: [2]diagnostic.Message
		buffer: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = signature_node,
			snapshot = bundle.snapshot, number_reader = reader,
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		type_operand, signature_error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, signature_error == .None, "signature: %v at %v", signature_error, report.first_kind) {return}
		if !testing.expect_value(t, type_operand.mode, semantic.Addressing_Mode.Type) {return}
		signature := type_operand.type
		callee, callee_error := semantic.artifact_symbol(artifact, "f", file, .Variable, signature, false, {})
		if !testing.expect_value(t, callee_error, semantic.Error.None) {return}
		if !testing.expect_value(t, semantic.retained_register_resolved_entity(checker, callee, .Variable), semantic.Error.None) {return}
		int_symbol, _ := semantic.lookup_name(artifact, file, "int")
		bool_symbol, _ := semantic.lookup_name(artifact, file, "bool")
		integer, _ := semantic.symbol_type(artifact, int_symbol)
		boolean, _ := semantic.symbol_type(artifact, bool_symbol)
		runtime, _ := semantic.artifact_scope(artifact, universe, .Package)
		_, context_error := semantic.artifact_symbol(artifact, "Context", runtime, .Type_Name, integer, false, {})
		if !testing.expect_value(t, context_error, semantic.Error.None) {return}
		input.runtime_scope, input.context_availability = runtime, .Available
		slice, slice_error := semantic.artifact_slice(artifact, integer)
		if !testing.expect_value(t, slice_error, semantic.Error.None) {return}
		for variable in ([?]struct {name: string, type: semantic.Type_ID}{
			{"x", integer}, {"y", boolean if example.wrong_tail else integer}, {"s", slice},
		}) {
			symbol, symbol_error := semantic.artifact_symbol(artifact, variable.name, file, .Variable, variable.type, false, {})
			if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
			if !testing.expect_value(t, semantic.retained_register_resolved_entity(checker, symbol, .Variable), semantic.Error.None) {return}
		}
		input.node = call
		result, error := semantic.check_retained_expression(input, &report)
		testing.expectf(t, error == example.expected, "%q: got %v, wanted %v", example.call, error, example.expected)
		if example.expected == .None {
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			testing.expect_value(t, result.type, integer)
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}
