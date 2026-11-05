package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

@(test)
retained_entry_uses_only_initial_package_members :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	initial, _ := artifact_scope(artifact, universe, .Package)
	other, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, initial, .File)
	_, _ = artifact_symbol(artifact, "main", other, .Procedure, 0, false, {2, 0, 4})
	_, _ = artifact_symbol(artifact, "main", file, .Procedure, 0, true, {1, 25, 29})
	messages: [2]diagnostic.Message
	sink := Retained_Diagnostic_Sink{messages = messages[:]}
	first := source.Span{1, 7, 14}
	error := retained_check_missing_entry(checker, initial, first, {}, &sink)
	testing.expect_value(t, error, Error.None)
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].primary, source.Span{1, 7, 7})
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, messages[0].message, "Undefined entry point procedure 'main'")
	_, _ = artifact_symbol(artifact, "main", initial, .Procedure, 0, false, {1, 40, 44})
	error = retained_check_missing_entry(checker, initial, first, {}, &sink)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, sink.message_count, 1)
}

@(test)
retained_entry_honors_policy_and_capacity :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	span := source.Span{1, 0, 7}
	testing.expect_value(t, retained_check_missing_entry(checker, pkg, span, {no_entry_point = true}, nil), Error.None)
	testing.expect_value(t, retained_check_missing_entry(checker, universe, span, {}, nil), Error.Invalid_Scope)
	testing.expect_value(t, retained_check_missing_entry(checker, pkg, span, {}, nil), Error.Invalid_Value)
	sink := Retained_Diagnostic_Sink{}
	testing.expect_value(t, retained_check_missing_entry(checker, pkg, span, {}, &sink), Error.Exhausted)
	testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_missing_entry_grows_empty_diagnostic_sink :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	sink := Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena)}
	error := retained_check_missing_entry(checker, pkg, {1, 7, 14}, {}, &sink)
	if !testing.expect_value(t, error, Error.None) {return}
	if !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, sink.error_count, 1)
	testing.expect_value(t, sink.messages[0].primary, source.Span{1, 7, 7})
	testing.expect_value(t, sink.messages[0].message, "Undefined entry point procedure 'main'")
}

// Reference: m3decl_reserved_entry and m3decl_reserved_entry_no_entry.
@(test)
retained_reserved_entry_checks_only_initial_global_entities :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	initial, _ := artifact_scope(artifact, universe, .Package)
	other, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, initial, .File)
	local, _ := artifact_scope(artifact, file, .Procedure)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	for example in ([?]struct{scope: Scope_ID, name: string, kind: Symbol_Kind, reserved: bool}{
		{initial, "main", .Constant, true},
		{file, "main", .Variable, true},
		{other, "main", .Constant, false},
		{local, "main", .Constant, false},
		{initial, "other", .Constant, false},
		{initial, "main", .Procedure, false},
	}) {
		symbol, symbol_error := artifact_symbol(artifact, example.name, example.scope, example.kind, 0, false, {1, 14, 18})
		if !testing.expect_value(t, symbol_error, Error.None) {return}
		before := sink.message_count
		reserved, error := retained_check_reserved_entry(checker, initial, symbol, &sink)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, reserved, example.reserved)
		testing.expect_value(t, sink.message_count, before + int(example.reserved))
		if example.reserved {
			testing.expect_value(t, messages[before].message, "'main' is reserved as the entry point procedure in the initial scope")
			testing.expect_value(t, messages[before].primary, source.Span{1, 14, 18})
			testing.expect_value(t, messages[before].severity, diagnostic.Severity.Error)
		}
	}
	constant, _ := artifact_symbol(artifact, "main", initial, .Constant, 0, false, {1, 14, 18})
	_, absent_error := retained_check_reserved_entry(checker, initial, constant, nil)
	testing.expect_value(t, absent_error, Error.Invalid_Value)
	_, capacity_error := retained_check_reserved_entry(checker, initial, constant, &sink)
	testing.expect_value(t, capacity_error, Error.Exhausted)
	testing.expect_value(t, sink.message_count, 2)
	library, _ := artifact_symbol(artifact, "main", initial, .Library_Name, 0, false, {1, 14, 18})
	_, uncovered := retained_check_reserved_entry(checker, initial, library, &sink)
	testing.expect_value(t, uncovered, Error.Uncovered_Construct)
}

// Reference: m3decl_entry_signature and m3decl_entry_calling_convention.
@(test)
retained_entry_signature_checks_policy_and_diagnostic_order :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "main", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 4}},
		{kind = .EOF, span = {1, 4, 4}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 1}},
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
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	local, _ := artifact_scope(artifact, file, .Procedure)
	main, _ := artifact_symbol(artifact, "main", file, .Procedure, 0, true, {1, 0, 4})
	other, _ := artifact_symbol(artifact, "other", pkg, .Procedure, 0, false, {1, 0, 4})
	local_main, _ := artifact_symbol(artifact, "main", local, .Procedure, 0, false, {1, 0, 4})
	integer, _ := retained_typed_basic(artifact, .Int)
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	for example in ([?]struct{
		parameters: int, result: bool, convention: string, bedrock, runtime, no_entry, valid: bool, message: string,
	}{
		{0, false, "", false, false, false, true, ""},
		{1, false, "", false, false, false, false, "Procedure type of 'main' was expected to be 'proc()', got proc(int)"},
		{0, true, "", false, false, false, false, "Procedure type of 'main' was expected to be 'proc()', got proc() -> int"},
		{1, true, "c", false, false, false, false, "Procedure type of 'main' was expected to be 'proc()', got proc \"cdecl\" (int) -> int"},
		{0, false, "contextless", false, false, false, false, "Procedure 'main' cannot have a custom calling convention"},
		{0, false, "contextless", true, false, false, true, ""},
		{0, false, "c", true, false, false, false, "Procedure 'main' cannot have a custom calling convention beyond \"odin\" and \"contextless\" with '-bedrock'"},
		{1, false, "", false, true, false, true, ""},
		{1, false, "", false, false, true, true, ""},
	}) {
		result_type := integer if example.result else Type_ID(0)
		signature, signature_error := retained_test_proc(artifact, integer, result_type, example.convention, example.parameters)
		if !testing.expect_value(t, signature_error, Error.None) {return}
		sink.message_count, sink.text_count = 0, 0
		input.options.no_entry_point = example.no_entry
		valid, error := retained_check_entry_signature(input, main, signature, example.runtime, example.bedrock, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, valid, example.valid)
		testing.expect_value(t, sink.message_count, int(!example.valid))
		if !example.valid {
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].message, example.message)
		}
	}
	bad, _ := retained_test_proc(artifact, integer, 0, "", 1)
	input.options.no_entry_point = false
	valid, other_error := retained_check_entry_signature(input, other, bad, false, false, &report)
	testing.expect(t, valid)
	testing.expect_value(t, other_error, Error.None)
	_, local_error := retained_check_entry_signature(input, local_main, bad, false, false, &report)
	testing.expect_value(t, local_error, Error.Uncovered_Construct)
	input.diagnostics = nil
	_, sink_error := retained_check_entry_signature(input, main, bad, false, false, &report)
	testing.expect_value(t, sink_error, Error.Uncovered_Construct)
	pointer, _ := artifact_pointer(artifact, integer)
	complex_signature, _ := retained_test_proc(artifact, pointer, 0, "", 1)
	input.diagnostics = &sink
	_, complex_error := retained_check_entry_signature(input, main, complex_signature, false, false, &report)
	testing.expect_value(t, complex_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_total, u64(3))
}
