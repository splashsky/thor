package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_context and m3expr_context_missing.
@(test)
retained_context_uses_explicit_availability_and_runtime_type :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "context context.x context.y", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Context, span = {1, 0, 7}},
		{kind = .Kw_Context, span = {1, 8, 15}, origin = 1},
		{kind = .Dot, span = {1, 15, 16}, origin = 2},
		{kind = .Identifier, span = {1, 16, 17}, origin = 3},
		{kind = .Kw_Context, span = {1, 18, 25}, origin = 4},
		{kind = .Dot, span = {1, 25, 26}, origin = 5},
		{kind = .Identifier, span = {1, 26, 27}, origin = 6},
		{kind = .EOF, span = {1, 27, 27}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 27}, tokens = {0, 8}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 1}},
		{kind = .Selector_Expression, parent = 1, span = {1, 8, 17}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 8, 15}, tokens = {1, 2}},
		{kind = .Operator, parent = 3, span = {1, 15, 16}, tokens = {2, 3}},
		{kind = .Name, parent = 3, span = {1, 16, 17}, tokens = {3, 4}},
		{kind = .Selector_Expression, parent = 1, span = {1, 18, 27}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 18, 25}, tokens = {4, 5}},
		{kind = .Operator, parent = 7, span = {1, 25, 26}, tokens = {5, 6}},
		{kind = .Name, parent = 7, span = {1, 26, 27}, tokens = {6, 7}},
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
	file, _ := artifact_scope(artifact, 0, .File)
	scope, _ := artifact_scope(artifact, file, .Procedure)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	signature, _ := retained_proc_type(artifact, params, results, "odin")
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	field, _ := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
	inner_members, _ := artifact_scope(artifact, 0, .Block)
	promoted, _ := artifact_symbol(artifact, "y", inner_members, .Variable, integer, false, {})
	inner, _ := retained_struct_type(artifact, inner_members)
	pointer, _ := artifact_pointer(artifact, inner)
	carrier, _ := artifact_symbol(artifact, "embedded", members, .Variable, pointer, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, members, carrier, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, members, context.allocator), Error.None)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		enclosing_procedure = signature, runtime_scope = runtime, diagnostics = &sink,
	}
	report: Uncovered_Report
	_, unknown_error := check_retained_expression(input, &report)
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.context_availability = .Available
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Context)
	testing.expect_value(t, value.type, context_type)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 7}})
	input.node = 3
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Context)
	testing.expect_value(t, value.type, integer)
	testing.expect_value(t, value.symbol, field)
	input.node = 7
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Variable)
	testing.expect_value(t, value.type, integer)
	testing.expect_value(t, value.symbol, promoted)
	input.node = 2
	input.runtime_scope = 0
	_, missing_runtime := check_retained_expression(input, &report)
	testing.expect_value(t, missing_runtime, Error.Uncovered_Construct)
	input.context_availability = .Unavailable
	_, unavailable_without_runtime := check_retained_expression(input, &report)
	testing.expect_value(t, unavailable_without_runtime, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.runtime_scope = runtime
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Context)
	testing.expect_value(t, sink.message_count, 1)
	testing.expect_value(t, messages[0].message, "'context' has not been defined within this scope")
	testing.expect_value(t, messages[0].primary, source.Span{1, 0, 7})
	input.enclosing_procedure = 0
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, 2)
	testing.expect_value(t, messages[1].message, "'context' is only allowed within procedures")
	input.diagnostics = nil
	_, missing_sink := check_retained_expression(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
}

// Reference: m3expr_context.
@(test)
retained_odin_calls_require_proven_context :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {return}
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	result_type, _ := retained_typed_basic(f.artifact, .Int)
	testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", result_type, {}), Error.None)
	procedure, _ := retained_proc_type(f.artifact, params, results, "odin")
	data := (^Retained_Checker_Data)(f.checker)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	_, symbol_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	testing.expect_value(t, symbol_error, Error.None)
	runtime, _ := artifact_scope(f.artifact, universe, .Package)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	context_type, _ := retained_struct_type(f.artifact, members)
	_, _ = artifact_symbol(f.artifact, "Context", runtime, .Type_Name, context_type, false, {})
	input := retained_builtin_test_input(&f)
	input.runtime_scope = runtime
	report: Uncovered_Report
	_, unknown := check_retained_expression(input, &report)
	testing.expect_value(t, unknown, Error.Uncovered_Construct)
	input.context_availability = .Unavailable
	_, unavailable := check_retained_expression(input, &report)
	testing.expect_value(t, unavailable, Error.Uncovered_Construct)
	input.context_availability = .Available
	input.runtime_scope = 0
	_, missing_runtime := check_retained_expression(input, &report)
	testing.expect_value(t, missing_runtime, Error.Uncovered_Construct)
	input.runtime_scope = runtime
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, result_type)
}
