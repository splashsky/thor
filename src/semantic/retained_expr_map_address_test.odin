package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_map_address_optional.
@(test)
retained_optional_map_address :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "(&(m[k])) or_else nil" if wrapped else "&m[k] or_else nil"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [?]syntax.Token{
			{kind = .And, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Open_Bracket, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Close_Bracket, span = {1, 4, 5}}, {kind = .Kw_Or_Else, span = {1, 6, 13}},
			{kind = .Identifier, span = {1, 14, 17}}, {kind = .EOF, span = {1, 17, 17}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 17}, tokens = {0, 8}},
			{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 17}, tokens = {0, 7}},
			{kind = .Unary_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Index_Expression, parent = 3, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Subscript, parent = 5, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Operator, parent = 2, span = {1, 6, 13}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 14, 17}, tokens = {6, 7}},
		}
		wrapped_tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .And, span = {1, 1, 2}},
			{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Open_Bracket, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .Close_Bracket, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
			{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Kw_Or_Else, span = {1, 10, 17}},
			{kind = .Identifier, span = {1, 18, 21}}, {kind = .EOF, span = {1, 21, 21}},
		}
		wrapped_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 21}, tokens = {0, 12}},
			{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 21}, tokens = {0, 11}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 9}, tokens = {0, 9}},
			{kind = .Unary_Expression, parent = 3, span = {1, 1, 8}, tokens = {1, 8}},
			{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 8}, tokens = {2, 8}},
			{kind = .Index_Expression, parent = 6, span = {1, 3, 7}, tokens = {3, 7}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Subscript, parent = 7, span = {1, 4, 7}, tokens = {4, 7}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Operator, parent = 2, span = {1, 10, 17}, tokens = {9, 10}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 18, 21}, tokens = {10, 11}},
		}
		tree, tree_error := syntax.create_tree(snapshot, wrapped_tokens[:] if wrapped else tokens[:],
		                                      wrapped_nodes[:] if wrapped else nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		map_type, _ := artifact_map(artifact, integer, integer)
		data := (^Retained_Checker_Data)(checker)
		_, map_error := retained_universe_add(data, "m", .Variable, {mode = .Variable, type = map_type})
		_, key_error := retained_universe_add(data, "k", .Variable, {mode = .Value, type = integer})
		testing.expect_value(t, map_error, Error.None)
		testing.expect_value(t, key_error, Error.None)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		child, child_error := check_retained_expression(input, &report)
		testing.expect_value(t, child_error, Error.None)
		testing.expect_value(t, child.mode, Addressing_Mode.Optional_Ok_Pointer)
		pointer, pointer_error := type_info(artifact, child.type)
		testing.expect_value(t, pointer_error, Error.None)
		testing.expect_value(t, pointer.kind, Type_Kind.Pointer)
		testing.expect_value(t, pointer.elem_a, integer)
		success, failure, split_error := retained_optional_split(checker, tree, child)
		testing.expect_value(t, split_error, Error.None)
		testing.expect_value(t, success, child.type)
		status, status_error := retained_basic_info(artifact, failure)
		testing.expect_value(t, status_error, Error.None)
		testing.expect_value(t, status.typed, target.Basic_Kind.Bool)
		input.node = 2
		result, result_error := check_retained_expression(input, &report)
		testing.expect_value(t, result_error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		equal, equal_error := types_equal(artifact, result.type, child.type)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
