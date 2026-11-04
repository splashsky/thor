package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_call_named_order.
@(test)
retained_call_reports_positional_argument_after_named :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, form: int, parameters: int, span: source.Span, variadic, c_vararg: bool}{
		{"f(a=x,y)", 0, 2, {1, 6, 7}, false, false},
		{"f(a=x,y)", 0, 1, {1, 6, 7}, false, false},
		{"(f)(a=x,(y))", 1, 2, {1, 8, 11}, false, false},
		{"f(a=x,..y)", 2, 2, {1, 8, 9}, false, false},
		{"f(a=x,..y)", 2, 2, {1, 8, 9}, true, false},
		{"f(a=x,y)", 0, 2, {1, 6, 7}, true, true},
		{"(f)(a=x,(y))", 1, 2, {1, 8, 11}, true, true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens: [13]syntax.Token
		nodes: [11]syntax.Node
		token_count, node_count := 0, 0
		switch example.form {
		case 0:
			tokens = [13]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Comma, span = {1, 5, 6}},
				{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
				{kind = .EOF, span = {1, 8, 8}}, {}, {}, {}, {},
			}
			nodes = [11]syntax.Node{
				{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 6, 7}, tokens = {6, 7}}, {}, {},
			}
			token_count, node_count = 9, 9
		case 1:
			tokens = [13]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
				{kind = .Identifier, span = {1, 6, 7}}, {kind = .Comma, span = {1, 7, 8}},
				{kind = .Open_Paren, span = {1, 8, 9}}, {kind = .Identifier, span = {1, 9, 10}},
				{kind = .Close_Paren, span = {1, 10, 11}}, {kind = .Close_Paren, span = {1, 11, 12}},
				{kind = .EOF, span = {1, 12, 12}},
			}
			nodes = [11]syntax.Node{
				{kind = .File, span = {1, 0, 12}, tokens = {0, 13}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 12}, tokens = {0, 12}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 2, span = {1, 3, 12}, tokens = {3, 12}},
				{kind = .Named_Argument, parent = 5, span = {1, 4, 7}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
				{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 6, 7}, tokens = {6, 7}},
				{kind = .Parenthesized_Expression, parent = 5, span = {1, 8, 11}, tokens = {8, 11}},
				{kind = .Identifier_Expression, parent = 10, span = {1, 9, 10}, tokens = {9, 10}},
			}
			token_count, node_count = 13, 11
		case 2:
			tokens = [13]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Comma, span = {1, 5, 6}},
				{kind = .Range, span = {1, 6, 8}}, {kind = .Identifier, span = {1, 8, 9}},
				{kind = .Close_Paren, span = {1, 9, 10}}, {kind = .EOF, span = {1, 10, 10}}, {}, {}, {},
			}
			nodes = [11]syntax.Node{
				{kind = .File, span = {1, 0, 10}, tokens = {0, 10}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 9}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 9}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
				{kind = .Spread_Argument, parent = 4, span = {1, 6, 9}, tokens = {6, 8}},
				{kind = .Operator, parent = 9, span = {1, 6, 8}, tokens = {6, 7}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 8, 9}, tokens = {7, 8}},
			}
			token_count, node_count = 10, 11
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "a", integer, {}), Error.None)
		if example.parameters == 2 {
			second := integer
			if example.variadic {second, _ = artifact_slice(artifact, integer)}
			testing.expect_value(t, retained_proc_add(artifact, params, results, false, "b", second, {}), Error.None)
		}
		convention := "cdecl" if example.c_vararg else "contextless"
		procedure, procedure_error := retained_proc_type(artifact, params, results, convention, 1 if example.variadic else -1, example.c_vararg)
		if !testing.expect_value(t, procedure_error, Error.None) {return}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = procedure})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, report.node_total, u64(0))
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, example.span)
			testing.expect_value(t, messages[0].message, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call")
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		input.diagnostics = &sink
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Exhausted)
		testing.expect_value(t, sink.message_count, 1)
		if example.variadic {
			_, _ = artifact_symbol(artifact, "stale", params, .Variable, integer, false, {})
			sink.message_count, sink.text_count = 0, 0
			_, stale_error := check_retained_expression(input, &report)
			testing.expect_value(t, stale_error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
