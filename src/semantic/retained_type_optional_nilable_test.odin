package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3core_optional_nilable and m3core_optional_non_nilable.
@(test)
retained_optional_exit_composite_status :: proc(t: ^testing.T) {
	for kind in 0..<4 {
		for branch in 0..<3 {
			for wrapped in ([2]bool{false, true}) {
				token_kind := type_of((syntax.Token{}).kind).Kw_Or_Return
				expression_kind := syntax.Kind.Or_Return_Expression
				if branch == 1 {token_kind, expression_kind = .Kw_Or_Break, .Or_Branch_Expression}
				if branch == 2 {token_kind, expression_kind = .Kw_Or_Continue, .Or_Branch_Expression}
				text := "b or_return"
				if branch == 1 {text = "b or_break"}
				if branch == 2 {text = "b or_continue"}
				if wrapped {
					text = "(b) or_return"
					if branch == 1 {text = "(b) or_break"}
					if branch == 2 {text = "(b) or_continue"}
				}

				// Reference: m3core_optional_nilable.
				@(test)
				retained_or_else_composite_status :: proc(t: ^testing.T) {
					for kind in 0..<2 {
						for wrapped in ([2]bool{false, true}) {
							f: Retained_Builtin_Test
							if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
							syntax.destroy_tree(&f.tree)
							source.destroy_snapshot(&f.snapshot)
							text := "(f()) or_else x" if wrapped else "f() or_else x"
							f.snapshot, _ = source.create_snapshot(1, "input", text, context.allocator)
							tokens := [?]syntax.Token{
								{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
								{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Else, span = {1, 4, 11}},
								{kind = .Identifier, span = {1, 12, 13}}, {kind = .EOF, span = {1, 13, 13}},
							}
							nodes := [?]syntax.Node{
								{kind = .File, span = {1, 0, 13}, tokens = {0, 6}},
								{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 5}},
								{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
								{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
								{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
								{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
								{kind = .Identifier_Expression, parent = 2, span = {1, 12, 13}, tokens = {4, 5}},
							}
							wrapped_tokens := [?]syntax.Token{
								{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
								{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
								{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Kw_Or_Else, span = {1, 6, 13}},
								{kind = .Identifier, span = {1, 14, 15}}, {kind = .EOF, span = {1, 15, 15}},
							}
							wrapped_nodes := [?]syntax.Node{
								{kind = .File, span = {1, 0, 15}, tokens = {0, 8}},
								{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 7}},
								{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
								{kind = .Call_Expression, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
								{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
								{kind = .Argument_List, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
								{kind = .Operator, parent = 2, span = {1, 6, 13}, tokens = {5, 6}},
								{kind = .Identifier_Expression, parent = 2, span = {1, 14, 15}, tokens = {6, 7}},
							}
							f.tree, _ = syntax.create_tree(f.snapshot, wrapped_tokens[:] if wrapped else tokens[:],
							                                wrapped_nodes[:] if wrapped else nodes[:], context.allocator)
							universe, _ := artifact_scope(f.artifact, 0, .Universe)
							f.scope, _ = artifact_scope(f.artifact, universe, .Package)
							testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
							integer, _ := retained_typed_basic(f.artifact, .Int)
							pointer, _ := artifact_pointer(f.artifact, integer)
							multi, _ := artifact_multi_pointer(f.artifact, integer)
							status: Type_ID
							switch kind {
							case 0: status, _ = retained_test_union(f.artifact, []Type_ID{pointer, multi})
							case 1: status, _ = retained_dynamic_array(f.artifact, integer)
							}
							status, _ = artifact_distinct(f.artifact, status)
							params, _ := artifact_scope(f.artifact, f.scope, .Block)
							results, _ := artifact_scope(f.artifact, f.scope, .Block)
							testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
							testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", status, {}), Error.None)
							procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
							data := (^Retained_Checker_Data)(f.checker)
							_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
							_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
							report: Uncovered_Report
							value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
							testing.expect_value(t, error, Error.None)
							testing.expect_value(t, value.mode, Addressing_Mode.Value)
							testing.expect_value(t, value.type, integer)
							retained_builtin_test_destroy(&f)
						}
					}
				}
				end := u64(len(text))
				child_end := u64(3 if wrapped else 1)
				snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
				if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
				tokens: [5]syntax.Token
				token_count := 3
				tokens[0] = {kind = .Identifier, span = {1, 0, 1}}
				tokens[1] = {kind = token_kind, span = {1, child_end + 1, end}}
				tokens[2] = {kind = .EOF, span = {1, end, end}}
				if wrapped {
					token_count = 5
					tokens[0] = {kind = .Open_Paren, span = {1, 0, 1}}
					tokens[1] = {kind = .Identifier, span = {1, 1, 2}}
					tokens[2] = {kind = .Close_Paren, span = {1, 2, 3}}
					tokens[3] = {kind = token_kind, span = {1, 4, end}}
					tokens[4] = {kind = .EOF, span = {1, end, end}}
				}
				nodes: [10]syntax.Node
				nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count)}}
				nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[2] = {kind = .For_Statement, parent = 2, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[3] = {kind = .Block_Statement, parent = 3, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[4] = {kind = .Expression_Statement, parent = 4, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[5] = {kind = .Expression_List, parent = 5, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[6] = {kind = expression_kind, parent = 6, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
				nodes[7] = {kind = .Identifier_Expression, parent = 7, span = {1, 0, 1}, tokens = {0, 1}}
				nodes[8] = {kind = .Operator, parent = 7, span = {1, child_end + 1, end}, tokens = {1, 2}}
				node_count := 9
				if wrapped {
					node_count = 10
					nodes[7] = {kind = .Parenthesized_Expression, parent = 7, span = {1, 0, 3}, tokens = {0, 3}}
					nodes[8] = {kind = .Identifier_Expression, parent = 8, span = {1, 1, 2}, tokens = {1, 2}}
					nodes[9] = {kind = .Operator, parent = 7, span = {1, 4, end}, tokens = {3, 4}}
				}
				tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
				artifact, artifact_error := create_artifact(context.allocator)
				if !testing.expect_value(t, artifact_error, Error.None) {return}
				checker, checker_error := create_retained_checker(artifact, context.allocator)
				if !testing.expect_value(t, checker_error, Error.None) {return}
				universe, _ := artifact_scope(artifact, 0, .Universe)
				scope, _ := artifact_scope(artifact, universe, .Procedure)
				description := target.windows_amd64()
				testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
				integer, _ := retained_typed_basic(artifact, .Int)
				pointer, _ := artifact_pointer(artifact, integer)
				multi, _ := artifact_multi_pointer(artifact, integer)
				status: Type_ID
				switch kind {
				case 0: status, _ = retained_test_union(artifact, []Type_ID{pointer, multi})
				case 1: status, _ = retained_dynamic_array(artifact, integer)
				case 2: status, _ = retained_test_union(artifact, []Type_ID{pointer, multi}, .No_Nil)
				case 3:
					fields, _ := artifact_scope(artifact, 0, .Block)
					status, _ = retained_struct_type(artifact, fields)
				}
				status, _ = artifact_distinct(artifact, status)
				_, _ = artifact_symbol(artifact, "Status", scope, .Type_Name, status, false, {})
				params, _ := artifact_scope(artifact, scope, .Block)
				results, _ := artifact_scope(artifact, scope, .Block)
				testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", status, {}), Error.None)
				signature, _ := retained_proc_type(artifact, params, results, "")
				_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "b", .Variable, {mode = .Variable, type = status})
				testing.expect_value(t, add_error, Error.None)
				messages: [2]diagnostic.Message
				buffer: [1024]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
				input := Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = 5, snapshot = snapshot,
					enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator, description = description,
				}
				report: Uncovered_Report
				testing.expect_value(t, check_retained_statement(input, &report), Error.None)
				count := 0
				if kind >= 2 {count = 1 if branch == 0 else 2}
				if testing.expect_value(t, sink.message_count, count) && count > 0 {
					expected := [?]string{
						"'or_return' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got Status",
						"'or_break' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got Status",
						"'or_continue' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got Status",
					}
					testing.expect_value(t, messages[0].message, expected[branch])
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, child_end})
					if branch != 0 {
						required := "'or_break' requires a boolean or nil-able type, got Status"
						if branch == 2 {required = "'or_continue' requires a boolean or nil-able type, got Status"}
						testing.expect_value(t, messages[1].message, required)
					}
				}
				destroy_retained_checker(&checker)
				destroy_artifact(&artifact)
				syntax.destroy_tree(&tree)
				source.destroy_snapshot(&snapshot)
			}
		}
	}
}
