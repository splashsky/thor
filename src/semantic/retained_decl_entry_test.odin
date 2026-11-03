package semantic

import "../diagnostic"
import "../source"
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
