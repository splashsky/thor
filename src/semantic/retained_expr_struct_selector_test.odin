package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: struct_pointer, m3expr_struct_missing_selector and m3expr_struct_selector_suggestion.
@(test)
retained_direct_struct_selectors_preserve_addressability :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "s.x p.x v.x s.missing p.missing s.aple p.aple s.z", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [25]syntax.Token{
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
		{kind = .Identifier, span = {1, 32, 33}, origin = 15}, {kind = .Dot, span = {1, 33, 34}, origin = 16},
		{kind = .Identifier, span = {1, 34, 38}, origin = 17},
		{kind = .Identifier, span = {1, 39, 40}, origin = 18}, {kind = .Dot, span = {1, 40, 41}, origin = 19},
		{kind = .Identifier, span = {1, 41, 45}, origin = 20},
		{kind = .Identifier, span = {1, 46, 47}, origin = 21}, {kind = .Dot, span = {1, 47, 48}, origin = 22},
		{kind = .Identifier, span = {1, 48, 49}, origin = 23},
		{kind = .EOF, span = {1, 49, 49}, origin = 24},
	}
	nodes := [33]syntax.Node{
		{kind = .File, span = {1, 0, 49}, tokens = {0, 25}},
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
		{kind = .Selector_Expression, parent = 1, span = {1, 32, 38}, tokens = {15, 18}},
		{kind = .Identifier_Expression, parent = 22, span = {1, 32, 33}, tokens = {15, 16}},
		{kind = .Operator, parent = 22, span = {1, 33, 34}, tokens = {16, 17}},
		{kind = .Name, parent = 22, span = {1, 34, 38}, tokens = {17, 18}},
		{kind = .Selector_Expression, parent = 1, span = {1, 39, 45}, tokens = {18, 21}},
		{kind = .Identifier_Expression, parent = 26, span = {1, 39, 40}, tokens = {18, 19}},
		{kind = .Operator, parent = 26, span = {1, 40, 41}, tokens = {19, 20}},
		{kind = .Name, parent = 26, span = {1, 41, 45}, tokens = {20, 21}},
		{kind = .Selector_Expression, parent = 1, span = {1, 46, 49}, tokens = {21, 24}},
		{kind = .Identifier_Expression, parent = 30, span = {1, 46, 47}, tokens = {21, 22}},
		{kind = .Operator, parent = 30, span = {1, 47, 48}, tokens = {22, 23}},
		{kind = .Name, parent = 30, span = {1, 48, 49}, tokens = {23, 24}},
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
	_, _ = artifact_symbol(artifact, "apple", members, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "y", members, .Variable, integer, false, {})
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
	procedure_scope, _ := artifact_scope(artifact, scope, .Procedure)
	local, _ := artifact_symbol(artifact, "local", procedure_scope, .Variable, struct_type, false, {})
	parameter, _ := artifact_symbol(artifact, "param", procedure_scope, .Variable, struct_type, false, {})
	global, _ := artifact_symbol(artifact, "global", scope, .Variable, struct_type, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local, .Variable), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, parameter, .Value), Error.None)
	input.scope, input.node = procedure_scope, 2
	for example in ([?]struct {symbol: Symbol_ID, mode: Addressing_Mode, writable: bool}{
		{local, .Variable, true},
		{parameter, .Value, false},
		{global, .Variable, false},
	}) {
		base := Retained_Operand{mode = example.mode, type = struct_type, symbol = example.symbol}
		value, error := retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.mode)
		testing.expect_value(t, value.writable_indirect, example.writable)
	}
	base := Retained_Operand{
		mode = .Value, type = struct_type, symbol = parameter,
		provenance = {3, nodes[2].span}, nonconstant_origin = 3,
	}
	selected, selected_error := retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	testing.expect_value(t, selected_error, Error.None)
	testing.expect_value(t, selected.nonconstant_origin, syntax.Node_ID(2))
	base.nonconstant_origin = 0
	selected, selected_error = retained_struct_selector_value(input, &report, nodes[1], 3, "x", base)
	testing.expect_value(t, selected_error, Error.None)
	testing.expect_value(t, selected.nonconstant_origin, syntax.Node_ID(0))
	input.scope = scope
	input.node = 14
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	text: [256]u8
	notes: [2]string
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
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
		input.node = 22
		sink.message_count, sink.text_count, sink.note_count = 0, 0, 0
		suggested, suggested_error := check_retained_expression(input, &report)
		testing.expect_value(t, suggested_error, Error.None)
		testing.expect_value(t, suggested.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, sink.message_count, 1)
		if sink.message_count == 1 {
			testing.expect_value(t, messages[0].primary, source.Span{1, 32, 33})
			testing.expect_value(t, messages[0].message, "'s' of type 'S' has no field 'aple'")
			if testing.expect_value(t, len(messages[0].notes), 2) {
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean?")
				testing.expect_value(t, messages[0].notes[1], "\t\tapple")
			}
		}
		input.node = 26
		sink.message_count, sink.text_count, sink.note_count = 0, 0, 0
		_, pointer_diagnostic_error := check_retained_expression(input, &report)
		testing.expect_value(t, pointer_diagnostic_error, Error.None)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'p' of type '^S' has no field 'aple'")
			testing.expect_value(t, len(messages[0].notes), 0)
		}
		input.node = 30
		sink.message_count, sink.text_count, sink.note_count = 0, 0, 0
		_, ambiguous_error := check_retained_expression(input, &report)
		testing.expect_value(t, ambiguous_error, Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
	}
}
