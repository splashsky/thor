package semantic

import "core:testing"

@(test)
any_int_parameter_policy_validates_and_owns_type :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, scope, integer)
	distinct_enum, _ := artifact_distinct(artifact, enumeration)
	alias, _ := artifact_alias(artifact, distinct_enum)
	string_type, _ := artifact_type(artifact, .String)
	poly, _ := artifact_poly(artifact, "T")
	for id in ([?]Type_ID{integer, enumeration, distinct_enum, alias}) {
		valid, err := is_any_int_parameter_type(artifact, id)
		testing.expect_value(t, err, Error.None)
		testing.expect(t, valid, "integer and enum types are eligible")
	}
	for id in ([?]Type_ID{string_type, poly}) {
		valid, err := is_any_int_parameter_type(artifact, id)
		testing.expect_value(t, err, Error.None)
		testing.expect(t, !valid, "non-integer types are ineligible")
	}
	_, invalid := is_any_int_parameter_type(artifact, 0)
	testing.expect_value(t, invalid, Error.Invalid_Type)
	parameter, _ := artifact_symbol(artifact, "p", scope, .Variable, integer, false, {})
	bad, _ := artifact_symbol(artifact, "s", scope, .Variable, string_type, false, {})
	other, _ := artifact_symbol(artifact, "T", scope, .Type_Name, integer, false, {})
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, 0), Error.Invalid_Symbol)
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, bad), Error.Invalid_Type)
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, other), Error.Invalid_Kind)
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, parameter), Error.None)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, string_type), Error.Invalid_Type)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, alias), Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, parameter, .Constant), Error.Invalid_Kind)
	info, err := symbol_info(artifact, parameter)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, info.any_int, "parameter policy is retained")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, parameter), Error.Published)
}
