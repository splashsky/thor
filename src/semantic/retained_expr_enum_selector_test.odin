package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3expr_enum_selectors, m3expr_enum_missing_selector and m3expr_type_missing_selector.
@(test)
retained_explicit_enum_selector_preserves_named_type :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "E.A E.missing T.x (E).missing S.x", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [18]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 4, 5}, origin = 3}, {kind = .Dot, span = {1, 5, 6}, origin = 4},
		{kind = .Identifier, span = {1, 6, 13}, origin = 5},
		{kind = .Identifier, span = {1, 14, 15}, origin = 6}, {kind = .Dot, span = {1, 15, 16}, origin = 7},
		{kind = .Identifier, span = {1, 16, 17}, origin = 8},
		{kind = .Open_Paren, span = {1, 18, 19}, origin = 9},
		{kind = .Identifier, span = {1, 19, 20}, origin = 10},
		{kind = .Close_Paren, span = {1, 20, 21}, origin = 11},
		{kind = .Dot, span = {1, 21, 22}, origin = 12},
		{kind = .Identifier, span = {1, 22, 29}, origin = 13},
		{kind = .Identifier, span = {1, 30, 31}, origin = 14},
		{kind = .Dot, span = {1, 31, 32}, origin = 15},
		{kind = .Identifier, span = {1, 32, 33}, origin = 16},
		{kind = .EOF, span = {1, 33, 33}, origin = 17},
	}
	nodes := [22]syntax.Node{
		{kind = .File, span = {1, 0, 33}, tokens = {0, 18}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Selector_Expression, parent = 1, span = {1, 4, 13}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {4, 5}},
		{kind = .Name, parent = 6, span = {1, 6, 13}, tokens = {5, 6}},
		{kind = .Selector_Expression, parent = 1, span = {1, 14, 17}, tokens = {6, 9}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 14, 15}, tokens = {6, 7}},
		{kind = .Operator, parent = 10, span = {1, 15, 16}, tokens = {7, 8}},
		{kind = .Name, parent = 10, span = {1, 16, 17}, tokens = {8, 9}},
		{kind = .Selector_Expression, parent = 1, span = {1, 18, 29}, tokens = {9, 14}},
		{kind = .Parenthesized_Expression, parent = 14, span = {1, 18, 21}, tokens = {9, 12}},
		{kind = .Identifier_Expression, parent = 15, span = {1, 19, 20}, tokens = {10, 11}},
		{kind = .Operator, parent = 14, span = {1, 21, 22}, tokens = {12, 13}},
		{kind = .Name, parent = 14, span = {1, 22, 29}, tokens = {13, 14}},
		{kind = .Selector_Expression, parent = 1, span = {1, 30, 33}, tokens = {14, 17}},
		{kind = .Identifier_Expression, parent = 19, span = {1, 30, 31}, tokens = {14, 15}},
		{kind = .Operator, parent = 19, span = {1, 31, 32}, tokens = {15, 16}},
		{kind = .Name, parent = 19, span = {1, 32, 33}, tokens = {16, 17}},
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
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .Int)
	enum_type, enum_error := retained_enum_type(artifact, members, integer, description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	named, named_error := artifact_distinct(artifact, enum_type)
	if !testing.expect_value(t, named_error, Error.None) {return}
	buffer: [32]u8
	exact_value, _ := exact_rune(42, buffer[:])
	field, member_error := retained_enum_add(artifact, enum_type, named, "A", exact_value, false, {}, description, context.allocator)
	if !testing.expect_value(t, member_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	data := (^Retained_Checker_Data)(checker)
	_, enum_binding_error := retained_universe_add(data, "E", .Type_Name, {mode = .Type, type = named})
	_, basic_binding_error := retained_universe_add(data, "T", .Type_Name, {mode = .Type, type = integer})
	struct_members, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "x", struct_members, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, struct_members)
	_, struct_binding_error := retained_universe_add(data, "S", .Type_Name, {mode = .Type, type = record})
	testing.expect_value(t, enum_binding_error, Error.None)
	testing.expect_value(t, basic_binding_error, Error.None)
	testing.expect_value(t, struct_binding_error, Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect_value(t, value.type, named)
	testing.expect_value(t, value.symbol, field)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 3}})
	formatted, format_error := retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, formatted, "42")
	for id in ([?]syntax.Node_ID{6, 10}) {
		input.node = id
		_, failure := check_retained_expression(input, &report)
		testing.expect_value(t, failure, Error.Uncovered_Construct)
	}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.node, input.diagnostics = 6, &sink
	missing, missing_error := check_retained_expression(input, &report)
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
		testing.expect_value(t, messages[0].message, "Type 'E' has no field 'missing'")
	}
	sink.message_count, sink.text_count = 0, 0
	input.node = 14
	wrapped, wrapped_error := check_retained_expression(input, &report)
	testing.expect_value(t, wrapped_error, Error.None)
	testing.expect_value(t, wrapped.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].primary, source.Span{1, 18, 21})
		testing.expect_value(t, messages[0].message, "Type '(E)' has no field 'missing'")
	}
	sink.message_count, sink.text_count = 0, 0
	input.node = 10
	non_enum, non_enum_error := check_retained_expression(input, &report)
	testing.expect_value(t, non_enum_error, Error.None)
	testing.expect_value(t, non_enum.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].primary, source.Span{1, 14, 15})
		testing.expect_value(t, messages[0].message, "Type 'T' has no field 'x'")
	}
	sink.message_count, sink.text_count = 0, 0
	input.node = 19
	record_value, record_error := check_retained_expression(input, &report)
	testing.expect_value(t, record_error, Error.None)
	testing.expect_value(t, record_value.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].primary, source.Span{1, 30, 31})
		testing.expect_value(t, messages[0].message, "Type 'S' has no field 'x'")
	}
}
