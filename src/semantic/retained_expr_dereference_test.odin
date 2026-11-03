package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: indexed_nil_bound_deref_runtime_clean, group_deref_typename, nil_deref_operand_paren_reject.
@(test)
retained_dereference_pointer_and_type :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "p^ int^ nil^", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [7]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .Pointer, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 3, 6}, origin = 2},
		{kind = .Pointer, span = {1, 6, 7}, origin = 3},
		{kind = .Identifier, span = {1, 8, 11}, origin = 4},
		{kind = .Pointer, span = {1, 11, 12}, origin = 5},
		{kind = .EOF, span = {1, 12, 12}, origin = 6},
	}
	nodes := [10]syntax.Node{
		{kind = .File, span = {1, 0, 12}, tokens = {0, 7}},
		{kind = .Dereference_Expression, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Dereference_Expression, parent = 1, span = {1, 3, 7}, tokens = {2, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Dereference_Expression, parent = 1, span = {1, 8, 12}, tokens = {4, 6}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 8, 11}, tokens = {4, 5}},
		{kind = .Operator, parent = 8, span = {1, 11, 12}, tokens = {5, 6}},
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
	int_type, int_error := retained_typed_basic(artifact, .Int)
	if !testing.expect_value(t, int_error, Error.None) {return}
	pointer_type, pointer_error := artifact_pointer(artifact, int_type)
	if !testing.expect_value(t, pointer_error, Error.None) {return}
	_, binding_error := retained_universe_add((^Retained_Checker_Data)(checker), "p", .Variable, {mode = .Value, type = pointer_type})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	messages: [2]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Variable)
	testing.expect_value(t, value.type, int_type)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 2}})
	input.node = 5
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Cannot dereference 'int' because it is a type")
		testing.expect_value(t, messages[0].primary, source.Span{1, 3, 6})
	}
	input.node = 8
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[1].message, "Cannot dereference 'nil' of type 'untyped nil'")
		testing.expect_value(t, messages[1].primary, source.Span{1, 8, 11})
	}
	input.node = 5
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
