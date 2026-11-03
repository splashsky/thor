package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: or_else_pair_implicit_enum_clean and indexed_nil_bound_implicit_arg_reject.
@(test)
retained_implicit_enum_selector_uses_hint :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", ". A", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [3]syntax.Token{
		{kind = .Dot, span = {1, 0, 1}},
		{kind = .Identifier, span = {1, 2, 3}, origin = 1},
		{kind = .EOF, span = {1, 3, 3}, origin = 2},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Implicit_Selector_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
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
	members, _ := artifact_scope(artifact, scope, .Block)
	description := target.windows_amd64()
	base, _ := retained_typed_basic(artifact, .Int)
	enum_type, enum_error := retained_enum_type(artifact, members, base, description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	buffer: [32]u8
	exact_value, value_error := exact_rune(42, buffer[:])
	if !testing.expect_value(t, value_error, Error.None) {return}
	symbol, member_error := retained_enum_add(artifact, enum_type, 0, "A", exact_value, false, {}, description, context.allocator)
	if !testing.expect_value(t, member_error, Error.None) {return}
	if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		expected_type = enum_type,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect_value(t, value.type, enum_type)
	testing.expect_value(t, value.symbol, symbol)
	formatted, format_error := retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, formatted, "42")
	input.expected_type = 0
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Cannot determine type for implicit selector expression '.A'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
	}
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
