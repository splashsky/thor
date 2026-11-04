package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_default_constant.
@(test)
retained_parameter_default_records_checked_constants :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, runtime: bool}{
		{false, false}, {true, false}, {false, true},
	}) {
		wrapped := example.wrapped
		text := "proc(n:int=(1))" if wrapped else "proc(n:int=x)" if example.runtime else "proc(n:int=1)"
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		tokens := [11]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
			{kind = .Identifier, span = {1, 7, 10}}, {kind = .Assign, span = {1, 10, 11}},
			{kind = .Integer, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
			{kind = .EOF, span = {1, 13, 13}}, {}, {},
		}
		nodes := [12]syntax.Node{
			{kind = .File, span = {1, 0, 13}, tokens = {0, 9}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 8}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 13}, tokens = {1, 8}},
			{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 12}, tokens = {2, 7}},
			{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 7, 10}, tokens = {4, 5}},
			{kind = .Operator, parent = 5, span = {1, 10, 11}, tokens = {5, 6}},
			{kind = .Literal_Expression, parent = 5, span = {1, 11, 12}, tokens = {6, 7}}, {},
		}
		token_count, node_count := 9, 11
		if example.runtime {
			tokens[6].kind = .Identifier
			nodes[10].kind = .Identifier_Expression
		}
		if wrapped {
			tokens[6] = {kind = .Open_Paren, span = {1, 11, 12}}
			tokens[7] = {kind = .Integer, span = {1, 12, 13}}
			tokens[8] = {kind = .Close_Paren, span = {1, 13, 14}}
			tokens[9] = {kind = .Close_Paren, span = {1, 14, 15}}
			tokens[10] = {kind = .EOF, span = {1, 15, 15}}
			nodes[0].span.end, nodes[0].tokens.end = 15, 11
			nodes[1].span.end, nodes[1].tokens.end = 15, 10
			nodes[3].span.end, nodes[3].tokens.end = 15, 10
			nodes[4].span.end, nodes[4].tokens.end = 14, 9
			nodes[10] = {kind = .Parenthesized_Expression, parent = 5, span = {1, 11, 14}, tokens = {6, 9}}
			nodes[11] = {kind = .Literal_Expression, parent = 11, span = {1, 12, 13}, tokens = {7, 8}}
			token_count, node_count = 11, 12
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = retained_universe_add((^Retained_Checker_Data)(checker), "x", .Variable, {mode = .Variable, type = integer})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
			number_reader = {user_data = &text, decode = retained_conditional_test_number},
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if example.runtime {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, len((^Retained_Checker_Data)(checker).parameter_defaults), 0)
		}
		if !example.runtime && testing.expect_value(t, error, Error.None) {
			info, _ := type_info(artifact, procedure)
			data := (^Artifact_Data)(artifact)
			symbol := Symbol_ID(0)
			for entry, i in data.symbols {if entry.scope == info.params {symbol = Symbol_ID(i + 1)}}
			constant, is_nil, found, default_error := parameter_default_value(artifact, symbol)
			testing.expect_value(t, default_error, Error.None)
			testing.expect(t, found && !is_nil && constant != 0)
			value, _ := constant_text(artifact, constant)
			testing.expect_value(t, value, "1")
			proofs := (^Retained_Checker_Data)(checker).parameter_defaults
			testing.expect_value(t, len(proofs), 1)
			if len(proofs) == 1 {testing.expect_value(t, proofs[0].symbol, symbol)}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
