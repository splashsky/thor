package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(private="package")
poly_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

// Builds one polymorphic parameter display. Tests supply literal
// spellings since drivers render them.
@(private="package")
poly_param :: proc(name: string, pattern: Type_ID, spelling: string) -> Poly_Param {
	return Poly_Param{name = name, pattern = pattern, spelling = spelling}
}

@(test)
poly_results_accept_declared_variables :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, poly_error := artifact_poly(artifact, "T")
	testing.expect_value(t, poly_error, Error.None)
	if i32 == 0 || poly == 0 {
		return
	}
	diagnostics: poly_case
	declared := [?]Type_ID{poly}
	found, check_error := check_poly_result(artifact, declared[:], poly, {}, {}, false, scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_results_reject_undeclared_variables :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	poly_t, _ := artifact_poly(artifact, "T")
	poly_e, _ := artifact_poly(artifact, "E")
	if poly_t == 0 || poly_e == 0 {
		return
	}
	diagnostics: poly_case
	declared := [?]Type_ID{poly_t}
	found, check_error := check_poly_result(artifact, declared[:], poly_e, {}, {}, false, scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Undeclared polymorphic parameter 'E' in return type")
	testing.expect_value(t, len(diagnostics.messages[0].labels), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_results_label_previous_declarations :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	poly_t, _ := artifact_poly(artifact, "T")
	other_t, _ := artifact_poly(artifact, "T")
	if poly_t == 0 || other_t == 0 {
		return
	}
	diagnostics: poly_case
	declared := [?]Type_ID{poly_t}
	prev := source.Span{file = 1, start = 20, end = 22}
	found, check_error := check_poly_result(artifact, declared[:], other_t, {}, prev, true, scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Undeclared polymorphic parameter 'T' in return type")
	testing.expect_value(t, len(diagnostics.messages[0].labels), 1)
	testing.expect_value(t, diagnostics.messages[0].labels[0].message, "Declared here.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_variables_distinguish_declarations :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	first, first_error := artifact_poly(artifact, "T")
	second, second_error := artifact_poly(artifact, "T")
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	if first == 0 || second == 0 {
		return
	}
	testing.expect(t, first != second)
	equal, equal_error := types_equal(artifact, first, second)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, false)
	name, name_error := poly_name(artifact, first)
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, name, "T")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_variables_reject_empty_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	_, empty_error := artifact_poly(artifact, "")
	testing.expect_value(t, empty_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_infer_from_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, found, made_error := check_poly_call(artifact, "identity", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	made_info, made_info_error := type_info(artifact, made.type)
	testing.expect_value(t, made_info_error, Error.None)
	testing.expect(t, made_info.kind == .Integer)
	testing.expect(t, made_info.bits == 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_prefer_first_inference :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T"), poly_param("y", poly, "$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{
		call_int_arg(t, artifact, "1"),
		{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}, spelling = `"hi"`, folded = `"hi"`},
	}
	_, found, check_error := check_poly_call(artifact, "pair", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, `Cannot convert '"hi"' to 'int' from 'untyped string', got "hi"`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_missing_with_poly_spelling :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T"), poly_param("y", i32, "i32")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{name = "y", value = Operand{constant = operator_const(t, artifact, 0, "2")}}}
	_, found, check_error := check_poly_call(artifact, "p2", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Parameter 'x' of type '$T' is missing in procedure call")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_uninferred_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	param := poly_param("x", poly, "$T")
	param.has_default = true
	param.default = Operand{constant = operator_const(t, artifact, 0, "1")}
	params := [?]Poly_Param{param}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	_, found, check_error := check_poly_call(artifact, "withdefault", params[:], variables[:], poly, nil, nil, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot infer the polymorphic type '$T' from this argument")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tname the type explicitly (e.g. 'T{...}'), or determine '$T' from another argument")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_too_many_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || f32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = f32}}, call_int_arg(t, artifact, "1")}
	_, found, check_error := check_poly_call(artifact, "identity", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Too many arguments for 'identity', expected 1 arguments, got 2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_match_specializations :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly_t, _ := artifact_poly(artifact, "T")
	poly_e, _ := artifact_poly(artifact, "E")
	slice_e, _ := artifact_slice(artifact, poly_e)
	slice_int, _ := artifact_slice(artifact, i32)
	if i32 == 0 || poly_t == 0 || poly_e == 0 || slice_e == 0 || slice_int == 0 {
		return
	}
	param := poly_param("s", poly_t, "$T")
	param.spec = slice_e
	param.spec_spelling = "[]$E"
	params := [?]Poly_Param{param}
	variables := [?]Type_ID{poly_t, poly_e}
	good_diagnostics: poly_case
	good_args := [?]Call_Argument{{value = Operand{type = slice_int}}}
	good_made, good_found, good_error := check_poly_call(artifact, "first", params[:], variables[:], poly_e, nil, good_args[:], {}, call_description(), scratch, good_diagnostics.messages[:], good_diagnostics.labels[:], good_diagnostics.text[:])
	testing.expect_value(t, good_error, Error.None)
	testing.expect_value(t, good_found, 0)
	testing.expect_value(t, good_made.type, i32)
	bad_diagnostics: poly_case
	bad_args := [?]Call_Argument{{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}, spelling = `"hi"`, folded = `"hi"`}}
	_, bad_found, bad_error := check_poly_call(artifact, "first", params[:], variables[:], poly_e, nil, bad_args[:], {}, call_description(), scratch, bad_diagnostics.messages[:], bad_diagnostics.labels[:], bad_diagnostics.text[:])
	testing.expect_value(t, bad_error, Error.None)
	testing.expect_value(t, bad_found, 1)
	testing.expect_value(t, bad_diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, bad_diagnostics.messages[0].message, "Argument's type 'untyped string' does not satisfy the polymorphic constraint '[]$E'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_check_where_clauses :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T")}
	variables := [?]Type_ID{poly}
	definitions := [?]string{"T :: f64;"}
	wheres := [?]Poly_Where{{spelling = "size_of(T) == 4", verdict = .Fails, definitions = definitions[:], caller = "test.odin(8:7)"}}
	diagnostics: poly_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_poly_call(artifact, "only_ints", params[:], variables[:], poly, wheres[:], args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "'where' clause evaluated to false:")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 4)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tsize_of(T) == 4")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tWith the following definitions:")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\t\tT :: f64;")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "test.odin(8:7) at caller location")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_malformed_where_clauses :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T")}
	variables := [?]Type_ID{poly}
	wheres := [?]Poly_Where{{spelling = "4", verdict = .Malformed, caller = "test.odin(7:10)"}}
	diagnostics: poly_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_poly_call(artifact, "badw", params[:], variables[:], poly, wheres[:], args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "'where' clauses expect a constant boolean evaluation")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "test.odin(7:10) at caller location")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_accept_holding_where_clauses :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	if i32 == 0 || poly == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("x", poly, "$T")}
	variables := [?]Type_ID{poly}
	wheres := [?]Poly_Where{{spelling = "size_of(T) == 4", verdict = .Holds}}
	diagnostics: poly_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, found, made_error := check_poly_call(artifact, "only_ints", params[:], variables[:], poly, wheres[:], args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	made_info, made_info_error := type_info(artifact, made.type)
	testing.expect_value(t, made_info_error, Error.None)
	testing.expect(t, made_info.kind == .Integer)
	testing.expect(t, made_info.bits == 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_answer_substituted_results :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	poly, _ := artifact_poly(artifact, "T")
	pointer, _ := artifact_pointer(artifact, poly)
	pointer_int, _ := artifact_pointer(artifact, i32)
	if i32 == 0 || poly == 0 || pointer == 0 || pointer_int == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("p", pointer, "^$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = pointer_int}}}
	made, found, made_error := check_poly_call(artifact, "deref", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_substitutes_nested_patterns :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	poly_t, _ := artifact_poly(artifact, "T")
	poly_e, _ := artifact_poly(artifact, "E")
	pointer_t, _ := artifact_pointer(artifact, poly_t)
	pointer_int, _ := artifact_pointer(artifact, i32)
	if i32 == 0 || f64 == 0 || poly_t == 0 || poly_e == 0 || pointer_t == 0 || pointer_int == 0 {
		return
	}
	variables := [?]Type_ID{poly_t, poly_e}
	types := [?]Type_ID{i32, 0}
	made, made_error := substitute_poly(artifact, pointer_t, variables[:], types[:], 0)
	testing.expect_value(t, made_error, Error.None)
	equal, equal_error := types_equal(artifact, made, pointer_int)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
	kept, kept_error := substitute_poly(artifact, poly_e, variables[:], types[:], 0)
	testing.expect_value(t, kept_error, Error.None)
	testing.expect_value(t, kept, poly_e)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_accept_matching_array_lengths :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	dyn := operator_int(t, artifact, true, 0)
	poly, _ := artifact_poly(artifact, "T")
	array_pattern, _ := artifact_array(artifact, poly, 2)
	array_arg, _ := artifact_array(artifact, dyn, 2)
	if dyn == 0 || poly == 0 || array_pattern == 0 || array_arg == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("a", array_pattern, "[2]$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = array_arg}}}
	made, found, made_error := check_poly_call(artifact, "first", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, dyn)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_array_length_mismatch :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	dyn := operator_int(t, artifact, true, 0)
	poly, _ := artifact_poly(artifact, "T")
	array_pattern, _ := artifact_array(artifact, poly, 2)
	array_arg, _ := artifact_array(artifact, dyn, 3)
	if dyn == 0 || poly == 0 || array_pattern == 0 || array_arg == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("a", array_pattern, "[2]$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = array_arg}}}
	_, found, check_error := check_poly_call(artifact, "take_two", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot determine polymorphic type from parameter: '[3]int' to '[2]$T'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_spec_array_length_mismatch :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	dyn := operator_int(t, artifact, true, 0)
	poly_t, _ := artifact_poly(artifact, "T")
	poly_e, _ := artifact_poly(artifact, "E")
	array_spec, _ := artifact_array(artifact, poly_e, 2)
	array_arg, _ := artifact_array(artifact, dyn, 3)
	if dyn == 0 || poly_t == 0 || poly_e == 0 || array_spec == 0 || array_arg == 0 {
		return
	}
	param := poly_param("a", poly_t, "$T")
	param.spec = array_spec
	param.spec_spelling = "[2]$E"
	params := [?]Poly_Param{param}
	variables := [?]Type_ID{poly_t, poly_e}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = array_arg}}}
	_, found, check_error := check_poly_call(artifact, "get", params[:], variables[:], poly_e, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Argument's type '[3]int' does not satisfy the polymorphic constraint '[2]$E'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poly_calls_reject_nested_array_length_mismatch :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	dyn := operator_int(t, artifact, true, 0)
	poly, _ := artifact_poly(artifact, "T")
	inner_pattern, _ := artifact_array(artifact, poly, 3)
	array_pattern, _ := artifact_array(artifact, inner_pattern, 2)
	inner_arg, _ := artifact_array(artifact, dyn, 4)
	array_arg, _ := artifact_array(artifact, inner_arg, 2)
	if dyn == 0 || poly == 0 || array_pattern == 0 || array_arg == 0 {
		return
	}
	params := [?]Poly_Param{poly_param("a", array_pattern, "[2][3]$T")}
	variables := [?]Type_ID{poly}
	diagnostics: poly_case
	args := [?]Call_Argument{{value = Operand{type = array_arg}}}
	_, found, check_error := check_poly_call(artifact, "first", params[:], variables[:], poly, nil, args[:], {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM024")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot determine polymorphic type from parameter: '[2][4]int' to '[2][3]$T'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
