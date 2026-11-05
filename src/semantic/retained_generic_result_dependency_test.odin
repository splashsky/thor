package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3fmt_generic_dependent_result and m3fmt_generic_dependent_binary.
@(test)
retained_generic_result_dependency_matches_reference_traversal :: proc(t: ^testing.T) {
	for binary in ([?]bool{false, true}) {
		text := "C(T+1)" if binary else "C(T{})"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		composite_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Open_Brace, span = {1, 3, 4}},
			{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}
		composite_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Composite_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Element_List, parent = 5, span = {1, 3, 5}, tokens = {3, 5}},
		}
		binary_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Add, span = {1, 3, 4}},
			{kind = .Integer, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}
		binary_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Binary_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
		}
		tokens := binary_tokens[:] if binary else composite_tokens[:]
		nodes := binary_nodes[:] if binary else composite_nodes[:]
		tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		header := Retained_Generic_Header{}
		defer delete(header.names)
		append(&header.names, Retained_Generic_Header_Name{name = "T", polymorphic_type = true})
		input := Retained_Check_Input{tree = tree, snapshot = snapshot}
		dependent, dependency_error := retained_generic_result_dependency(input, 2, &header)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependent, !binary)
		header.names[0].polymorphic_type = false
		dependent, dependency_error = retained_generic_result_dependency(input, 2, &header)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependent, false)
	}
}
