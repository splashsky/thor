package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_bit_field_selector.
@(test)
retained_direct_bit_field_selectors_preserve_value_and_pointer_modes :: proc(t: ^testing.T) {
	text := "v.a p.b m.b v.missing &m.b"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 4, 5}, origin = 3}, {kind = .Dot, span = {1, 5, 6}, origin = 4},
		{kind = .Identifier, span = {1, 6, 7}, origin = 5},
		{kind = .Identifier, span = {1, 8, 9}, origin = 6}, {kind = .Dot, span = {1, 9, 10}, origin = 7},
		{kind = .Identifier, span = {1, 10, 11}, origin = 8},
		{kind = .Identifier, span = {1, 12, 13}, origin = 9}, {kind = .Dot, span = {1, 13, 14}, origin = 10},
		{kind = .Identifier, span = {1, 14, 21}, origin = 11}, {kind = .And, span = {1, 22, 23}, origin = 12},
		{kind = .Identifier, span = {1, 23, 24}, origin = 13}, {kind = .Dot, span = {1, 24, 25}, origin = 14},
		{kind = .Identifier, span = {1, 25, 26}, origin = 15}, {kind = .EOF, span = {1, 26, 26}, origin = 16},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 26}, tokens = {0, 17}},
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
		{kind = .Unary_Expression, parent = 1, span = {1, 22, 26}, tokens = {12, 16}},
		{kind = .Operator, parent = 18, span = {1, 22, 23}, tokens = {12, 13}},
		{kind = .Selector_Expression, parent = 18, span = {1, 23, 26}, tokens = {13, 16}},
		{kind = .Identifier_Expression, parent = 20, span = {1, 23, 24}, tokens = {13, 14}},
		{kind = .Operator, parent = 20, span = {1, 24, 25}, tokens = {14, 15}},
		{kind = .Name, parent = 20, span = {1, 25, 26}, tokens = {15, 16}},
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
	byte, _ := retained_typed_basic(artifact, .U8)
	backing, _ := retained_typed_basic(artifact, .U16)
	fields := [?]Retained_Bit_Field{{"a", byte, 3, {}}, {"b", byte, 5, {}}}
	bits, bits_error := retained_bit_field_type(artifact, backing, fields[:], description)
	if !testing.expect_value(t, bits_error, Error.None) {return}
	named, named_error := artifact_reserve_named(artifact)
	if !testing.expect_value(t, named_error, Error.None) {return}
	testing.expect_value(t, artifact_complete_named(artifact, named, bits), Error.None)
	alias, _ := artifact_alias(artifact, named)
	pointer, _ := artifact_pointer(artifact, alias)
	data := (^Retained_Checker_Data)(checker)
	for binding in ([?]struct {name: string, type: Type_ID, mode: Addressing_Mode}{
		{"v", named, .Value}, {"p", pointer, .Value}, {"m", alias, .Variable},
	}) {
		_, add_error := retained_universe_add(data, binding.name, .Variable, {mode = binding.mode, type = binding.type})
		testing.expect_value(t, add_error, Error.None)
	}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	for item in ([?]struct {node: syntax.Node_ID, mode: Addressing_Mode, name: string}{
		{2, .Value, "a"}, {6, .Variable, "b"}, {10, .Variable, "b"},
	}) {
		input.node = item.node
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, item.mode)
		testing.expect_value(t, value.type, byte)
		selected, lookup_error := retained_lookup_field(artifact, bits, item.name, description, context.allocator)
		testing.expect_value(t, lookup_error, Error.None)
		testing.expect_value(t, value.symbol, selected.field)
		testing.expect(t, selected.bit_width > 0)
		delete(selected.path, context.allocator)
		node, _ := syntax.node(tree, item.node)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{item.node, node.span})
	}
	input.node = 14
	_, missing_error := check_retained_expression(input, &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	input.node = 18
	_, address_error := check_retained_expression(input, &report)
	testing.expect_value(t, address_error, Error.Uncovered_Construct)
}
