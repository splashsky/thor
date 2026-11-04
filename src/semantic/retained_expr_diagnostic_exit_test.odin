package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_optional_exit_spelling.
@(test)
retained_diagnostic_text_renders_optional_exits :: proc(t: ^testing.T) {
	for example in ([?]struct {text, expected, word: string, branch, continuation, labeled: bool}{
		{"f()  or_return", "f() or_return", "or_return", false, false, false},
		{"f()  or_break", "f() or_break", "or_break", true, false, false},
		{"f()  or_continue outer", "f() or_continue outer", "or_continue", true, true, true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		op_end := u64(5 + len(example.word))
		end := u64(len(example.text))
		tokens := [6]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .Kw_Or_Return, span = {1, 5, op_end}, origin = 3},
			{}, {},
		}
		if example.branch {tokens[3].kind = .Kw_Or_Continue if example.continuation else .Kw_Or_Break}
		token_count := 5
		if example.labeled {
			tokens[4] = {kind = .Identifier, span = {1, op_end + 1, end}, origin = 4}
			token_count += 1
		}
		tokens[token_count - 1] = {kind = .EOF, span = {1, end, end}, origin = type_of(tokens[0].origin)(token_count - 1)}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count)}},
			{kind = .Or_Return_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}},
			{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
			{kind = .Operator, parent = 2, span = {1, 5, op_end}, tokens = {3, 4}},
			{},
		}
		if example.branch {nodes[1].kind = .Or_Branch_Expression}
		node_count := 6
		if example.labeled {
			nodes[6] = {kind = .Name, parent = 2, span = {1, op_end + 1, end}, tokens = {4, 5}}
			node_count += 1
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		output: [48]u8
		rendered, error := retained_expression_diagnostic_text({tree = tree, snapshot = snapshot}, 2, output[:])
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, rendered, example.expected)
	}
}
