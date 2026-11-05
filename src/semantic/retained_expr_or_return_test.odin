package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_or_return_invalid_operand and m3expr_or_branch_invalid_operand and their wrapped forms.
@(test)
retained_or_return_preserves_invalid_child :: proc(t: ^testing.T) {
	for variant in 0..<3 {retained_optional_invalid_child_case(t, variant)}
}

@(private="package")
retained_optional_invalid_child_case :: proc(t: ^testing.T, variant: int) {
	source_text := "(.X) or_return"
	if variant == 1 {source_text = "(.X) or_break"}
	if variant == 2 {source_text = "(.X) or_continue"}
	end := u64(len(source_text))
	snapshot, snapshot_error := source.create_snapshot(1, "input", source_text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
		{kind = .Kw_Or_Return, span = {1, 5, end}}, {kind = .EOF, span = {1, end, end}},
	}
	if variant == 1 {tokens[4].kind = .Kw_Or_Break}
	if variant == 2 {tokens[4].kind = .Kw_Or_Continue}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 6}},
		{kind = .Or_Return_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 5}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Implicit_Selector_Expression, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
		{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 5, end}, tokens = {4, 5}},
	}
	if variant != 0 {nodes[1].kind = .Or_Branch_Expression}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), enclosing_procedure = signature,
		expected_type = integer, scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Invalid type 'int' for implicit selector expression '.X'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
	}
	invalid := Retained_Operand{mode = .Invalid, provenance = {3, {1, 0, 3}}}
	_, invalid_error := retained_check_optional_exit(input, &report, invalid)
	testing.expect_value(t, invalid_error, Error.Invalid_Value)
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
