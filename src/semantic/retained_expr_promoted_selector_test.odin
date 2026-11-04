package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_retained_struct_using and m3expr_promoted_missing_selector.
@(test)
retained_promoted_selectors_preserve_addressability :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "v.x r.x p.x a.g q.x v.w v.embd", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [22]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 4, 5}, origin = 3}, {kind = .Dot, span = {1, 5, 6}, origin = 4},
		{kind = .Identifier, span = {1, 6, 7}, origin = 5},
		{kind = .Identifier, span = {1, 8, 9}, origin = 6}, {kind = .Dot, span = {1, 9, 10}, origin = 7},
		{kind = .Identifier, span = {1, 10, 11}, origin = 8},
		{kind = .Identifier, span = {1, 12, 13}, origin = 9}, {kind = .Dot, span = {1, 13, 14}, origin = 10},
		{kind = .Identifier, span = {1, 14, 15}, origin = 11},
		{kind = .Identifier, span = {1, 16, 17}, origin = 12}, {kind = .Dot, span = {1, 17, 18}, origin = 13},
		{kind = .Identifier, span = {1, 18, 19}, origin = 14},
		{kind = .Identifier, span = {1, 20, 21}, origin = 15}, {kind = .Dot, span = {1, 21, 22}, origin = 16},
		{kind = .Identifier, span = {1, 22, 23}, origin = 17},
		{kind = .Identifier, span = {1, 24, 25}, origin = 18}, {kind = .Dot, span = {1, 25, 26}, origin = 19},
		{kind = .Identifier, span = {1, 26, 30}, origin = 20},
		{kind = .EOF, span = {1, 30, 30}, origin = 21},
	}
	nodes := [29]syntax.Node{
		{kind = .File, span = {1, 0, 30}, tokens = {0, 22}},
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
		{kind = .Selector_Expression, parent = 1, span = {1, 12, 15}, tokens = {9, 12}},
		{kind = .Identifier_Expression, parent = 14, span = {1, 12, 13}, tokens = {9, 10}},
		{kind = .Operator, parent = 14, span = {1, 13, 14}, tokens = {10, 11}},
		{kind = .Name, parent = 14, span = {1, 14, 15}, tokens = {11, 12}},
		{kind = .Selector_Expression, parent = 1, span = {1, 16, 19}, tokens = {12, 15}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 16, 17}, tokens = {12, 13}},
		{kind = .Operator, parent = 18, span = {1, 17, 18}, tokens = {13, 14}},
		{kind = .Name, parent = 18, span = {1, 18, 19}, tokens = {14, 15}},
		{kind = .Selector_Expression, parent = 1, span = {1, 20, 23}, tokens = {15, 18}},
		{kind = .Identifier_Expression, parent = 22, span = {1, 20, 21}, tokens = {15, 16}},
		{kind = .Operator, parent = 22, span = {1, 21, 22}, tokens = {16, 17}},
		{kind = .Name, parent = 22, span = {1, 22, 23}, tokens = {17, 18}},
		{kind = .Selector_Expression, parent = 1, span = {1, 24, 30}, tokens = {18, 21}},
		{kind = .Identifier_Expression, parent = 26, span = {1, 24, 25}, tokens = {18, 19}},
		{kind = .Operator, parent = 26, span = {1, 25, 26}, tokens = {19, 20}},
		{kind = .Name, parent = 26, span = {1, 26, 30}, tokens = {20, 21}},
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
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .U32)
	element, _ := retained_typed_basic(artifact, .U16)
	inner_scope, _ := artifact_scope(artifact, 0, .Block)
	field, _ := artifact_symbol(artifact, "x", inner_scope, .Variable, integer, false, {})
	inner, _ := retained_struct_type(artifact, inner_scope)
	pointer, _ := artifact_pointer(artifact, inner)
	array, _ := artifact_array(artifact, element, 4)
	types: [4]Type_ID
	for item, i in ([?]struct {carrier: Type_ID, private: bool}{
		{inner, false}, {pointer, false}, {array, false}, {inner, true},
	}) {
		members, _ := artifact_scope(artifact, 0, .Block)
		carrier, _ := artifact_symbol(artifact, "embed", members, .Variable, item.carrier, item.private, {})
		testing.expect_value(t, retained_struct_add_using(artifact, members, carrier, {}), Error.None)
		testing.expect_value(t, retained_struct_using_names(artifact, members, context.allocator), Error.None)
		types[i], _ = retained_struct_type(artifact, members)
	}
	_, type_name_error := artifact_symbol(artifact, "Outer", scope, .Type_Name, types[0], false, {})
	testing.expect_value(t, type_name_error, Error.None)
	data := (^Retained_Checker_Data)(checker)
	for binding in ([?]struct {name: string, type: Type_ID, mode: Addressing_Mode}{
		{"v", types[0], .Variable}, {"r", types[0], .Value}, {"p", types[1], .Value},
		{"a", types[2], .Variable}, {"q", types[3], .Variable},
	}) {
		_, error := retained_universe_add(data, binding.name, .Variable, {mode = binding.mode, type = binding.type})
		testing.expect_value(t, error, Error.None)
	}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	for item in ([?]struct {node: syntax.Node_ID, mode: Addressing_Mode, type: Type_ID, symbol: Symbol_ID}{
		{2, .Variable, integer, field}, {6, .Value, integer, field},
		{10, .Variable, integer, field}, {14, .Variable, element, 0},
	}) {
		input.node = item.node
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, item.mode)
		testing.expect_value(t, value.type, item.type)
		if item.symbol != 0 {testing.expect_value(t, value.symbol, item.symbol)}
	}
	input.node = 18
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	notes: [2]string
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	input.node, input.diagnostics = 22, &sink
	_, missing_error := check_retained_expression(input, &report)
	testing.expect_value(t, missing_error, Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 20, 21})
		testing.expect_value(t, messages[0].message, "'v' of type 'Outer' has no field 'w'")
		testing.expect_value(t, len(messages[0].notes), 0)
	}
	input.node = 26
	sink.message_count, sink.text_count, sink.note_count = 0, 0, 0
	_, suggested_error := check_retained_expression(input, &report)
	testing.expect_value(t, suggested_error, Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 24, 25})
		testing.expect_value(t, messages[0].message, "'v' of type 'Outer' has no field 'embd'")
		if testing.expect_value(t, len(messages[0].notes), 2) {
			testing.expect_value(t, messages[0].notes[1], "\t\tembed")
		}
	}
}
