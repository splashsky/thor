package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3runtime_required_selector and m3runtime_required_selector_wrapped.
@(test)
retained_required_call_is_consumed_by_selector :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "(f()).x" if wrapped else "f().x"
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		defer source.destroy_snapshot(&snapshot)
		bare_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Dot, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
		}
		bare_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Selector_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
			{kind = .Operator, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Name, parent = 2, span = {1, 4, 5}, tokens = {4, 5}},
		}
		wrapped_tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Dot, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .EOF, span = {1, 7, 7}},
		}
		wrapped_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 7}, tokens = {0, 8}},
			{kind = .Selector_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 7}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Call_Expression, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
			{kind = .Operator, parent = 2, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Name, parent = 2, span = {1, 6, 7}, tokens = {6, 7}},
		}
		tree, error := syntax.create_tree(snapshot, wrapped_tokens[:] if wrapped else bare_tokens[:],
		                                  wrapped_nodes[:] if wrapped else bare_nodes[:], context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{tree = tree, node = 4 if wrapped else 3}
		consumed, consumed_error := retained_required_call_consumed(input)
		testing.expect_value(t, consumed_error, Error.None)
		testing.expect(t, consumed)
	}
}
