package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: for_range_clean, switch_ranges_values and m3expr_invalid_range.
@(test)
retained_range_checks_endpoints_and_operator :: proc(t: ^testing.T) {
	for example in ([?]struct {
		half, untyped_left, untyped_right, runtime_left, boolean, mismatch, equal, constants, covered: bool,
		enum_case, float_case, missing_left, invalid_bounds, reverse: bool,
	}{
		{half = true, untyped_left = true, untyped_right = true, constants = true, covered = true},
		{untyped_left = true, untyped_right = true, equal = true, constants = true, covered = true},
		{half = true, untyped_left = true, untyped_right = true, equal = true, constants = true, invalid_bounds = true},
		{untyped_left = true, untyped_right = true, reverse = true, constants = true, invalid_bounds = true},
		{half = true, untyped_left = true, constants = true, covered = true},
		{half = true, untyped_right = true, constants = true, covered = true},
		{half = true, runtime_left = true, covered = true},
		{half = true, runtime_left = true, constants = true},
		{half = true, boolean = true},
		{half = true, mismatch = true},
		{half = true, untyped_left = true, runtime_left = true},
		{half = true, missing_left = true},
		{half = true, enum_case = true, constants = true, covered = true},
		{half = true, enum_case = true, runtime_left = true, covered = true},
		{half = true, float_case = true, untyped_left = true, untyped_right = true, constants = true, covered = true},
	}) {
		text := "a..<b" if example.half else "a..=b"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [4]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Range_Half if example.half else .Range_Full, span = {1, 1, 4}, origin = 1},
			{kind = .Identifier, span = {1, 4, 5}, origin = 2},
			{kind = .EOF, span = {1, 5, 5}, origin = 3},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 4}},
			{kind = .Range_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 4}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 4, 5}, tokens = {2, 3}},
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
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		untyped, _ := retained_untyped_basic(artifact, .Integer)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		floating, _ := retained_typed_basic(artifact, .F64)
		data := (^Retained_Checker_Data)(checker)
		expected_type := integer
		first_value := exact_test_int("1")
		last_value := exact_test_int("1" if example.equal else "3")
		if example.reverse {first_value, last_value = last_value, first_value}
		if example.float_case {
			expected_type = floating
			untyped, _ = retained_untyped_basic(artifact, .Float)
			first_value = Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "1/2"}, {}, {}, {}}}
			last_value = Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "3/2"}, {}, {}, {}}}
		}
		if example.enum_case {
			members, _ := artifact_scope(artifact, scope, .Block)
			enum_type, enum_error := retained_enum_type(artifact, members, integer, description)
			if !testing.expect_value(t, enum_error, Error.None) {return}
			expected_type, enum_error = artifact_distinct(artifact, enum_type)
			if !testing.expect_value(t, enum_error, Error.None) {return}
			_, a_error := retained_enum_add(artifact, enum_type, expected_type, "First", first_value, false, {}, description, context.allocator)
			_, b_error := retained_enum_add(artifact, enum_type, expected_type, "Last", last_value, false, {}, description, context.allocator)
			if !testing.expect_value(t, a_error, Error.None) ||
			   !testing.expect_value(t, b_error, Error.None) ||
			   !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		}
		first, first_error := retained_store_exact(data, 0, first_value)
		last, last_error := retained_store_exact(data, 0, last_value)
		if !testing.expect_value(t, first_error, Error.None) ||
		   !testing.expect_value(t, last_error, Error.None) {return}
		lower := Retained_Operand{mode = .Constant, type = untyped if example.untyped_left else expected_type, exact = first}
		upper := Retained_Operand{mode = .Constant, type = untyped if example.untyped_right else expected_type, exact = last}
		if example.runtime_left {lower.mode, lower.exact = .Variable, 0}
		if example.boolean {lower.type, upper.type = boolean, boolean}
		if example.mismatch {upper.type = floating}
		lower_binding := Error.None
		if !example.missing_left {
			_, lower_binding = retained_universe_add(data, "a", .Variable if example.runtime_left else .Constant, lower)
		}
		_, upper_binding := retained_universe_add(data, "b", .Constant, upper)
		if !testing.expect_value(t, lower_binding, Error.None) ||
		   !testing.expect_value(t, upper_binding, Error.None) {return}
		messages: [1]diagnostic.Message
		text_buffer: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		result, error := retained_check_range(input, &report, true, example.constants)
		if example.invalid_bounds || example.runtime_left && example.constants {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.lower.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, result.upper.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary, source.Span{1, 1, 1})
				message := "Invalid interval range" if example.invalid_bounds else "Interval expressions must be constant"
				testing.expect_value(t, messages[0].message, message)
			}
			input.diagnostics = nil
			_, missing_sink := retained_check_range(input, &report, true, example.constants)
			testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
			sink.message_count, sink.text_count, sink.messages = 0, 0, messages[:0]
			input.diagnostics = &sink
			_, exhausted := retained_check_range(input, &report, true, example.constants)
			testing.expect_value(t, exhausted, Error.Exhausted)
			continue
		}
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			if example.missing_left {
				testing.expect_value(t, report.node_total, u64(1))
				testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], nodes[2].span)
			}
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.half_open, example.half)
		lower_equal, lower_type_error := types_equal(artifact, result.lower.type, expected_type)
		upper_equal, upper_type_error := types_equal(artifact, result.upper.type, expected_type)
		testing.expect_value(t, lower_type_error, Error.None)
		testing.expect_value(t, upper_type_error, Error.None)
		testing.expect(t, lower_equal && upper_equal)
		testing.expect_value(t, result.lower.provenance, syntax.Node_Ref{3, nodes[2].span})
		testing.expect_value(t, result.upper.provenance, syntax.Node_Ref{5, nodes[4].span})
		testing.expect_value(t, result.lower.mode, Addressing_Mode.Variable if example.runtime_left else .Constant)
		other, other_error := retained_check_range(input, &report, false, example.constants)
		testing.expect_value(t, other_error, Error.None)
		other_lower_equal, other_lower_error := types_equal(artifact, other.lower.type, expected_type)
		other_upper_equal, other_upper_error := types_equal(artifact, other.upper.type, expected_type)
		testing.expect_value(t, other_lower_error, Error.None)
		testing.expect_value(t, other_upper_error, Error.None)
		testing.expect(t, other_lower_equal && other_upper_equal)
		testing.expect_value(t, other.half_open, example.half)
		_, expression_error := check_retained_expression(input, &report)
		testing.expect_value(t, expression_error, Error.Uncovered_Construct)
	}
}
