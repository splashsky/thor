package semantic

import "core:testing"

@(test)
any_int_call_policy_accepts_typed_integers_and_prefers_exact :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	u8_type, _ := artifact_integer(artifact, false, 8)
	float_type, _ := artifact_float(artifact, 32)
	enum_scope, _ := artifact_scope(artifact, root, .Block)
	enum_type, _ := artifact_enum(artifact, enum_scope, integer)
	parameter, _ := artifact_symbol(artifact, "x", params, .Variable, integer, false, {})
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, parameter), Error.None)
	wide, _ := artifact_proc(artifact, params, results, "odin")
	rendered, rendered_ok := render_group_signature(artifact, wide, call_description(), context.allocator)
	testing.expect(t, rendered_ok, "the candidate signature renders")
	testing.expect_value(t, rendered, "proc(#any_int x: int)")
	exact := call_proc(t, artifact, {"x"}, {u8_type}, {}, 0)
	for typ in ([?]Type_ID{integer, u8_type, enum_type}) {
		args := [?]Call_Argument{{value = Operand{type = typ}, spelling = "x"}}
		diagnostics: call_case
		_, found, err := check_call(artifact, wide, "f", args[:], {}, nil, call_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 0)
	}
	float_args := [?]Call_Argument{{value = Operand{type = float_type}, spelling = "x"}}
	float_diagnostics: call_case
	_, found, err := check_call(artifact, wide, "f", float_args[:], {}, nil, call_description(), context.allocator, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	enum_params, _ := artifact_scope(artifact, root, .Block)
	enum_parameter, _ := artifact_symbol(artifact, "e", enum_params, .Variable, enum_type, false, {})
	testing.expect_value(t, artifact_mark_parameter_any_int(artifact, enum_parameter), Error.None)
	enum_proc, _ := artifact_proc(artifact, enum_params, results, "odin")
	integer_args := [?]Call_Argument{{value = Operand{type = integer}, spelling = "x"}}
	enum_diagnostics: call_case
	_, enum_found, enum_error := check_call(artifact, enum_proc, "e", integer_args[:], {}, nil, call_description(), context.allocator, enum_diagnostics.messages[:], enum_diagnostics.labels[:], enum_diagnostics.text[:])
	testing.expect_value(t, enum_error, Error.None)
	testing.expect_value(t, enum_found, 1)
	args := [?]Call_Argument{{value = Operand{type = u8_type}, spelling = "x"}}
	members := [?]Call_Group_Member{group_member(wide, "f", "f", "", "", nil), group_member(exact, "g", "g", "", "", nil)}
	group_diagnostics: call_case
	_, winner, _, group_found, group_error := check_call_group(artifact, "h", members[:], args[:], {}, {}, call_description(), context.allocator, group_diagnostics.messages[:], group_diagnostics.labels[:], group_diagnostics.text[:])
	testing.expect_value(t, group_error, Error.None)
	testing.expect_value(t, group_found, 0)
	testing.expect_value(t, winner, exact)
}

@(test)
any_int_parameter_diagnostic_renders_specialization_and_checks_capacity :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	poly, _ := artifact_poly(artifact, "T")
	diagnostics: call_case
	count, err := check_any_int_parameter(artifact, poly, integer, {}, call_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "A parameter with '#any_int' must be an integer, got $T/int")
	_, invalid := check_any_int_parameter(artifact, poly, 999, {}, call_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, invalid, Error.Invalid_Type)
	_, exhausted := check_any_int_parameter(artifact, poly, 0, {}, call_description(), context.allocator, diagnostics.messages[:0], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
any_int_invalid_parameter_reports_source_findings :: proc(t: ^testing.T) {
	diagnostics: call_case
	count, err := check_any_int_invalid({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "A parameter with '#any_int' must be an integer, got invalid type")
	count, err = check_parameter_value_type("V", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "'V' used as a type when not a type")
	count, err = check_any_int_invalid_shape("[]invalid type", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "A parameter with '#any_int' must be an integer, got []invalid type")
	_, exhausted := check_any_int_invalid({}, diagnostics.messages[:0], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}
