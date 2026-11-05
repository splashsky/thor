package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_shift and m3runtime_shift_bounds.
@(test)
retained_runtime_integer_shifts_check_amounts :: proc(t: ^testing.T) {
	for example in ([?]struct {
		left, right: target.Basic_Kind,
		left_constant, left_untyped, right_constant, right_untyped, wasm: bool,
		hint: target.Basic_Kind,
		left_value, amount, message: string,
		error: Error,
	}{
		{left = .U8, right_constant = true, right_untyped = true, amount = "4"},
		{left = .U8, right = .Uint},
		{left = .U8, right = .Uint, left_constant = true},
		{left_untyped = true, left_constant = true, right = .Uint},
		{left_untyped = true, left_constant = true, right = .Uint, hint = .U8},
		{left_untyped = true, left_constant = true, right = .Uint, hint = .U8, left_value = "256", error = .Uncovered_Construct},
		{left_untyped = true, left_constant = true, right = .Uint, hint = .Bool, error = .Uncovered_Construct},
		{left = .U8, right = .Int, error = .Uncovered_Construct},
		{left = .U8, right_constant = true, right_untyped = true, amount = "-1", message = "Shift amount 'y' cannot be negative"},
		{left = .U8, right_constant = true, right_untyped = true, amount = "1025", message = "Shift amount 'y' must be <= 1024"},
		{left = .U128, right = .Uint, wasm = true, error = .Uncovered_Construct},
		{left = .U8, right = .U128, wasm = true, error = .Uncovered_Construct},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", "x>>y", context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Shift_Right, span = {1, 1, 3}, origin = 1},
			{kind = .Identifier, span = {1, 3, 4}, origin = 2},
			{kind = .EOF, span = {1, 4, 4}, origin = 3},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 3}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 3, 4}, tokens = {2, 3}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		scope, _ := artifact_scope(artifact, pkg, .Block)
		description := target.js_wasm32() if example.wasm else target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		left_type, _ := retained_typed_basic(artifact, example.left)
		if example.left_untyped {left_type, _ = retained_untyped_basic(artifact, .Integer)}
		right_type, _ := retained_typed_basic(artifact, example.right)
		if example.right_untyped {right_type, _ = retained_untyped_basic(artifact, .Integer)}
		data := (^Retained_Checker_Data)(checker)
		if example.left_constant {
			exact, _ := retained_store_exact(data, 0, exact_test_int(example.left_value if example.left_value != "" else "1"))
			_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = left_type, exact = exact})
		} else {
			x, _ := artifact_symbol(artifact, "x", scope, .Variable, left_type, false, {})
			if !testing.expect_value(t, retained_register_lexical_operand(checker, x, .Variable), Error.None) {return}
		}
		if example.right_constant {
			exact, _ := retained_store_exact(data, 0, exact_test_int(example.amount))
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = right_type, exact = exact})
		} else {
			y, _ := artifact_symbol(artifact, "y", scope, .Variable, right_type, false, {})
			if !testing.expect_value(t, retained_register_lexical_operand(checker, y, .Variable), Error.None) {return}
		}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		expected_type := left_type
		if example.hint != .Invalid {
			input.expected_type, _ = retained_typed_basic(artifact, example.hint)
			expected_type = input.expected_type
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, example.error) {continue}
		if error != .None {continue}
		if example.message != "" {
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, nodes[4].span)
			}
		} else {
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, expected_type)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}
