package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_simd_selector.
@(test)
retained_simd_selectors_report_reference_errors :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "v.x p.xy", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [7]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 4, 5}, origin = 3}, {kind = .Dot, span = {1, 5, 6}, origin = 4},
		{kind = .Identifier, span = {1, 6, 8}, origin = 5}, {kind = .EOF, span = {1, 8, 8}, origin = 6},
	}
	nodes := [9]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 7}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Selector_Expression, parent = 1, span = {1, 4, 8}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {4, 5}},
		{kind = .Name, parent = 6, span = {1, 6, 8}, tokens = {5, 6}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	element, _ := retained_typed_basic(artifact, .F32)
	vector, _ := retained_simd_type(artifact, element, 4)
	pointer, _ := artifact_pointer(artifact, vector)
	data := (^Retained_Checker_Data)(checker)
	_, v_error := retained_universe_add(data, "v", .Variable, {mode = .Variable, type = vector})
	_, p_error := retained_universe_add(data, "p", .Variable, {mode = .Value, type = pointer})
	testing.expect_value(t, v_error, Error.None)
	testing.expect_value(t, p_error, Error.None)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	for example, index in ([?]struct {node: syntax.Node_ID, span: source.Span, message: string}{
		{2, {1, 0, 1}, "Extracting an element from a #simd array using .x syntax is disallowed, prefer `simd.extract`"},
		{6, {1, 4, 5}, "Extracting elements from a #simd array using .xy syntax is disallowed, prefer `swizzle`"},
	}) {
		input.node = example.node
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, index + 1) {return}
		testing.expect_value(t, messages[index].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[index].primary, example.span)
		testing.expect_value(t, messages[index].message, example.message)
	}
	input.node, input.diagnostics = 2, nil
	_, without_sink := check_retained_expression(input, &report)
	testing.expect_value(t, without_sink, Error.Uncovered_Construct)
}
