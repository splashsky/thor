package semantic

import "core:testing"

@(test)
retained_runtime_entities_use_only_explicit_package :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	runtime, _ := artifact_scope(artifact, universe, .Package)
	other, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, other, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "Type_Info", other, .Type_Name, integer, false, {})
	_, _ = artifact_symbol(artifact, "Context", other, .Type_Name, integer, false, {})
	context_symbol, _ := artifact_symbol(artifact, "Context", runtime, .Constant, 0, false, {})
	type_symbol, _ := artifact_symbol(artifact, "Type_Info", runtime, .Constant, 0, false, {})
	helper, _ := artifact_symbol(artifact, "__type_info_of", runtime, .Constant, 0, false, {})
	abs, _ := artifact_symbol(artifact, "abs_complex64", runtime, .Procedure, 0, false, {})
	input := Retained_Check_Input{checker = checker}
	_, absent_scope := retained_runtime_entity(input, .Type_Info)
	testing.expect_value(t, absent_scope, Error.Unresolved)
	input.runtime_scope = file
	_, invalid_scope := retained_runtime_entity(input, .Type_Info)
	testing.expect_value(t, invalid_scope, Error.Invalid_Scope)
	input.runtime_scope = runtime
	found_context, context_error := retained_runtime_entity(input, .Context)
	testing.expect_value(t, context_error, Error.None)
	testing.expect_value(t, found_context, context_symbol)
	_, unresolved_context := retained_runtime_type(input, .Context)
	testing.expect_value(t, unresolved_context, Error.Unresolved)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, context_symbol, integer), Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, context_symbol, .Type_Name), Error.None)
	context_type, context_type_error := retained_runtime_type(input, .Context)
	testing.expect_value(t, context_type_error, Error.None)
	testing.expect_value(t, context_type, integer)
	found, found_error := retained_runtime_entity(input, .Type_Info)
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found, type_symbol)
	_, unresolved_type := retained_runtime_type(input, .Type_Info)
	testing.expect_value(t, unresolved_type, Error.Unresolved)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, type_symbol, integer), Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, type_symbol, .Type_Name), Error.None)
	actual_type, type_error := retained_runtime_type(input, .Type_Info)
	testing.expect_value(t, type_error, Error.None)
	testing.expect_value(t, actual_type, integer)
	found_helper, helper_error := retained_runtime_entity(input, .Type_Info_Of)
	testing.expect_value(t, helper_error, Error.None)
	testing.expect_value(t, found_helper, helper)
	found_abs, abs_error := retained_runtime_entity(input, .Abs_Complex64)
	testing.expect_value(t, abs_error, Error.None)
	testing.expect_value(t, found_abs, abs)
	for example in ([?]struct {name: string, identity: Retained_Runtime_Entity}{
		{"cstring_len", .CString_Len},
		{"cstring16_len", .CString16_Len},
		{"modti3", .Modti3},
		{"divti3", .Divti3},
		{"umodti3", .Umodti3},
		{"udivti3", .Udivti3},
	}) {
		_, _ = artifact_symbol(artifact, example.name, other, .Procedure, 0, false, {})
		_, missing_runtime := retained_runtime_entity(input, example.identity)
		testing.expect_value(t, missing_runtime, Error.Unresolved)
		symbol, _ := artifact_symbol(artifact, example.name, runtime, .Procedure, 0, false, {})
		actual, lookup_error := retained_runtime_entity(input, example.identity)
		testing.expect_value(t, lookup_error, Error.None)
		testing.expect_value(t, actual, symbol)
		_, not_type := retained_runtime_type(input, example.identity)
		testing.expect_value(t, not_type, Error.Invalid_Kind)
	}
	_, missing := retained_runtime_entity(input, .Type_Info_Union)
	testing.expect_value(t, missing, Error.Unresolved)
	_, bad_identity := retained_runtime_entity(input, .Invalid)
	testing.expect_value(t, bad_identity, Error.Invalid_Kind)
	_, non_type := retained_runtime_type(input, .Abs_Complex64)
	testing.expect_value(t, non_type, Error.Invalid_Kind)
	_, _ = artifact_symbol(artifact, "Type_Info", runtime, .Type_Name, integer, false, {})
	_, duplicate := retained_runtime_entity(input, .Type_Info)
	testing.expect_value(t, duplicate, Error.Invalid_Value)
}
