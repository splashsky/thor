package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_target_feature_argument and its wrapped variant.
@(test)
retained_builtin_target_feature_rejects_nonconstant_or_nonstring :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, mode: Addressing_Mode, wrapped: bool}{
		{.String, .Variable, false}, {.Int, .Variable, false}, {.Int, .Constant, false},
		{.Int, .Type, false}, {.Int, .Variable, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		if example.wrapped {
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			snapshot, snapshot_error := source.create_snapshot(1, "input", "L((x))", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {retained_builtin_test_destroy(&f); return}
			f.snapshot = snapshot
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
				{kind = .Open_Paren, span = {1, 2, 3}, origin = 2}, {kind = .Identifier, span = {1, 3, 4}, origin = 3},
				{kind = .Close_Paren, span = {1, 4, 5}, origin = 4}, {kind = .Close_Paren, span = {1, 5, 6}, origin = 5},
				{kind = .EOF, span = {1, 6, 6}, origin = 6},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
				{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
			f.tree = tree
		}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.kind)
		operand := Retained_Operand{mode = example.mode, type = type}
		kind := Symbol_Kind.Variable
		if example.mode == .Type {kind = .Type_Name}
		if example.mode == .Constant {
			kind = .Constant
			operand.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		_, _ = retained_universe_add(data, "x", kind, operand)
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.target_features_proven, input.diagnostics = true, &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, true)
			}
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a constant string or procedure type for 'has_target_feature'")
				testing.expect_value(t, messages[0].primary.start, u64(2))
				testing.expect_value(t, messages[0].primary.end, u64(5 if example.wrapped else 3))
			}
			input.diagnostics = nil
			_, no_sink := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
			testing.expect_value(t, no_sink, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
