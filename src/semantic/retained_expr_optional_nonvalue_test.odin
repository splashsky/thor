package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_optional_panic_test_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	if token.kind != .String || len(output) < 1 {return {}, false, .Invalid_Value}
	output[0] = 'x'
	return {byte_count = 1}, true, .None
}

// Reference: m3expr_optional_exit_panic and its wrapped form.
@(test)
retained_optional_exit_preserves_ignored_panic :: proc(t: ^testing.T) {
	for variant in 0..<3 {
		text := "(#panic(\"x\")) or_return"
		if variant == 1 {text = "(#panic(\"x\")) or_break"}
		if variant == 2 {text = "(#panic(\"x\")) or_continue"}
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}},
			{kind = .Hash, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 7}, origin = 2},
			{kind = .Open_Paren, span = {1, 7, 8}, origin = 3},
			{kind = .String, span = {1, 8, 11}, origin = 4},
			{kind = .Close_Paren, span = {1, 11, 12}, origin = 5},
			{kind = .Close_Paren, span = {1, 12, 13}, origin = 6},
			{kind = .Kw_Or_Return, span = {1, 14, end}, origin = 7},
			{kind = .EOF, span = {1, end, end}, origin = 8},
		}
		kind := syntax.Kind.Or_Return_Expression
		if variant == 1 {tokens[7].kind, kind = .Kw_Or_Break, .Or_Branch_Expression}
		if variant == 2 {tokens[7].kind, kind = .Kw_Or_Continue, .Or_Branch_Expression}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 9}},
			{kind = kind, parent = 1, span = {1, 0, end}, tokens = {0, 8}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 13}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 3, span = {1, 1, 12}, tokens = {1, 6}},
			{kind = .Basic_Directive, parent = 4, span = {1, 1, 7}, tokens = {1, 3}},
			{kind = .Operator, parent = 5, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 5, span = {1, 2, 7}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 4, span = {1, 7, 12}, tokens = {3, 6}},
			{kind = .Literal_Expression, parent = 8, span = {1, 8, 11}, tokens = {4, 5}},
			{kind = .Operator, parent = 2, span = {1, 14, end}, tokens = {7, 8}},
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
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, procedure_error, Error.None) ||
		   !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			enclosing_procedure = procedure, panic_policy = .Ignore, scratch = context.allocator,
			description = target.windows_amd64(), text_reader = {decode = retained_optional_panic_test_text},
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
	}
}

// Reference: m3expr_optional_exit_nonvalue and its wrapped form.
@(test)
retained_optional_exit_rejects_nonvalue_child :: proc(t: ^testing.T) {
	for variant in 0..<6 {
		call := variant == 0 || variant == 2 || variant >= 4
		branch := variant == 2 || variant == 3 || variant == 5
		text := "f() or_return"
		if variant == 1 {text = "int or_return"}
		if variant == 2 || variant == 5 {text = "f() or_break"}
		if variant == 3 {text = "int or_continue"}
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		operator := syntax.Token{kind = .Kw_Or_Return, span = {1, 4, end}}
		if variant == 2 || variant == 5 {operator.kind = .Kw_Or_Break}
		if variant == 3 {operator.kind = .Kw_Or_Continue}
		kind := syntax.Kind.Or_Return_Expression
		if branch {kind = .Or_Branch_Expression}
		tokens: [5]syntax.Token
		nodes: [7]syntax.Node
		token_count, node_count := 3, 5
		if call {
			tokens = [5]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
				{kind = .Close_Paren, span = {1, 2, 3}, origin = 2},
				operator, {kind = .EOF, span = {1, end, end}, origin = 4},
			}
			tokens[3].origin = 3
			nodes = [7]syntax.Node{
				{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
				{kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
				{kind = kind, parent = 2, span = {1, 0, end}, tokens = {0, 4}},
				{kind = .Call_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 4, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 3, span = {1, 4, end}, tokens = {3, 4}},
			}
			token_count, node_count = 5, 7
		} else {
			tokens[0] = {kind = .Identifier, span = {1, 0, 3}}
			operator.origin = 1
			tokens[1] = operator
			tokens[2] = {kind = .EOF, span = {1, end, end}, origin = 2}
			nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, 3}}
			nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 2}}
			nodes[2] = {kind = kind, parent = 2, span = {1, 0, end}, tokens = {0, 2}}
			nodes[3] = {kind = .Identifier_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 1}}
			nodes[4] = {kind = .Operator, parent = 3, span = {1, 4, end}, tokens = {1, 2}}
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
		procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless", diverging = variant >= 4)
		if !testing.expect_value(t, procedure_error, Error.None) {return}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = procedure})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [2]diagnostic.Message
		buffer: [1024]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			enclosing_procedure = procedure, diagnostics = &sink, scratch = context.allocator,
			description = target.windows_amd64(),
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{3, nodes[2].span})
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
			testing.expect_value(t, error, Error.None)
			if testing.expect_value(t, sink.message_count, 2) {
				testing.expect_value(t, messages[0].message, "'or_return' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int")
				testing.expect_value(t, messages[1].message, "'or_return' requires the current procedure to have at least one return value")
			}
			owner, owner_error := artifact_symbol(artifact, "owner", scope, .Procedure, 0, false, {1, 0, 3})
			if !testing.expect_value(t, owner_error, Error.None) {return}
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input.retention_owner = owner
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			dependency_count, dependency_error := retention_dependency_count(artifact)
			testing.expect_value(t, dependency_error, Error.None)
			if testing.expect_value(t, dependency_count, 1) {
				dependency, at_error := retention_dependency_at(artifact, 0)
				testing.expect_value(t, at_error, Error.None)
				testing.expect_value(t, dependency.owner, owner)
				testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Type_Info)
				testing.expect_value(t, dependency.span, source.Span{1, 0, 3})
				equal, equal_error := types_equal(artifact, dependency.type, integer)
				testing.expect_value(t, equal_error, Error.None)
				testing.expect(t, equal)
			}
			input.retention_owner = 0
			input.options.no_rtti = true
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
			input.options.no_rtti = false
			input.expected_type = 0
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
