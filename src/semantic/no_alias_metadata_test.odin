package semantic

import "core:testing"

@(test)
no_alias_parameter_metadata_is_owned_and_sealed :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	parameter, _ := artifact_symbol(artifact, "p", scope, .Variable, pointer, false, {})
	other, _ := artifact_symbol(artifact, "T", scope, .Type_Name, integer, false, {})
	testing.expect_value(t, artifact_mark_parameter_no_alias(artifact, other), Error.Invalid_Kind)
	testing.expect_value(t, artifact_mark_parameter_no_alias(artifact, parameter), Error.None)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, integer), Error.Invalid_Type)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, parameter, .Constant), Error.Invalid_Kind)
	info, err := symbol_info(artifact, parameter)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, info.no_alias, "parameter policy is retained")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, artifact_mark_parameter_no_alias(artifact, parameter), Error.Published)
}

@(test)
no_alias_retained_signature_preserves_policy :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	cstring, _ := retained_typed_basic(artifact, .CString16)
	for example in ([?]struct {name: string, type: Type_ID}{
		{"raw", raw}, {"cstring", cstring},
	}) {
		error := retained_proc_add(artifact, params, results, false, example.name, example.type, {}, no_alias = true)
		if !testing.expect_value(t, error, Error.None) {return}
		symbol := Symbol_ID(len((^Artifact_Data)(artifact).symbols))
		info, info_error := symbol_info(artifact, symbol)
		testing.expect_value(t, info_error, Error.None)
		testing.expect(t, info.no_alias)
	}
}
