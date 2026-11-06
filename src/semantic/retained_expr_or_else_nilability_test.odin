package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3cross_or_else_nilable and m3cross_or_else_non_nilable.
@(test)
retained_or_else_status_nilability :: proc(t: ^testing.T) {
	for kind in 0..<13 {
		for wrapped in ([2]bool{false, true}) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			text := "(f()) or_else x" if wrapped else "f() or_else x"
			if kind >= 8 && kind <= 10 {text = "(f()) or_else _" if wrapped else "f() or_else _"}
			if kind == 11 && wrapped {text = "(f()) or_else (x)"}
			if kind == 12 {text = "(f()) or_else (x())" if wrapped else "f() or_else x()"}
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
			wrapped_type_tokens := [?]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
				{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Kw_Or_Else, span = {1, 6, 13}},
				{kind = .Open_Paren, span = {1, 14, 15}}, {kind = .Identifier, span = {1, 15, 16}},
				{kind = .Close_Paren, span = {1, 16, 17}}, {kind = .EOF, span = {1, 17, 17}},
			}
			wrapped_type_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 17}, tokens = {0, 10}},
				{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 17}, tokens = {0, 9}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
				{kind = .Call_Expression, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
				{kind = .Operator, parent = 2, span = {1, 6, 13}, tokens = {5, 6}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 14, 17}, tokens = {6, 9}},
				{kind = .Identifier_Expression, parent = 8, span = {1, 15, 16}, tokens = {7, 8}},
			}
			call_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Else, span = {1, 4, 11}},
				{kind = .Identifier, span = {1, 12, 13}}, {kind = .Open_Paren, span = {1, 13, 14}},
				{kind = .Close_Paren, span = {1, 14, 15}}, {kind = .EOF, span = {1, 15, 15}},
			}
			call_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 15}, tokens = {0, 8}},
				{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
				{kind = .Call_Expression, parent = 2, span = {1, 12, 15}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 12, 13}, tokens = {4, 5}},
				{kind = .Argument_List, parent = 7, span = {1, 13, 15}, tokens = {5, 7}},
			}
			wrapped_call_tokens := [?]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
				{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Kw_Or_Else, span = {1, 6, 13}},
				{kind = .Open_Paren, span = {1, 14, 15}}, {kind = .Identifier, span = {1, 15, 16}},
				{kind = .Open_Paren, span = {1, 16, 17}}, {kind = .Close_Paren, span = {1, 17, 18}},
				{kind = .Close_Paren, span = {1, 18, 19}}, {kind = .EOF, span = {1, 19, 19}},
			}
			wrapped_call_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 19}, tokens = {0, 12}},
				{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 19}, tokens = {0, 11}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
				{kind = .Call_Expression, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
				{kind = .Operator, parent = 2, span = {1, 6, 13}, tokens = {5, 6}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 14, 19}, tokens = {6, 11}},
				{kind = .Call_Expression, parent = 8, span = {1, 15, 18}, tokens = {7, 10}},
				{kind = .Identifier_Expression, parent = 9, span = {1, 15, 16}, tokens = {7, 8}},
				{kind = .Argument_List, parent = 9, span = {1, 16, 18}, tokens = {8, 10}},
			}
			if kind == 12 {
				f.tree, _ = syntax.create_tree(f.snapshot, wrapped_call_tokens[:] if wrapped else call_tokens[:],
				                                wrapped_call_nodes[:] if wrapped else call_nodes[:], context.allocator)
			} else if kind == 11 && wrapped {
				f.tree, _ = syntax.create_tree(f.snapshot, wrapped_type_tokens[:], wrapped_type_nodes[:], context.allocator)
			} else {
				f.tree, _ = syntax.create_tree(f.snapshot, wrapped_tokens[:] if wrapped else tokens[:],
				                                wrapped_nodes[:] if wrapped else nodes[:], context.allocator)
			}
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
			case 2, 5: status, _ = retained_test_union(f.artifact, []Type_ID{pointer, multi}, .No_Nil)
			case 3:
				fields, _ := artifact_scope(f.artifact, 0, .Block)
				status, _ = retained_struct_type(f.artifact, fields)
			case 4, 10: status = integer
			case 6, 8, 9, 11, 12: status, _ = retained_typed_basic(f.artifact, .Bool)
			case 7: status = pointer
			}
			if kind != 4 && kind < 6 {
				status, _ = artifact_distinct(f.artifact, status)
				_, _ = artifact_symbol(f.artifact, "Status", f.scope, .Type_Name, status, false, {})
			}
			params, _ := artifact_scope(f.artifact, f.scope, .Block)
			results, _ := artifact_scope(f.artifact, f.scope, .Block)
			if kind < 4 || kind == 9 || kind >= 11 {testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)}
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", status, {}), Error.None)
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
			data := (^Retained_Checker_Data)(f.checker)
			_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
			if kind == 11 {
				_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = integer})
			} else if kind == 12 {
				_, _ = retained_universe_add(data, "x", .Builtin, {mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point)})
			} else {
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
			}
			messages: [2]diagnostic.Message
			notes: [2]string
			buffer: [1024]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			if kind == 12 {
				input.entry_point_known = true
				input.entry_point, _ = artifact_symbol(f.artifact, "entry", f.scope, .Procedure, 0, false, {})
			}
			report: Uncovered_Report
			value, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			if kind >= 4 {testing.expect_value(t, value.mode, Addressing_Mode.Invalid)} else {testing.expect_value(t, value.type, integer)}
			expected_count := 2 if kind == 4 || kind == 5 || kind == 10 else 1 if kind >= 2 else 0
			if testing.expect_value(t, sink.message_count, expected_count) && kind >= 2 && kind < 6 {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5 if wrapped else 3})
				expected := "'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got Status"
				if kind == 4 {expected = "'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int"}
				testing.expect_value(t, messages[0].message, expected)
				if kind == 4 {
					testing.expect_value(t, messages[1].primary, messages[0].primary)
					testing.expect_value(t, messages[1].message, "'or_else' does not return a value, value is of type int")
				} else if kind == 5 {
					if testing.expect_value(t, len(messages[1].notes), 1) {
						suggestion := "\tSuggestion: was a type assertion such as (f()).(T) or (f()).? wanted?" if wrapped else
						              "\tSuggestion: was a type assertion such as f().(T) or f().? wanted?"
						testing.expect_value(t, messages[1].notes[0], suggestion)
					}
				}
			}
			if kind >= 6 && kind < 8 && sink.message_count == 1 {
				expected_message := "'or_else' does not return a value, value is of type bool"
				if kind == 7 {expected_message = "'or_else' does not return a value, value is of type ^int"}
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5 if wrapped else 3})
				testing.expect_value(t, messages[0].message, expected_message)
				input.diagnostics = nil
				_, no_sink_error := check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			}
			if kind >= 8 && kind <= 10 && sink.message_count == expected_count {
				index := 1 if kind == 10 else 0
				if kind == 10 {
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5 if wrapped else 3})
					testing.expect_value(t, messages[0].message,
						"'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int")
				}
				testing.expect_value(t, messages[index].primary, source.Span{1, 14 if wrapped else 12, 15 if wrapped else 13})
				testing.expect_value(t, messages[index].message, "'_' cannot be used as a value")
			}
			if kind == 11 && sink.message_count == 1 {
				testing.expect_value(t, messages[0].primary, source.Span{1, 14 if wrapped else 12, 17 if wrapped else 13})
				expected_message := "'(x)' is not an expression but a type" if wrapped else "'x' is not an expression but a type"
				testing.expect_value(t, messages[0].message, expected_message)
				input.diagnostics = nil
				_, no_sink_error := check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			}
			if kind == 12 && sink.message_count == 1 {
				testing.expect_value(t, messages[0].primary, source.Span{1, 14 if wrapped else 12, 19 if wrapped else 15})
				expected_message := "'(x())' call does not return a value and cannot be used as a value" if wrapped else
				                    "'x()' call does not return a value and cannot be used as a value"
				testing.expect_value(t, messages[0].message, expected_message)
				input.diagnostics = nil
				_, no_sink_error := check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			}
			if kind == 4 {
				limited := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:], error_limit = 1}
				input.diagnostics = &limited
				_, limited_error := check_retained_expression(input, &report)
				testing.expect_value(t, limited_error, Error.Diagnostic_Limit)
				testing.expect_value(t, limited.message_count, 1)
				testing.expect_value(t, limited.error_count, 2)
			} else if kind == 5 {
				hinted := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
				input.diagnostics, input.expected_type = &hinted, pointer
				_, hinted_error := check_retained_expression(input, &report)
				testing.expect_value(t, hinted_error, Error.None)
				if testing.expect_value(t, hinted.message_count, 2) && testing.expect_value(t, len(messages[1].notes), 1) {
					suggestion := "\tSuggestion: was a type assertion such as (f()).(^int) or (f()).? wanted?" if wrapped else
					              "\tSuggestion: was a type assertion such as f().(^int) or f().? wanted?"
					testing.expect_value(t, messages[1].notes[0], suggestion)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}
