package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_load_explicit and m3builtin_atomic_load_explicit_order.
@(test)
retained_builtin_atomic_explicit_load_checks_order :: proc(t: ^testing.T) {
	for order in 0..<6 {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
		metadata := Retained_Intrinsics_Metadata{target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true}
		testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None)
		element, _ := retained_typed_basic(f.artifact, .I32)
		pointer, _ := artifact_pointer(f.artifact, element)
		_, order_type, _ := retained_intrinsics_atomic_memory_order(f.checker)
		digits: [32]u8
		exact, _ := retained_store_exact(data, 0, exact_test_int(render_u64(u64(order), digits[:])))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = order_type, exact = exact})
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, element)
			if order == 3 || order == 4 {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Illegal memory order .Release for 'atomic_load_explicit'" if order == 3 else "Illegal memory order .Acq_Rel for 'atomic_load_explicit'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
				}

				@(test)
				retained_atomic_order_span_preserves_wrapper :: proc(t: ^testing.T) {
					snapshot, source_error := source.create_snapshot(1, "input", "(.Release)", context.allocator)
					if !testing.expect_value(t, source_error, source.Error.None) {return}
					defer source.destroy_snapshot(&snapshot)
					tokens := [?]syntax.Token{
						{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
						{kind = .Identifier, span = {1, 2, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
						{kind = .EOF, span = {1, 10, 10}},
					}
					nodes := [?]syntax.Node{
						{kind = .File, span = {1, 0, 10}, tokens = {0, 5}},
						{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
						{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 1, 9}, tokens = {1, 3}},
						{kind = .Operator, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
						{kind = .Name, parent = 3, span = {1, 2, 9}, tokens = {2, 3}},
					}
					tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
					if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
					defer syntax.destroy_tree(&tree)
					bare, bare_error := retained_builtin_atomic_order_span(tree, 3)
					wrapped, wrapped_error := retained_builtin_atomic_order_span(tree, 2)
					testing.expect_value(t, bare_error, Error.None)
					testing.expect_value(t, wrapped_error, Error.None)
					testing.expect_value(t, bare, source.Span{1, 2, 9})
					testing.expect_value(t, wrapped, source.Span{1, 0, 10})
				}
			} else {
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Load)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
