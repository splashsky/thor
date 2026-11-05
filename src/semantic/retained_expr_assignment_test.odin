package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_assign_typed_mismatch and m3expr_basic_conversion.
@(test)
retained_assignment_converts_and_reports_basic_mismatch :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "x", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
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
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	i32_type, _ := retained_typed_basic(artifact, .I32)
	bool_type, _ := retained_typed_basic(artifact, .Bool)
	value := Retained_Operand{mode = .Value, type = i32_type, provenance = {2, nodes[1].span}}
	invalid, error := retained_check_assignment(input, value, bool_type, "variable declaration", true, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, invalid.mode, Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, messages[0].primary, nodes[1].span)
	testing.expect_value(t, messages[0].message, "Cannot assign value 'x' of type 'i32' to 'bool' in a variable declaration")
	input.diagnostics = nil
	_, without_sink := retained_check_assignment(input, value, bool_type, "variable declaration", true, &report)
	testing.expect_value(t, without_sink, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_total, u64(1))

	untyped, _ := retained_untyped_basic(artifact, .Integer)
	exact, exact_error := retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_test_int("42"))
	if !testing.expect_value(t, exact_error, Error.None) {return}
	constant := Retained_Operand{mode = .Constant, type = untyped, exact = exact, provenance = {2, nodes[1].span}}
	converted, convert_error := retained_check_assignment(input, constant, i32_type, "variable declaration", true, &report)
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, converted.mode, Addressing_Mode.Constant)
	testing.expect_value(t, converted.type, i32_type)
	testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(converted.exact) - 1].value.components[0].text, "42")
	defaulted, default_error := retained_check_assignment(input, constant, 0, "variable declaration", true, &report)
	testing.expect_value(t, default_error, Error.None)
	basic, basic_error := retained_basic_info(artifact, defaulted.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	any_type, _ := retained_typed_basic(artifact, .Any)
	any_value, any_error := retained_check_assignment(input, constant, any_type, "variable declaration", true, &report)
	testing.expect_value(t, any_error, Error.None)
	any_basic, any_basic_error := retained_basic_info(artifact, any_value.type)
	testing.expect_value(t, any_basic_error, Error.None)
	testing.expect_value(t, any_basic.typed, target.Basic_Kind.Int)
}

@(test)
retained_assignment_accepts_nil_for_proven_nilable_types :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "nil", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}},
		{kind = .EOF, span = {1, 3, 3}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 1}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	nil_type, _ := retained_untyped_basic(artifact, .Nil)
	integer, _ := retained_typed_basic(artifact, .Int)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	any_type, _ := retained_typed_basic(artifact, .Any)
	pointer, _ := artifact_pointer(artifact, integer)
	slice, _ := artifact_slice(artifact, integer)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	value := Retained_Operand{mode = .Value, type = nil_type, provenance = {2, nodes[1].span}}
	for example in ([?]struct {destination, converted: Type_ID}{
		{pointer, nil_type}, {slice, nil_type}, {raw, raw}, {any_type, nil_type},
	}) {
		report: Uncovered_Report
		result, error := retained_check_assignment(input, value, example.destination, "return statement", false, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.type, example.converted)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.provenance, value.provenance)
	}
	for destination in ([2]Type_ID{0, integer}) {
		report: Uncovered_Report
		_, error := retained_check_assignment(input, value, destination, "return statement", false, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
