package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_asm_argument_test :: proc(t: ^testing.T, text: string, tokens: []syntax.Token, nodes: []syntax.Node, expression: syntax.Node_ID, message: string, mode: Addressing_Mode, other_context_index: int = 3) {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, scope_error := artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	messages: [2]diagnostic.Message
	text_buffer: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = expression, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, value.mode, mode)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, message)
			testing.expect_value(t, messages[0].primary, nodes[int(expression) - 1].span)
		}
	}
	input.diagnostics = nil
	_, without_sink := check_retained_expression(input, &report)
	testing.expect_value(t, without_sink, Error.Uncovered_Construct)

	nodes[other_context_index].kind = .Expression_List
	other_tree, other_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
	if !testing.expect_value(t, other_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&other_tree)
	input.tree, input.diagnostics = other_tree, &sink
	_, other_context := check_retained_expression(input, &report)
	testing.expect_value(t, other_context, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 1)
}

// Reference: m3compose_asm_group_statement and asm_template_statement_reject.
@(test)
retained_asm_expression_statements_report_illegal_use :: proc(t: ^testing.T) {
	group_tokens := [?]syntax.Token{
		{kind = .Kw_Asm, span = {1, 0, 3}}, {kind = .Open_Brace, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Brace, span = {1, 5, 6}},
		{kind = .EOF, span = {1, 6, 6}},
	}
	group_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
		{kind = .Expression_Statement, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Asm_Group, parent = 2, span = {1, 0, 6}, tokens = {0, 4}},
		{kind = .Operator, parent = 3, span = {1, 0, 3}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 4, 5}, tokens = {2, 3}},
	}
	retained_asm_argument_test(t, "asm{x}", group_tokens[:], group_nodes[:], 3, "Illegal use of a asm group", .Invalid, 1)

	template_tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Kw_Asm, span = {1, 1, 4}},
		{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
		{kind = .Open_Brace, span = {1, 6, 7}}, {kind = .Close_Brace, span = {1, 7, 8}},
		{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}
	template_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 8}},
		{kind = .Expression_Statement, parent = 1, span = {1, 0, 9}, tokens = {0, 7}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 9}, tokens = {0, 7}},
		{kind = .Asm_Template, parent = 3, span = {1, 1, 8}, tokens = {1, 6}},
		{kind = .Operator, parent = 4, span = {1, 1, 4}, tokens = {1, 2}},
		{kind = .Parameter_List, parent = 4, span = {1, 4, 6}, tokens = {2, 4}},
		{kind = .Asm_Body_Region, parent = 4, span = {1, 6, 8}, tokens = {4, 6}},
	}
	retained_asm_argument_test(t, "(asm(){})", template_tokens[:], template_nodes[:], 4,
		"'asm' templates must either be defined as a declaration or within a procedure call directly", .No_Value, 1)
}

