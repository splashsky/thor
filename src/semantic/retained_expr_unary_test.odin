package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_unary_test_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	if token.kind != .String || len(output) < 3 {return {}, false, .Invalid_Value}
	copy(output, "abc")
	return literal.Text_Result{byte_count = 3}, true, .None
}

@(test)
retained_unary_constants_and_reference_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		operator, literal: type_of((syntax.Token{}).kind),
		value, message: string,
	}{
		{"-1", .Subtract, .Integer, "-1", ""},
		{"+1", .Add, .Integer, "1", ""},
		{"~1", .Xor, .Integer, "", "Bitwise not cannot be applied to untyped constants '~1'"},
		{"!1", .Not, .Integer, "", "Operator '!' is only allowed on boolean expressions"},
		{"-\"abc\"", .Subtract, .String, "", "Operator '-' is not allowed with '\"abc\"'"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		size := u64(len(example.text))
		tokens := [3]syntax.Token{
			{kind = example.operator, span = {1, 0, 1}},
			{kind = example.literal, span = {1, 1, size}, origin = 1},
			{kind = .EOF, span = {1, size, size}, origin = 2},
		}
		nodes := [4]syntax.Node{
			{kind = .File, span = {1, 0, size}, tokens = {0, 3}},
			{kind = .Unary_Expression, parent = 1, span = {1, 0, size}, tokens = {0, 2}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Literal_Expression, parent = 2, span = {1, 1, size}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Package)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		digits := [?]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		messages: [1]diagnostic.Message
		notes: [3]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			diagnostics = &sink, number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
			text_reader = {decode = retained_unary_test_text}, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, report.node_total, u64(0))
		if example.message == "" {
			testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
			testing.expect_value(t, sink.message_count, 0)
			value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
			testing.expect_value(t, value.components[0].text, example.value)
		} else {
			testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
			if example.operator == .Not {
				testing.expect_value(t, len(messages[0].notes), 3)
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean to do one of the following?")
				testing.expect_value(t, messages[0].notes[1], "\t\t'1 == 0'?")
				testing.expect_value(t, messages[0].notes[2], "\t\tUse of the bitwise not operator '~'?")
			}
		}

	}
}

@(test)
retained_unary_diagnostic_normalizes_parentheses :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "( \"abc\" )", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [4]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}},
		{kind = .String, span = {1, 2, 7}, origin = 1},
		{kind = .Close_Paren, span = {1, 8, 9}, origin = 2},
		{kind = .EOF, span = {1, 9, 9}, origin = 3},
	}
	nodes := [3]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 4}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Literal_Expression, parent = 2, span = {1, 2, 7}, tokens = {1, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	output: [9]u8
	text, error := retained_simple_expression_text({tree = tree, snapshot = snapshot}, 2, output[:])
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, text, "(\"abc\")")
}

@(test)
retained_address_of_composite_preserves_pointer_type :: proc(t: ^testing.T) {
	for constant in ([2]bool{false, true}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "&S{x}", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .And, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Open_Brace, span = {1, 2, 3}, origin = 2}, {kind = .Identifier, span = {1, 3, 4}, origin = 3},
			{kind = .Close_Brace, span = {1, 4, 5}, origin = 4}, {kind = .EOF, span = {1, 5, 5}, origin = 5},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Unary_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Composite_Expression, parent = 2, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Element_List, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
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
		scope, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = artifact_symbol(artifact, "value", members, .Variable, integer, false, {})
		record, record_error := retained_struct_type(artifact, members)
		if !testing.expect_value(t, record_error, Error.None) {return}
		_, _ = artifact_symbol(artifact, "S", scope, .Type_Name, record, false, {})
		data := (^Retained_Checker_Data)(checker)
		value := Retained_Operand{mode = .Variable, type = integer}
		if constant {
			value.mode = .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		_, add_error := retained_universe_add(data, "x", .Constant if constant else .Variable, value)
		if !testing.expect_value(t, add_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, report.node_total, u64(0))
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, nodes[1].span})
		testing.expect_value(t, result.nonconstant_origin, syntax.Node_ID(2))
		info, info_error := type_info(artifact, result.type)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.Pointer)
		testing.expect_value(t, info.elem_a, record)
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		storage_error := retained_stmt_storage_initializer_check(input, &report, nodes[1].span, {is_static = true}, result)
		testing.expect_value(t, storage_error, Error.None)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "A static variable declaration with a default value must be constant")
		}
	}
}
