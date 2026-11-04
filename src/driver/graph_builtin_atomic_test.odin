package driver

import "../diagnostic"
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

		// Reference: m3builtin_atomic_compare_orders and m3builtin_atomic_compare_invalid_pair.
		@(test)
		retained_atomic_compare_exchange_checks_order_pair :: proc(t: ^testing.T) {
			orders := [6]string{"Relaxed", "Consume", "Acquire", "Release", "Acq_Rel", "Seq_Cst"}
			valid := [6][6]bool{
				{true, false, false, false, false, false},
				{true, true, false, false, false, false},
				{true, true, true, false, false, false},
				{true, false, false, false, false, false},
				{true, true, true, false, false, false},
				{true, true, true, false, false, true},
			}
			buffer: [4096]u8
			at := copy(buffer[:], "package p\nf :: proc(p: ^i32) {\n")
			for success in orders {
				for failure in orders {
					at += copy(buffer[at:], "_ = L(p, 1, 2, (.")
					at += copy(buffer[at:], success)
					at += copy(buffer[at:], "), .")
					at += copy(buffer[at:], failure)
					at += copy(buffer[at:], ")\n")
				}
			}
			at += copy(buffer[at:], "_ = L(p, 1, 2, b, .Relaxed)\n_ = L(p, 1, 2, .Relaxed, (b))\n")
			at += copy(buffer[at:], "}\n")
			bundle := check_text("input.odin", string(buffer[:at]), context.allocator, Build_Config{"windows", "amd64"},
			                     inspect_package = true, file_id = 1, keep_parsed = true)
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
			bool_symbol, _ := semantic.lookup_name(artifact, universe, "bool")
			bool_type, _ := semantic.symbol_type(artifact, bool_symbol)
			b, _ := semantic.artifact_symbol(artifact, "b", scope, .Variable, bool_type, false, {})
			if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, b, .Variable), semantic.Error.None) {return}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
				description = description, scratch = context.allocator,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}
			found := 0
			for node, i in nodes {
				if node.kind != .Call_Expression {continue}
				if !testing.expect(t, found < 38) {return}
				input.node = syntax.Node_ID(i + 1)
				uncovered: [1]semantic.Builtin_Uncovered
				report := semantic.Uncovered_Report{builtins = uncovered[:]}
				messages: [1]diagnostic.Message
				storage: [256]u8
				sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
				input.diagnostics = &sink
				result, error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit), &report)
				if found >= 36 {
					testing.expect_value(t, error, semantic.Error.None)
					testing.expect_value(t, result.mode, semantic.Addressing_Mode.Invalid)
					if !testing.expect_value(t, sink.message_count, 1) {return}
					expected := "Expected a constant Atomic_Memory_Order value for the success ordering of 'atomic_compare_exchange_weak_explicit', got bool" if found == 36 else
					            "Expected a constant Atomic_Memory_Order value for the failure ordering of 'atomic_compare_exchange_weak_explicit', got bool"
					testing.expect_value(t, messages[0].message, expected)
					callee, _ := syntax.first_child(tree, input.node)
					list, _ := syntax.next_sibling(tree, callee)
					order_node, _ := syntax.first_child(tree, list)
					for _ in 0..<(3 if found == 36 else 4) {order_node, _ = syntax.next_sibling(tree, order_node)}
					order, _ := syntax.node(tree, order_node)
					testing.expect_value(t, messages[0].primary, order.span)
					found += 1
					continue
				}
				success, failure := found / 6, found % 6
				if valid[success][failure] {
					if !testing.expectf(t, error == .None, "%s/%s: %v at %v", orders[success], orders[failure], error, report.first_kind) {return}
					testing.expect_value(t, result.mode, semantic.Addressing_Mode.Optional_Ok)
					testing.expect_value(t, result.intrinsic_effect, semantic.Retained_Intrinsic_Effect.Atomic_Read_Modify_Write)
					equal, equal_error := semantic.types_equal(artifact, result.type, element)
					testing.expect_value(t, equal_error, semantic.Error.None)
					testing.expect(t, equal)
					testing.expect_value(t, sink.message_count, 0)
				} else {
					testing.expect_value(t, error, semantic.Error.None)
					testing.expect_value(t, result.mode, semantic.Addressing_Mode.Optional_Ok)
					testing.expect_value(t, result.intrinsic_effect, semantic.Retained_Intrinsic_Effect.Unknown)
					if !testing.expect_value(t, sink.message_count, 1) {return}
					expected: [256]u8
					n := copy(expected[:], "Illegal memory order pairing for 'atomic_compare_exchange_weak_explicit', success = .")
					n += copy(expected[n:], orders[success])
					n += copy(expected[n:], ", failure = .")
					n += copy(expected[n:], orders[failure])
					testing.expect_value(t, messages[0].message, string(expected[:n]))
					testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
					callee, _ := syntax.first_child(tree, input.node)
					list, _ := syntax.next_sibling(tree, callee)
					order_node, _ := syntax.first_child(tree, list)
					for _ in 0..<3 {order_node, _ = syntax.next_sibling(tree, order_node)}
					order, _ := syntax.node(tree, order_node)
					testing.expect_value(t, messages[0].primary, order.span)
					input.diagnostics = nil
					_, uncovered_error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit), &report)
					testing.expect_value(t, uncovered_error, semantic.Error.Uncovered_Construct)
				}
				found += 1
			}
			testing.expect_value(t, found, 38)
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