// Reference: m3compose_asm_argument, asm_group_illegal_reject and asm_nested_call_reject.
@(test)
retained_asm_positional_arguments_report_illegal_use :: proc(t: ^testing.T) {
	group_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Kw_Asm, span = {1, 2, 5}}, {kind = .Open_Brace, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Brace, span = {1, 7, 8}},
		{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}

	// Reference: m3expr_asm_named_argument.
	@(test)
	retained_asm_named_arguments_report_illegal_use :: proc(t: ^testing.T) {
		group_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
			{kind = .Kw_Asm, span = {1, 4, 7}}, {kind = .Open_Brace, span = {1, 7, 8}},
			{kind = .Integer, span = {1, 8, 9}}, {kind = .Close_Brace, span = {1, 9, 10}},
			{kind = .Close_Paren, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
		}
		group_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 10}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 9}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 11}, tokens = {1, 9}},
			{kind = .Named_Argument, parent = 4, span = {1, 2, 10}, tokens = {2, 8}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Asm_Group, parent = 5, span = {1, 4, 10}, tokens = {4, 8}},
			{kind = .Operator, parent = 8, span = {1, 4, 7}, tokens = {4, 5}},
			{kind = .Literal_Expression, parent = 8, span = {1, 8, 9}, tokens = {6, 7}},
		}
		retained_asm_argument_test(t, "f(n=asm{1})", group_tokens[:], group_nodes[:], 8, "Illegal use of a asm group", .Invalid)

		template_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
			{kind = .Kw_Asm, span = {1, 4, 7}}, {kind = .Open_Paren, span = {1, 7, 8}},
			{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Open_Brace, span = {1, 9, 10}},
			{kind = .Close_Brace, span = {1, 10, 11}}, {kind = .Close_Paren, span = {1, 11, 12}},
			{kind = .EOF, span = {1, 12, 12}},
		}
		template_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 12}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 12}, tokens = {0, 10}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 12}, tokens = {1, 10}},
			{kind = .Named_Argument, parent = 4, span = {1, 2, 11}, tokens = {2, 9}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Asm_Template, parent = 5, span = {1, 4, 11}, tokens = {4, 9}},
			{kind = .Operator, parent = 8, span = {1, 4, 7}, tokens = {4, 5}},
			{kind = .Parameter_List, parent = 8, span = {1, 7, 9}, tokens = {5, 7}},
			{kind = .Asm_Body_Region, parent = 8, span = {1, 9, 11}, tokens = {7, 9}},
		}
		retained_asm_argument_test(t, "f(n=asm(){})", template_tokens[:], template_nodes[:], 8,
			"'asm' templates must either be defined as a declaration or within a procedure call directly", .No_Value)
	}

	// Reference: m3compose_asm_empty_call.
	@(test)
	retained_empty_asm_call_is_checked_without_treating_opaque_bodies_as_empty :: proc(t: ^testing.T) {
		text := "asm(){}()"
		tokens := [?]syntax.Token{
			{kind = .Kw_Asm, span = {1, 0, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Open_Brace, span = {1, 5, 6}},
			{kind = .Close_Brace, span = {1, 6, 7}}, {kind = .Open_Paren, span = {1, 7, 8}},
			{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 9}, tokens = {0, 8}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 7}},
			{kind = .Asm_Template, parent = 2, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Operator, parent = 3, span = {1, 0, 3}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 3, span = {1, 3, 5}, tokens = {1, 3}},
			{kind = .Asm_Body_Region, parent = 3, span = {1, 5, 7}, tokens = {3, 5}},
			{kind = .Argument_List, parent = 2, span = {1, 7, 9}, tokens = {5, 7}},
		}
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		scope, scope_error := artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, scope_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.No_Value)
		testing.expect(t, value.call_falls_through && !value.diverges)
		input.description = target.linux_arm64()
		arm_value, arm_error := check_retained_expression(input, &report)
		testing.expect(t, arm_error == .None && arm_value.call_falls_through)
		input.description = target.js_wasm32()
		_, unsupported_target := check_retained_expression(input, &report)
		testing.expect_value(t, unsupported_target, Error.Uncovered_Construct)

		body_text := "asm(){x}()"
		body_tokens := [?]syntax.Token{
			{kind = .Kw_Asm, span = {1, 0, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Open_Brace, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Brace, span = {1, 7, 8}},
			{kind = .Open_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		body_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 8}},
			{kind = .Asm_Template, parent = 2, span = {1, 0, 8}, tokens = {0, 6}},
			{kind = .Operator, parent = 3, span = {1, 0, 3}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 3, span = {1, 3, 5}, tokens = {1, 3}},
			{kind = .Asm_Body_Region, parent = 3, span = {1, 5, 8}, tokens = {3, 6}},
			{kind = .Argument_List, parent = 2, span = {1, 8, 10}, tokens = {6, 8}},
		}
		body_snapshot, body_source_error := source.create_snapshot(1, "input", body_text, context.allocator)
		if !testing.expect_value(t, body_source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&body_snapshot)
		opaque, opaque_error := syntax.create_tree(body_snapshot, body_tokens[:], body_nodes[:], context.allocator)
		if !testing.expect_value(t, opaque_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&opaque)
		input.tree, input.snapshot, input.description = opaque, body_snapshot, target.windows_amd64()
		_, unknown_body := check_retained_expression(input, &report)
		testing.expect_value(t, unknown_body, Error.Uncovered_Construct)

		args_text := "asm(){}(1)"
		args_tokens := [?]syntax.Token{
			{kind = .Kw_Asm, span = {1, 0, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Open_Brace, span = {1, 5, 6}},
			{kind = .Close_Brace, span = {1, 6, 7}}, {kind = .Open_Paren, span = {1, 7, 8}},
			{kind = .Integer, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		args_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 8}},
			{kind = .Asm_Template, parent = 2, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Operator, parent = 3, span = {1, 0, 3}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 3, span = {1, 3, 5}, tokens = {1, 3}},
			{kind = .Asm_Body_Region, parent = 3, span = {1, 5, 7}, tokens = {3, 5}},
			{kind = .Argument_List, parent = 2, span = {1, 7, 10}, tokens = {5, 8}},
			{kind = .Literal_Expression, parent = 7, span = {1, 8, 9}, tokens = {6, 7}},
		}
		args_snapshot, args_source_error := source.create_snapshot(1, "input", args_text, context.allocator)
		if !testing.expect_value(t, args_source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&args_snapshot)
		args_tree, args_tree_error := syntax.create_tree(args_snapshot, args_tokens[:], args_nodes[:], context.allocator)
		if !testing.expect_value(t, args_tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&args_tree)
		input.tree, input.snapshot = args_tree, args_snapshot
		_, unchecked_arguments := check_retained_expression(input, &report)
		testing.expect_value(t, unchecked_arguments, Error.Uncovered_Construct)
	}
	group_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 8}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 7}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 9}, tokens = {1, 7}},
		{kind = .Asm_Group, parent = 4, span = {1, 2, 8}, tokens = {2, 6}},
		{kind = .Operator, parent = 5, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {4, 5}},
	}
	retained_asm_argument_test(t, "f(asm{x})", group_tokens[:], group_nodes[:], 5, "Illegal use of a asm group", .Invalid)

	wrapped_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Kw_Asm, span = {1, 3, 6}},
		{kind = .Open_Brace, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
		{kind = .Close_Brace, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
		{kind = .Close_Paren, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	wrapped_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 10}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 11}, tokens = {1, 9}},
		{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 10}, tokens = {2, 8}},
		{kind = .Asm_Group, parent = 5, span = {1, 3, 9}, tokens = {3, 7}},
		{kind = .Operator, parent = 6, span = {1, 3, 6}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 7, 8}, tokens = {5, 6}},
	}
	retained_asm_argument_test(t, "f((asm{x}))", wrapped_tokens[:], wrapped_nodes[:], 6, "Illegal use of a asm group", .Invalid)

	template_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Kw_Asm, span = {1, 2, 5}}, {kind = .Open_Paren, span = {1, 5, 6}},
		{kind = .Close_Paren, span = {1, 6, 7}}, {kind = .Open_Brace, span = {1, 7, 8}},
		{kind = .Close_Brace, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
		{kind = .EOF, span = {1, 10, 10}},
	}
	template_nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 8}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 8}},
		{kind = .Asm_Template, parent = 4, span = {1, 2, 9}, tokens = {2, 7}},
		{kind = .Operator, parent = 5, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Parameter_List, parent = 5, span = {1, 5, 7}, tokens = {3, 5}},
		{kind = .Asm_Body_Region, parent = 5, span = {1, 7, 9}, tokens = {5, 7}},
	}
	retained_asm_argument_test(t, "f(asm(){})", template_tokens[:], template_nodes[:], 5,
		"'asm' templates must either be defined as a declaration or within a procedure call directly", .No_Value)
}
