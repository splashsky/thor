package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_struct_partial_keyed.
@(test)
retained_struct_composite_checks_partial_keyed_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, all_or_none, constant, unknown, mismatch: bool}{
		{}, {wrapped = true}, {all_or_none = true}, {constant = true},
		{unknown = true}, {mismatch = true},
	}) {
		text := "{x=a}"
		if example.wrapped {text = "{x=(a)}"}
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		tokens := [8]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}},
			{kind = .Assign, span = {1, 2, 3}},
			{kind = .Identifier, span = {1, 3, 4}},
			{kind = .Close_Brace, span = {1, 4, 5}},
			{kind = .EOF, span = {1, 5, 5}},
			{}, {},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_Value, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{},
		}
		token_count, node_count := 6, 7
		if example.wrapped {
			tokens[3] = {kind = .Open_Paren, span = {1, 3, 4}}
			tokens[4] = {kind = .Identifier, span = {1, 4, 5}}
			tokens[5] = {kind = .Close_Paren, span = {1, 5, 6}}
			tokens[6] = {kind = .Close_Brace, span = {1, 6, 7}}
			tokens[7] = {kind = .EOF, span = {1, 7, 7}}
			nodes[0].span.end, nodes[0].tokens.end = 7, 8
			nodes[1].span.end, nodes[1].tokens.end = 7, 7
			nodes[2].span.end, nodes[2].tokens.end = 7, 7
			nodes[3].span.end, nodes[3].tokens.end = 6, 6
			nodes[6] = {kind = .Parenthesized_Expression, parent = 4, span = {1, 3, 6}, tokens = {3, 6}}
			nodes[7] = {kind = .Identifier_Expression, parent = 7, span = {1, 4, 5}, tokens = {4, 5}}
			token_count, node_count = 8, 8
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		_ = retained_initialize_universe(checker, universe, description, {})
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		field_name := "x"
		if example.unknown {field_name = "z"}
		_, _ = artifact_symbol(artifact, field_name, members, .Variable, integer, false, {})
		_, _ = artifact_symbol(artifact, "y", members, .Variable, integer, false, {})
		record, _ := retained_struct_type(artifact, members, all_or_none = example.all_or_none)
		data := (^Retained_Checker_Data)(checker)
		value := Retained_Operand{mode = .Variable, type = integer}
		if example.constant {
			value.mode = .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		if example.mismatch {value.type = boolean}
		_, _ = retained_universe_add(data, "a", .Variable, value)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = record,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.all_or_none || example.constant || example.unknown || example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, record)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
