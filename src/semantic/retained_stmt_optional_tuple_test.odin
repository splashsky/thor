package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_optional_tuple_exit.
@(test)
retained_optional_tuple_exit_preserves_success_type :: proc(t: ^testing.T) {
	for variant in 0..<5 {
		branch := variant
		if variant >= 3 {branch = variant - 2}
		text := "f() or_return"
		if branch == 1 {text = "f() or_break"}
		if branch == 2 {text = "f() or_continue"}
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .Kw_Or_Return, span = {1, 4, end}, origin = 3},
			{kind = .EOF, span = {1, end, end}, origin = 4},
		}

		// Reference: m3stmt_optional_exit_wrapped_value_error.
		@(test)
		retained_optional_exit_does_not_authorize_composed_statement :: proc(t: ^testing.T) {
			text := "+(f() or_break)"
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Add, span = {1, 0, 1}},
				{kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}},
				{kind = .Open_Paren, span = {1, 3, 4}},
				{kind = .Close_Paren, span = {1, 4, 5}},
				{kind = .Kw_Or_Break, span = {1, 6, 14}},
				{kind = .Close_Paren, span = {1, 14, 15}},
				{kind = .EOF, span = {1, 15, 15}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 15}, tokens = {0, 8}},
				{kind = .Procedure_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .For_Statement, parent = 2, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Block_Statement, parent = 3, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Expression_Statement, parent = 4, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Expression_List, parent = 5, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Unary_Expression, parent = 6, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Operator, parent = 7, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Parenthesized_Expression, parent = 7, span = {1, 1, 15}, tokens = {1, 7}},
				{kind = .Or_Branch_Expression, parent = 9, span = {1, 2, 14}, tokens = {2, 6}},
				{kind = .Call_Expression, parent = 10, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 11, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Argument_List, parent = 11, span = {1, 3, 5}, tokens = {3, 5}},
				{kind = .Operator, parent = 10, span = {1, 6, 14}, tokens = {5, 6}},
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
			scope, _ := artifact_scope(artifact, universe, .Procedure)
			if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
			integer, _ := retained_typed_basic(artifact, .Int)
			boolean, _ := retained_typed_basic(artifact, .Bool)
			params, _ := artifact_scope(artifact, scope, .Block)
			results, _ := artifact_scope(artifact, scope, .Block)
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", boolean, {}), Error.None)
			function, function_error := retained_proc_type(artifact, params, results, "contextless")
			if !testing.expect_value(t, function_error, Error.None) {return}
			_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = function})
			if !testing.expect_value(t, add_error, Error.None) {return}
			owner_params, _ := artifact_scope(artifact, scope, .Block)
			owner_results, _ := artifact_scope(artifact, scope, .Block)
			signature, signature_error := retained_proc_type(artifact, owner_params, owner_results, "")
			if !testing.expect_value(t, signature_error, Error.None) {return}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 9, snapshot = snapshot,
				description = target.windows_amd64(), enclosing_procedure = signature, scratch = context.allocator,
			}
			report: Uncovered_Report
			exit, exit_error := check_retained_expression(input, &report)
			testing.expect_value(t, exit_error, Error.None)
			testing.expect(t, exit.optional_exit_statement)
			input.node = 7
			composed, composed_error := check_retained_expression(input, &report)
			testing.expect_value(t, composed_error, Error.None)
			testing.expect(t, !composed.optional_exit_statement)
			input.node = 5
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
			wrapped_nodes := [?]syntax.Node{
				nodes[0], nodes[1], nodes[2], nodes[3],
				{kind = .Expression_Statement, parent = 4, span = {1, 1, 15}, tokens = {1, 7}},
				{kind = .Expression_List, parent = 5, span = {1, 1, 15}, tokens = {1, 7}},
				{kind = .Parenthesized_Expression, parent = 6, span = {1, 1, 15}, tokens = {1, 7}},
				{kind = .Or_Branch_Expression, parent = 7, span = {1, 2, 14}, tokens = {2, 6}},
				{kind = .Call_Expression, parent = 8, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Argument_List, parent = 9, span = {1, 3, 5}, tokens = {3, 5}},
				{kind = .Operator, parent = 8, span = {1, 6, 14}, tokens = {5, 6}},
			}
			wrapped_tree, wrapped_error := syntax.create_tree(snapshot, tokens[:], wrapped_nodes[:], context.allocator)
			if !testing.expect_value(t, wrapped_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&wrapped_tree)
			input.tree = wrapped_tree
			testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		}
		if branch == 1 {tokens[3].kind = .Kw_Or_Break}
		if branch == 2 {tokens[3].kind = .Kw_Or_Continue}
		kind := tokens[3].kind
		nodes: [12]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, 5}}
		nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 4}}
		parent := syntax.Node_ID(2)
		count := 2
		if kind != .Kw_Or_Return {
			nodes[count] = {kind = .For_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 4}}
			count += 1
			parent += 1
			nodes[count] = {kind = .Block_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 4}}
			count += 1
			parent += 1
		}
		statement := syntax.Node_ID(count + 1)
		expression := statement + 2
		call := expression + 1
		expression_kind := syntax.Kind.Or_Return_Expression
		if kind != .Kw_Or_Return {expression_kind = .Or_Branch_Expression}
		nodes[count] = {kind = .Expression_Statement, parent = parent, span = {1, 0, end}, tokens = {0, 4}}
		nodes[count + 1] = {kind = .Expression_List, parent = statement, span = {1, 0, end}, tokens = {0, 4}}
		nodes[count + 2] = {kind = expression_kind, parent = statement + 1, span = {1, 0, end}, tokens = {0, 4}}
		nodes[count + 3] = {kind = .Call_Expression, parent = expression, span = {1, 0, 3}, tokens = {0, 3}}
		nodes[count + 4] = {kind = .Identifier_Expression, parent = call, span = {1, 0, 1}, tokens = {0, 1}}
		nodes[count + 5] = {kind = .Argument_List, parent = call, span = {1, 1, 3}, tokens = {1, 3}}
		nodes[count + 6] = {kind = .Operator, parent = expression, span = {1, 4, end}, tokens = {3, 4}}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:count + 7], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		if variant >= 3 {boolean, _ = artifact_pointer(artifact, integer)}
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", boolean, {}), Error.None)
		function, function_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, function_error, Error.None) {return}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = function})
		if !testing.expect_value(t, add_error, Error.None) {return}
		owner_params, _ := artifact_scope(artifact, scope, .Block)
		owner_results, _ := artifact_scope(artifact, scope, .Block)
		testing.expect_value(t, retained_proc_add(artifact, owner_params, owner_results, true, "", boolean, {}), Error.None)
		signature, signature_error := retained_proc_type(artifact, owner_params, owner_results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = call, snapshot = snapshot,
			description = target.windows_amd64(), enclosing_procedure = signature, scratch = context.allocator,
		}
		report: Uncovered_Report
		child, child_error := check_retained_expression(input, &report)
		if !testing.expect_value(t, child_error, Error.None) {return}
		input.node = expression
		result, result_error := retained_check_optional_exit(input, &report, child)
		if testing.expect_value(t, result_error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			equal, equal_error := types_equal(artifact, result.type, integer)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, equal)
			testing.expect_value(t, result.provenance.id, expression)
		}
		child.provenance.id = expression
		_, invalid_error := retained_check_optional_exit(input, &report, child)
		testing.expect_value(t, invalid_error, Error.Invalid_Value)
		input.node = statement
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	}
}
