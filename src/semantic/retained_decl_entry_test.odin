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
