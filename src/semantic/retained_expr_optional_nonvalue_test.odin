package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_optional_exit_nonvalue and its wrapped form.
@(test)
retained_optional_exit_rejects_nonvalue_child :: proc(t: ^testing.T) {
	for variant in 0..<4 {
		call := variant == 0 || variant == 2
		text := "f() or_return"
		if variant == 1 {text = "int or_return"}
		if variant == 2 {text = "f() or_break"}
		if variant == 3 {text = "int or_continue"}
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		operator := syntax.Token{kind = .Kw_Or_Return, span = {1, 4, end}}
		if variant == 2 {operator.kind = .Kw_Or_Break}
		if variant == 3 {operator.kind = .Kw_Or_Continue}
		kind := syntax.Kind.Or_Return_Expression
		if variant >= 2 {kind = .Or_Branch_Expression}
		tokens: [5]syntax.Token
		nodes: [6]syntax.Node
		token_count, node_count := 3, 4
		if call {
			tokens = [5]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
				{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
				operator, {kind = .EOF, span = {1, end, end}, origin = 4},
			}
			tokens[3].origin = 3
			nodes = [6]syntax.Node{
				{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
				{kind = kind, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
				{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 2, span = {1, 4, end}, tokens = {3, 4}},
			}
			token_count, node_count = 5, 6
		} else {
			tokens[0] = {kind = .Identifier, span = {1, 0, 3}}
			operator.origin = 1
			tokens[1] = operator
			tokens[2] = {kind = .EOF, span = {1, end, end}, origin = 2}
			nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, 3}}
			nodes[1] = {kind = kind, parent = 1, span = {1, 0, end}, tokens = {0, 2}}
			nodes[2] = {kind = .Identifier_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 1}}
			nodes[3] = {kind = .Operator, parent = 2, span = {1, 4, end}, tokens = {1, 2}}
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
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
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, procedure_error, Error.None) {return}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = procedure})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [1]diagnostic.Message
		buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			enclosing_procedure = procedure, diagnostics = &sink, scratch = context.allocator,
			description = target.windows_amd64(),
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		if testing.expect_value(t, sink.message_count, 1) {
			message := "'f()' call does not return a value and cannot be used as a value"
			if !call {message = "'int' is not an expression but a type"}
			testing.expect_value(t, messages[0].message, message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
		}
		if variant == 1 {
			integer, _ := retained_typed_basic(artifact, .Int)
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input.expected_type = integer
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, sink.message_count, 1)
			typeid_type, _ := retained_typed_basic(artifact, .Typeid)
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input.expected_type = typeid_type
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			input.expected_type = 0
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
