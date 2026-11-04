package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: struct_pointer and m3expr_struct_missing_selector.
@(test)
retained_direct_struct_selectors_preserve_addressability :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "s.x p.x v.x s.missing p.missing", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [16]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 4, 5}, origin = 3}, {kind = .Dot, span = {1, 5, 6}, origin = 4},
		{kind = .Identifier, span = {1, 6, 7}, origin = 5},
		{kind = .Identifier, span = {1, 8, 9}, origin = 6}, {kind = .Dot, span = {1, 9, 10}, origin = 7},
		{kind = .Identifier, span = {1, 10, 11}, origin = 8},
		{kind = .Identifier, span = {1, 12, 13}, origin = 9}, {kind = .Dot, span = {1, 13, 14}, origin = 10},
		{kind = .Identifier, span = {1, 14, 21}, origin = 11},
		{kind = .Identifier, span = {1, 22, 23}, origin = 12}, {kind = .Dot, span = {1, 23, 24}, origin = 13},
		{kind = .Identifier, span = {1, 24, 31}, origin = 14},
		{kind = .EOF, span = {1, 31, 31}, origin = 15},
	}
	nodes := [21]syntax.Node{
		{kind = .File, span = {1, 0, 31}, tokens = {0, 16}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Selector_Expression, parent = 1, span = {1, 4, 7}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {4, 5}},
		{kind = .Name, parent = 6, span = {1, 6, 7}, tokens = {5, 6}},
		{kind = .Selector_Expression, parent = 1, span = {1, 8, 11}, tokens = {6, 9}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 8, 9}, tokens = {6, 7}},
		{kind = .Operator, parent = 10, span = {1, 9, 10}, tokens = {7, 8}},
		{kind = .Name, parent = 10, span = {1, 10, 11}, tokens = {8, 9}},
		{kind = .Selector_Expression, parent = 1, span = {1, 12, 21}, tokens = {9, 12}},
		{kind = .Identifier_Expression, parent = 14, span = {1, 12, 13}, tokens = {9, 10}},
		{kind = .Operator, parent = 14, span = {1, 13, 14}, tokens = {10, 11}},
		{kind = .Name, parent = 14, span = {1, 14, 21}, tokens = {11, 12}},
		{kind = .Selector_Expression, parent = 1, span = {1, 22, 31}, tokens = {12, 15}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 22, 23}, tokens = {12, 13}},
		{kind = .Operator, parent = 18, span = {1, 23, 24}, tokens = {13, 14}},
		{kind = .Name, parent = 18, span = {1, 24, 31}, tokens = {14, 15}},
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
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .I32)
	field, field_error := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
	if !testing.expect_value(t, field_error, Error.None) {return}
	struct_type, struct_error := retained_struct_type(artifact, members)
	if !testing.expect_value(t, struct_error, Error.None) {return}
	_, type_name_error := artifact_symbol(artifact, "S", scope, .Type_Name, struct_type, false, {})
	testing.expect_value(t, type_name_error, Error.None)
	pointer, pointer_error := artifact_pointer(artifact, struct_type)
	if !testing.expect_value(t, pointer_error, Error.None) {return}
	data := (^Retained_Checker_Data)(checker)
	_, s_error := retained_universe_add(data, "s", .Variable, {mode = .Variable, type = struct_type})
	_, p_error := retained_universe_add(data, "p", .Variable, {mode = .Value, type = pointer})
	_, v_error := retained_universe_add(data, "v", .Variable, {mode = .Value, type = struct_type})
	testing.expect_value(t, s_error, Error.None)
	testing.expect_value(t, p_error, Error.None)
	testing.expect_value(t, v_error, Error.None)
	_, outer_error := retained_universe_add(data, "missing", .Variable, {mode = .Variable, type = integer})
	testing.expect_value(t, outer_error, Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	for example in ([?]struct {node: syntax.Node_ID, mode: Addressing_Mode}{
		{2, .Variable}, {6, .Variable}, {10, .Value},
	}) {
		input.node = example.node
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.mode)
		testing.expect_value(t, value.type, integer)
		testing.expect_value(t, value.symbol, field)
	}
	input.node = 14
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	for example in ([?]struct {node: syntax.Node_ID, span: source.Span, message: string}{
		{14, source.Span{1, 12, 13}, "'s' of type 'S' has no field 'missing'"},
		{18, source.Span{1, 22, 23}, "'p' of type '^S' has no field 'missing'"},
	}) {
		input.node = example.node
		sink.message_count, sink.text_count = 0, 0
		value, missing_error := check_retained_expression(input, &report)
		testing.expect_value(t, missing_error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, sink.message_count, 1)
		if sink.message_count == 1 {
			testing.expect_value(t, messages[0].primary, example.span)
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, len(messages[0].notes), 0)
		}
	}
}
