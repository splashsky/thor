package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_named_spread_call_spelling.
@(test)
retained_diagnostic_text_renders_named_and_spread_arguments :: proc(t: ^testing.T) {
	for spread in ([2]bool{false, true}) {
		text := "f(..x)" if spread else "f(y=2,x=1)"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		named_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2}, {kind = .Assign, span = {1, 3, 4}, origin = 3},
			{kind = .Integer, span = {1, 4, 5}, origin = 4}, {kind = .Comma, span = {1, 5, 6}, origin = 5},
			{kind = .Identifier, span = {1, 6, 7}, origin = 6}, {kind = .Assign, span = {1, 7, 8}, origin = 7},
			{kind = .Integer, span = {1, 8, 9}, origin = 8}, {kind = .Close_Paren, span = {1, 9, 10}, origin = 9},
			{kind = .EOF, span = {1, 10, 10}, origin = 10},
		}
		named_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 10}},
			{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Named_Argument, parent = 4, span = {1, 6, 9}, tokens = {6, 9}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Operator, parent = 9, span = {1, 7, 8}, tokens = {7, 8}},
			{kind = .Literal_Expression, parent = 9, span = {1, 8, 9}, tokens = {8, 9}},
		}
		spread_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Range, span = {1, 2, 4}, origin = 2}, {kind = .Identifier, span = {1, 4, 5}, origin = 3},
			{kind = .Close_Paren, span = {1, 5, 6}, origin = 4}, {kind = .EOF, span = {1, 6, 6}, origin = 5},
		}
		spread_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 5}},
			{kind = .Spread_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 4}},
			{kind = .Operator, parent = 5, span = {1, 2, 4}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {3, 4}},
		}
		tokens := named_tokens[:]
		nodes := named_nodes[:]
		if spread {tokens, nodes = spread_tokens[:], spread_nodes[:]}
		tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		output: [32]u8
		rendered, error := retained_expression_diagnostic_text({tree = tree, snapshot = snapshot}, 2, output[:])
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, rendered, "f(x)" if spread else "f(y = 2, x = 1)")
	}
}
