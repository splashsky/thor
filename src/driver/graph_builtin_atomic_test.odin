package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3builtin_atomic_exchange_explicit and m3builtin_atomic_exchange_explicit_wrapped.
@(test)
retained_atomic_exchange_infers_selected_order :: proc(t: ^testing.T) {
	for order in ([?]string{"Relaxed", "Consume", "Acquire", "Release", "Acq_Rel", "Seq_Cst"}) {
		buffer: [128]u8
		at := copy(buffer[:], "package p\nf :: proc(p: ^i32) {_ = L((p), (7), (.")
		at += copy(buffer[at:], order)
		at += copy(buffer[at:], "))}\n")
		bundle := check_text("input.odin", string(buffer[:at]), context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		call: syntax.Node_ID
		for node, i in nodes {
			if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, call != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
		description := default_check_description()
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
		if !testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics, {
			target_known = true, description = description, atomic_memory_order_known = true,
		}), semantic.Error.None) {return}
		element_symbol, _ := semantic.lookup_name(artifact, universe, "i32")
		element, _ := semantic.symbol_type(artifact, element_symbol)
		pointer, _ := semantic.artifact_pointer(artifact, element)
		p, _ := semantic.artifact_symbol(artifact, "p", scope, .Variable, pointer, false, {})
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, p, .Variable), semantic.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = call, snapshot = bundle.snapshot,
			description = description, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		uncovered: [4]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = uncovered[:]}
		result, error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), &report)
		if !testing.expectf(t, error == .None, "%s: %v at %v", order, error, report.first_kind) {return}
		testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
		equal, equal_error := semantic.types_equal(artifact, result.type, element)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
	}
}
