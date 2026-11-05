package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3cross_atomic_fence and m3cross_atomic_fence_reject.
@(test)
retained_intrinsics_fence_calls_use_hinted_orders :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "package p\nrun :: proc() {intrinsics.atomic_thread_fence(.Acquire); intrinsics.atomic_signal_fence(.Release); intrinsics.atomic_thread_fence(.Relaxed); intrinsics.atomic_signal_fence(.Consume)}\n"
		if wrapped {
			text = "package p\nrun :: proc() {(intrinsics.atomic_thread_fence)((.Acquire)); (intrinsics.atomic_signal_fence)((.Release)); (intrinsics.atomic_thread_fence)((.Relaxed)); (intrinsics.atomic_signal_fence)((.Consume))}\n"
		}
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, _ := semantic.create_artifact(context.allocator)
		defer semantic.destroy_artifact(&artifact)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
		description := default_check_description()
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None)
		testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics, {
			target_known = true, description = description, atomic_memory_order_known = true,
		}), semantic.Error.None)
		_, import_error := semantic.collect_retained_import(checker, file, intrinsics, "intrinsics", {1, 0, 1})
		if !testing.expect_value(t, import_error, semantic.Error.None) {return}
		messages: [2]diagnostic.Message
		buffer: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		count := 0
		for node, i in nodes {
			if node.kind != .Call_Expression {continue}
			input.node = syntax.Node_ID(i + 1)
			result, error := semantic.check_retained_expression(input, &report)
			testing.expectf(t, error == .None, "wrapped=%v call=%v: %v at %v", wrapped, count, error, report.first_kind)
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.No_Value)
			if count < 2 {
				expected := semantic.Retained_Intrinsic_Effect.Atomic_Thread_Fence
				if count == 1 {expected = .Atomic_Signal_Fence}
				testing.expect_value(t, result.intrinsic_effect, expected)
			} else {
				testing.expect_value(t, result.intrinsic_effect, semantic.Retained_Intrinsic_Effect.Unknown)
			}
			count += 1
		}
		testing.expect_value(t, count, 4)
		if testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].message, "Illegal memory ordering for 'atomic_thread_fence', got .Relaxed")
			testing.expect_value(t, messages[1].message, "Illegal memory ordering for 'atomic_signal_fence', got .Consume")
		}
	}
}
