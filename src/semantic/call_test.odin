package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

@(private="package")
call_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
call_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

// Builds a procedure type with named parameters in order. An empty
// defaults entry means no default; otherwise it records an untyped
// integer default for that parameter. A zero result means void.
@(private="package")
call_proc :: proc(t: ^testing.T, artifact: Artifact, names: []string, types: []Type_ID, defaults: []string, result: Type_ID) -> Type_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	if root == 0 || params == 0 || results == 0 {
		return 0
	}
	for name, i in names {
		symbol, symbol_error := artifact_symbol(artifact, name, params, .Variable, types[i], false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {
			return 0
		}
		if symbol == 0 {
			return 0
		}
		if i < len(defaults) && defaults[i] != "" {
			value := operator_const(t, artifact, 0, defaults[i])
			if value == 0 {
				return 0
			}
			default_error := artifact_param_default(artifact, symbol, value, defaults[i])
			if !testing.expect_value(t, default_error, Error.None) {
				return 0
			}
		}
	}
	if result != 0 {
		_, symbol_error := artifact_symbol(artifact, "result", results, .Variable, result, false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {
			return 0
		}
	}
	id, proc_error := artifact_proc(artifact, params, results, "odin")
	if !testing.expect_value(t, proc_error, Error.None) {
		return 0
	}
	return id
}

// Builds one group member display. Tests supply literal signatures,
// locations, and parameter spellings since drivers render them.
@(private="package")
group_member :: proc(proc_type: Type_ID, name, qualified, signature, location: string, params: []string) -> Call_Group_Member {
	return Call_Group_Member{proc_type = proc_type, name = name, qualified = qualified, signature = signature, location = location, params = params}
}

@(private="package")
call_int_arg :: proc(t: ^testing.T, artifact: Artifact, text: string) -> Call_Argument {
	return Call_Argument{value = Operand{constant = operator_const(t, artifact, 0, text)}, spelling = text, folded = text}
}

// Builds one untyped string argument with quoted spelling and
// folding, mirroring source text.
@(private="package")
call_string_arg :: proc(t: ^testing.T, artifact: Artifact, text: string) -> Call_Argument {
	const := operator_string_const(t, artifact, 0, text)
	if const == 0 {
		return {}
	}
	quoted := make([]u8, len(text) + 2, context.allocator)
	if quoted == nil {
		return {}
	}
	quoted[0] = '"'
	copy(quoted[1:], text)
	quoted[len(quoted) - 1] = '"'
	folded := string(quoted)
	return Call_Argument{value = Operand{constant = const}, spelling = folded, folded = folded}
}

@(test)
calls_match_positional_and_named :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	if i32 == 0 || add == 0 {
		return
	}
	diagnostics: call_case
	positional := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	made, found, made_error := check_call(artifact, add, "add", positional[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	mixed := [?]Call_Argument{call_int_arg(t, artifact, "1"), {name = "b", value = Operand{constant = operator_const(t, artifact, 0, "2")}}}
	named_diagnostics: call_case
	mixed_made, mixed_found, mixed_error := check_call(artifact, add, "add", mixed[:], {}, nil, call_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 0)
	testing.expect_value(t, mixed_made.type, i32)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_arity_mismatches :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, 0)
	if i32 == 0 || add == 0 {
		return
	}
	diagnostics: call_case
	many := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, many_found, many_error := check_call(artifact, add, "add", many[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Too many arguments for 'add', expected 2 arguments, got 3")
	empty_diagnostics: call_case
	_, empty_found, empty_error := check_call(artifact, add, "add", nil, {}, nil, call_description(), scratch, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_found, 1)
	testing.expect_value(t, empty_diagnostics.messages[0].message, "Parameter 'a' of type 'i32' is missing in procedure call")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_count_results :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	if i32 == 0 || boolean == 0 {
		return
	}
	quiet := call_proc(t, artifact, {"x"}, {i32}, {}, 0)
	single := call_proc(t, artifact, {"x"}, {i32}, {}, i32)
	multi := call_proc(t, artifact, {"x"}, {i32}, {}, boolean)
	multi_info, multi_info_error := type_info(artifact, multi)
	if quiet == 0 || single == 0 || multi == 0 || multi_info_error != .None {
		return
	}
	second, second_error := artifact_symbol(artifact, "ok", multi_info.results, .Variable, boolean, false, {})
	if second == 0 || second_error != .None {
		return
	}
	void_count, void_error := proc_result_count(artifact, quiet)
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_count, 0)
	single_count, single_error := proc_result_count(artifact, single)
	testing.expect_value(t, single_error, Error.None)
	testing.expect_value(t, single_count, 1)
	multi_count, multi_error := proc_result_count(artifact, multi)
	testing.expect_value(t, multi_error, Error.None)
	testing.expect_value(t, multi_count, 2)
	_, plain_error := proc_result_count(artifact, i32)
	testing.expect_value(t, plain_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_fill_result_types :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	if i32 == 0 || boolean == 0 {
		return
	}
	quiet := call_proc(t, artifact, {"x"}, {i32}, {}, 0)
	multi := call_proc(t, artifact, {"x"}, {i32}, {}, boolean)
	multi_info, multi_info_error := type_info(artifact, multi)
	if quiet == 0 || multi == 0 || multi_info_error != .None {
		return
	}
	second, second_error := artifact_symbol(artifact, "ok", multi_info.results, .Variable, boolean, false, {})
	if second == 0 || second_error != .None {
		return
	}
	types: [4]Type_ID
	filled, fill_error := proc_result_types(artifact, multi, types[:])
	testing.expect_value(t, fill_error, Error.None)
	testing.expect_value(t, filled, 2)
	testing.expect_value(t, types[0], boolean)
	testing.expect_value(t, types[1], boolean)
	empty: [4]Type_ID
	void_filled, void_error := proc_result_types(artifact, quiet, empty[:])
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_filled, 0)
	small: [1]Type_ID
	_, small_error := proc_result_types(artifact, multi, small[:])
	testing.expect_value(t, small_error, Error.Too_Large)
	_, plain_error := proc_result_types(artifact, i32, types[:])
	testing.expect_value(t, plain_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_report_result_use :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	span := source.Span{}
	void_case: call_case
	void_found, void_error := check_call_result_use(artifact, span, "nores", 0, void_case.messages[:], void_case.labels[:], void_case.text[:])
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_found, 1)
	testing.expect_value(t, void_case.messages[0].code, "SEM015")
	testing.expect_value(t, void_case.messages[0].message, "'nores' call does not return a value and cannot be used as a value")
	multi_case: call_case
	multi_found, multi_error := check_call_result_use(artifact, span, "pair", 3, multi_case.messages[:], multi_case.labels[:], multi_case.text[:])
	testing.expect_value(t, multi_error, Error.None)
	testing.expect_value(t, multi_found, 1)
	testing.expect_value(t, multi_case.messages[0].message, "3-valued expression found where single value expected")
	single_case: call_case
	single_found, single_error := check_call_result_use(artifact, span, "one", 1, single_case.messages[:], single_case.labels[:], single_case.text[:])
	testing.expect_value(t, single_error, Error.None)
	testing.expect_value(t, single_found, 0)
	unary_case: call_case
	unary_found, unary_error := check_void_unary_use(artifact, span, "-nores", unary_case.messages[:], unary_case.labels[:], unary_case.text[:])
	testing.expect_value(t, unary_error, Error.None)
	testing.expect_value(t, unary_found, 1)
	testing.expect_value(t, unary_case.messages[0].message, "Expression has no value '-nores'")
	compound_case: call_case
	compound_found, compound_error := check_void_compound_use(artifact, span, "nores", compound_case.messages[:], compound_case.labels[:], compound_case.text[:])
	testing.expect_value(t, compound_error, Error.None)
	testing.expect_value(t, compound_found, 1)
	testing.expect_value(t, compound_case.messages[0].message, "'nores' used as a value")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_suppress_converts_on_overflow :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	take := call_proc(t, artifact, {"x"}, {i32}, {}, i32)
	if i32 == 0 || take == 0 {
		return
	}
	diagnostics: call_case
	word := Call_Argument{value = Operand{constant = operator_string_const(t, artifact, 0, "s")}, spelling = "\"s\"", folded = "\"s\""}
	extra := [?]Call_Argument{word, call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	_, found, check_error := check_call(artifact, take, "take", extra[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Too many arguments for 'take', expected 1 arguments, got 3")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_span_binding_and_value_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	take := call_proc(t, artifact, {"x"}, {i32}, {}, 0)
	if i32 == 0 || take == 0 {
		return
	}
	diagnostics: call_case
	whole := source.Span{0, 25, 33}
	part := source.Span{0, 30, 33}
	unknown := [?]Call_Argument{{name = "y", value = Operand{constant = operator_const(t, artifact, 0, "1")}, span = part, arg_span = whole}}
	_, unknown_found, unknown_error := check_call(artifact, take, "take", unknown[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, unknown_error, Error.None)
	testing.expect_value(t, unknown_found, 2)
	testing.expect_value(t, diagnostics.messages[0].message, "No parameter named 'y' for this procedure type")
	testing.expect_value(t, diagnostics.messages[0].primary, whole)
	value_diagnostics: call_case
	word := Call_Argument{name = "x", value = Operand{constant = operator_string_const(t, artifact, 0, "s")}, spelling = "\"s\"", folded = "\"s\"", span = part, arg_span = whole}
	named := [?]Call_Argument{word}
	_, value_found, value_error := check_call(artifact, take, "take", named[:], {}, nil, call_description(), scratch, value_diagnostics.messages[:], value_diagnostics.labels[:], value_diagnostics.text[:])
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value_found, 1)
	testing.expect_value(t, value_diagnostics.messages[0].primary, part)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_bad_named_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, 0)
	if i32 == 0 || add == 0 {
		return
	}
	diagnostics: call_case
	unknown := [?]Call_Argument{{name = "c", value = Operand{constant = operator_const(t, artifact, 0, "1")}}}
	_, unknown_found, unknown_error := check_call(artifact, add, "add", unknown[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, unknown_error, Error.None)
	testing.expect_value(t, unknown_found, 2)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No parameter named 'c' for this procedure type")
	testing.expect_value(t, diagnostics.messages[1].message, "Parameter 'a' of type 'i32' is missing in procedure call")
	duplicate_diagnostics: call_case
	duplicate := [?]Call_Argument{call_int_arg(t, artifact, "1"), {name = "a", value = Operand{constant = operator_const(t, artifact, 0, "2")}}}
	_, duplicate_found, duplicate_error := check_call(artifact, add, "add", duplicate[:], {}, nil, call_description(), scratch, duplicate_diagnostics.messages[:], duplicate_diagnostics.labels[:], duplicate_diagnostics.text[:])
	testing.expect_value(t, duplicate_error, Error.None)
	testing.expect_value(t, duplicate_found, 2)
	testing.expect_value(t, duplicate_diagnostics.messages[0].message, "Duplicate parameter 'a' in procedure call")
	testing.expect_value(t, duplicate_diagnostics.messages[1].message, "Parameter 'b' of type 'i32' is missing in procedure call")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_convert_union_goals :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	// A fitting value concludes with the goal type.
	diagnostics: call_case
	made, found, handled, make_error := check_union_convert(artifact, tagged, "U", Operand{constant = operator_const(t, artifact, 0, "1")}, "1", {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, make_error, Error.None)
	testing.expect_value(t, handled, true)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, tagged)
	// A rejected value reports the declaration shape.
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	miss_diagnostics: call_case
	_, miss_found, miss_handled, miss_error := check_union_convert(artifact, tagged, "U", Operand{constant = half}, "1.5", {}, call_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_handled, true)
	testing.expect_value(t, miss_found, 1)
	testing.expect_value(t, miss_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, miss_diagnostics.messages[0].message, "Cannot convert untyped value '1.5' to 'U' from 'untyped float'")
	// A typed mismatch stays unhandled for the cast path.
	f64, _ := artifact_float(artifact, 64)
	typed_diagnostics: call_case
	_, typed_found, typed_handled, typed_error := check_union_convert(artifact, tagged, "U", Operand{type = f64}, "y", {}, call_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_handled, false)
	testing.expect_value(t, typed_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_convert_untyped_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	u8 := operator_int(t, artifact, false, 8)
	f64, _ := artifact_float(artifact, 64)
	take_float := call_proc(t, artifact, {"x"}, {f64}, {}, 0)
	take_byte := call_proc(t, artifact, {"x"}, {u8}, {}, 0)
	if i32 == 0 || u8 == 0 || f64 == 0 || take_float == 0 || take_byte == 0 {
		return
	}
	diagnostics: call_case
	whole := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, found, made_error := check_call(artifact, take_float, "take", whole[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, Type_ID(0))
	wide_diagnostics: call_case
	wide := [?]Call_Argument{call_int_arg(t, artifact, "300")}
	_, wide_found, wide_error := check_call(artifact, take_byte, "take", wide[:], {}, nil, call_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, wide_diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	typed_diagnostics: call_case
	five := Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}
	typed := [?]Call_Argument{{value = five, spelling = "5"}}
	_, typed_found, typed_error := check_call(artifact, take_float, "take", typed[:], {}, nil, call_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in a procedure argument")
	runtime_diagnostics: call_case
	runtime := [?]Call_Argument{{value = Operand{type = i32}, spelling = "v"}}
	_, runtime_found, runtime_error := check_call(artifact, take_float, "take", runtime[:], {}, nil, call_description(), scratch, runtime_diagnostics.messages[:], runtime_diagnostics.labels[:], runtime_diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime_found, 1)
	testing.expect_value(t, runtime_diagnostics.messages[0].message, "Cannot assign value 'v' of type 'i32' to 'f64' in a procedure argument")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_failed_keep_result_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	take := call_proc(t, artifact, {"x"}, {f64}, {}, i32)
	if i32 == 0 || f64 == 0 || add == 0 || take == 0 {
		return
	}
	// Overflow collapses to an undetermined single value.
	overflow_diagnostics: call_case
	many := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	made, many_found, many_error := check_call(artifact, add, "add", many[:], {}, nil, call_description(), scratch, overflow_diagnostics.messages[:], overflow_diagnostics.labels[:], overflow_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, made.type, Type_ID(0))
	overflowed, binding_failed, trial_error := check_call_trial(artifact, add, "add", many[:], {}, call_description(), scratch, overflow_diagnostics.messages[:], overflow_diagnostics.labels[:], overflow_diagnostics.text[:])
	testing.expect_value(t, trial_error, Error.None)
	testing.expect_value(t, overflowed, true)
	testing.expect_value(t, binding_failed, true)
	// Missing arguments keep the declared result type.
	missing_diagnostics: call_case
	missing_made, missing_found, missing_error := check_call(artifact, add, "add", nil, {}, nil, call_description(), scratch, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 1)
	testing.expect_value(t, missing_made.type, i32)
	missing_overflowed, missing_binding, missing_trial_error := check_call_trial(artifact, add, "add", nil, {}, call_description(), scratch, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_trial_error, Error.None)
	testing.expect_value(t, missing_overflowed, false)
	testing.expect_value(t, missing_binding, true)
	// Conversion failures keep the declared result type too.
	conversion_diagnostics: call_case
	five := Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}
	converted := [?]Call_Argument{{value = five, spelling = "5"}}
	conversion_made, conversion_found, conversion_error := check_call(artifact, take, "take", converted[:], {}, nil, call_description(), scratch, conversion_diagnostics.messages[:], conversion_diagnostics.labels[:], conversion_diagnostics.text[:])
	testing.expect_value(t, conversion_error, Error.None)
	testing.expect_value(t, conversion_found, 1)
	testing.expect_value(t, conversion_made.type, i32)
	conversion_overflowed, conversion_binding, conversion_trial_error := check_call_trial(artifact, take, "take", converted[:], {}, call_description(), scratch, conversion_diagnostics.messages[:], conversion_diagnostics.labels[:], conversion_diagnostics.text[:])
	testing.expect_value(t, conversion_trial_error, Error.None)
	testing.expect_value(t, conversion_overflowed, false)
	testing.expect_value(t, conversion_binding, false)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_render_stubbed_goal_invalid_type :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	stub := call_proc(t, artifact, {"x"}, {Type_ID(0)}, {}, 0)
	if stub == 0 {
		return
	}
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	diagnostics: call_case
	_, found, check_error := check_call(artifact, stub, "take", args[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value '1' of type 'untyped integer' to 'invalid type' in a procedure argument")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_enum_and_fraction_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	color := operator_enum(t, artifact, "0", "2")
	take_color := call_proc(t, artifact, {"hue"}, {color}, {}, 0)
	take_int := call_proc(t, artifact, {"x"}, {i32}, {}, 0)
	if i32 == 0 || color == 0 || take_color == 0 || take_int == 0 {
		return
	}
	diagnostics: call_case
	raw := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_call(artifact, take_color, "take", raw[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'the operand type' from 'untyped integer'")
	fraction_diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Call_Argument{{value = Operand{constant = half}, spelling = "1.5"}}
	_, fraction_found, fraction_error := check_call(artifact, take_int, "take", fraction[:], {}, nil, call_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "'1.5' truncated to 'i32', got 3.0/2")
	named_diagnostics: call_case
	five := [?]Call_Argument{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "C", folded = "5"}}
	goals := [?]string{"Color"}
	_, named_found, named_error := check_call(artifact, take_color, "take", five[:], {}, goals[:], call_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "Cannot convert untyped value 'C' to 'Color' from 'untyped integer'")
	pretty_diagnostics: call_case
	ratio := [?]Call_Argument{{value = Operand{constant = half}, spelling = "3.0 / 2", folded = "3.0/2"}}
	_, pretty_found, pretty_error := check_call(artifact, take_int, "take", ratio[:], {}, nil, call_description(), scratch, pretty_diagnostics.messages[:], pretty_diagnostics.labels[:], pretty_diagnostics.text[:])
	testing.expect_value(t, pretty_error, Error.None)
	testing.expect_value(t, pretty_found, 1)
	testing.expect_value(t, pretty_diagnostics.messages[0].message, "'3.0 / 2' truncated to 'i32', got 3.0/2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_accept_whole_floats :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	take_int := call_proc(t, artifact, {"x"}, {i32}, {}, 0)
	if i32 == 0 || take_int == 0 {
		return
	}
	diagnostics: call_case
	four, _ := artifact_constant_rational(artifact, 0, "4/2")
	whole := [?]Call_Argument{{value = Operand{constant = four}, spelling = "4.0/2", folded = "4/2"}}
	_, found, check_error := check_call(artifact, take_int, "take", whole[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_fill_parameter_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	greet := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {"", "7"}, 0)
	if i32 == 0 || greet == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_call(artifact, greet, "greet", one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	empty_diagnostics: call_case
	_, empty_found, empty_error := check_call(artifact, greet, "greet", nil, {}, nil, call_description(), scratch, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_found, 1)
	testing.expect_value(t, empty_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, empty_diagnostics.messages[0].message, "Parameter 'a' of type 'i32' is missing in procedure call")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_report_multiple_violations :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, 0)
	if i32 == 0 || add == 0 {
		return
	}
	diagnostics: call_case
	bad := [?]Call_Argument{{name = "a", value = Operand{constant = operator_const(t, artifact, 0, "1")}}, {name = "c", value = Operand{constant = operator_const(t, artifact, 0, "2")}}}
	_, found, check_error := check_call(artifact, add, "add", bad[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No parameter named 'c' for this procedure type")
	testing.expect_value(t, diagnostics.messages[1].message, "Parameter 'b' of type 'i32' is missing in procedure call")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_non_procedures :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_call(artifact, i32, "x", one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot call a non-procedure value.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
callees_report_typed_non_procedures :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: call_case
	found, check_error := check_call_callee(artifact, "x", i32, 0, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot call a non-procedure: 'x' of type 'i32'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
callees_report_untyped_constants_by_domain :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	made := operator_const(t, artifact, 0, "1")
	if i32 == 0 || made == 0 {
		return
	}
	diagnostics: call_case
	found, check_error := check_call_callee(artifact, "C", i32, made, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot call a non-procedure: 'C' of type 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_resolve_best_overload :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	string_type := operator_string(t, artifact)
	ints := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	floats := call_proc(t, artifact, {"x"}, {f64}, {}, f64)
	if i32 == 0 || f64 == 0 || string_type == 0 || ints == 0 || floats == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(ints, "ints", "test.ints", "proc(a, b: i32) -> i32", "test.odin(1:1)", {"i32", "i32"}),
		group_member(floats, "floats", "test.floats", "proc(x: f64) -> f64", "test.odin(2:1)", {"f64"}),
	}
	diagnostics: call_case
	pair := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	made, won, _, found, made_error := check_call_group(artifact, "mix", members[:], pair[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	testing.expect_value(t, won, ints)
	single_diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	if half == 0 {
		return
	}
	single := [?]Call_Argument{{value = Operand{constant = half}}}
	single_made, single_won, _, single_found, single_error := check_call_group(artifact, "mix", members[:], single[:], {}, {}, call_description(), scratch, single_diagnostics.messages[:], single_diagnostics.labels[:], single_diagnostics.text[:])
	testing.expect_value(t, single_error, Error.None)
	testing.expect_value(t, single_found, 0)
	testing.expect_value(t, single_made.type, f64)
	testing.expect_value(t, single_won, floats)
	miss_diagnostics: call_case
	miss := [?]Call_Argument{{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}, spelling = `"hi"`, folded = `"hi"`}}
	_, miss_won, _, miss_found, miss_error := check_call_group(artifact, "mix", members[:], miss[:], {}, {}, call_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_won, floats)
	testing.expect_value(t, miss_found, 1)
	testing.expect_value(t, miss_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, miss_diagnostics.messages[0].message, `Cannot convert '"hi"' to 'f64' from 'untyped string', got "hi"`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_reject_ambiguous_overloads :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	i64 := operator_int(t, artifact, true, 64)
	first := call_proc(t, artifact, {"a", "b"}, {i32, i64}, {}, 0)
	second := call_proc(t, artifact, {"a", "b"}, {i64, i32}, {}, 0)
	if i32 == 0 || i64 == 0 || first == 0 || second == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(first, "first", "test.first", "proc(a: i32, b: i64)", "test.odin(1:1)", {"i32", "i64"}),
		group_member(second, "second", "test.second", "proc(a: i64, b: i32)", "test.odin(2:1)", {"i64", "i32"}),
	}
	diagnostics: call_case
	pair := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	_, tied_won, _, found, check_error := check_call_group(artifact, "tie", members[:], pair[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, tied_won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Ambiguous procedure group call 'tie' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\t • untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\tfirst :: proc(a: i32, b: i64) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\tsecond :: proc(a: i64, b: i32) at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_surface_single_member_errors :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, 0)
	if i32 == 0 || add == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(add, "add", "test.add", "proc(a, b: i32)", "test.odin(1:1)", {"i32", "i32"}),
	}
	diagnostics: call_case
	many := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, _, _, found, check_error := check_call_group(artifact, "solo", members[:], many[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Too many arguments for 'solo', expected 2 arguments, got 3")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_reject_empty_groups :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, empty_won, _, found, check_error := check_call_group(artifact, "empty", nil, one[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, empty_won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'empty' that match with the given arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_surface_close_bool_winner :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	integer := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || integer == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(integer, "integer", "test.integer", "proc(a: i32)", "test.odin(1:1)", {"i32"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	flag := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_reject_close_bool_tie :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	i64 := operator_int(t, artifact, true, 64)
	narrow := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	wide := call_proc(t, artifact, {"a"}, {i64}, {}, 0)
	if i32 == 0 || i64 == 0 || narrow == 0 || wide == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(narrow, "narrow", "test.narrow", "proc(a: i32)", "test.odin(1:1)", {"i32"}),
		group_member(wide, "wide", "test.wide", "proc(a: i64)", "test.odin(2:1)", {"i64"}),
	}
	diagnostics: call_case
	flag := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Ambiguous procedure group call 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 4)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • untyped bool")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\tnarrow :: proc(a: i32) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\twide :: proc(a: i64) at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_reject_hard_tie_without_match :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	integer := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || integer == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(integer, "integer", "test.integer", "proc(a: i32)", "test.odin(1:1)", {"i32"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "9/2")
	if half == 0 {
		return
	}
	fraction := [?]Call_Argument{{value = Operand{constant = half}, spelling = "4.5", folded = "9/2"}}
	_, hard_won, _, found, check_error := check_call_group(artifact, "mix", members[:], fraction[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, hard_won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • untyped float")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\ttest.integer :: proc(a: i32)    at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\ttest.text    :: proc(a: string) at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_surface_binding_survivor_error :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	pair := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || pair == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(pair, "pair", "test.pair", "proc(a, b: i32)", "test.odin(1:1)", {"i32", "i32"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	flag := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert 'true' to 'string' from 'untyped bool', got true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_report_no_given_arguments :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	integer := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || integer == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(integer, "integer", "test.integer", "proc(a: i32)", "test.odin(1:1)", {"i32"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	_, nil_won, _, found, check_error := check_call_group(artifact, "mix", members[:], nil, {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, nil_won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 4)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tNo given arguments")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\ttest.integer :: proc(a: i32)    at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\ttest.text    :: proc(a: string) at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_empty_members_report_no_match :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	empty: [0]Call_Group_Member
	_, _, _, found, check_error := check_call_group(artifact, "mix", empty[:], one[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • untyped integer")
	bare_diagnostics: call_case
	_, _, _, bare_found, bare_error := check_call_group(artifact, "mix", empty[:], nil, {}, {}, call_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:])
	testing.expect_value(t, bare_error, Error.None)
	testing.expect_value(t, bare_found, 1)
	testing.expect_value(t, len(bare_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, bare_diagnostics.messages[0].notes[0], "\tNo given arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_render_candidate_signatures :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	i64 := operator_int(t, artifact, true, 64)
	boolean := operator_bool(t, artifact)
	if i32 == 0 || i64 == 0 || boolean == 0 {
		return
	}
	pair := call_proc(t, artifact, {"a", "b"}, {i32, i64}, {}, 0)
	single := call_proc(t, artifact, {"a"}, {i32}, {}, i32)
	blank := call_proc(t, artifact, {"", ""}, {boolean, i32}, {}, 0)
	if pair == 0 || single == 0 || blank == 0 {
		return
	}
	rendered, rendered_ok := render_group_signature(artifact, pair, call_description(), scratch)
	testing.expect_value(t, rendered_ok, true)
	testing.expect_value(t, rendered, "proc(a: i32, b: i64)")
	with_result, result_ok := render_group_signature(artifact, single, call_description(), scratch)
	testing.expect_value(t, result_ok, true)
	testing.expect_value(t, with_result, "proc(a: i32) -> i32")
	unnamed, unnamed_ok := render_group_signature(artifact, blank, call_description(), scratch)
	testing.expect_value(t, unnamed_ok, true)
	testing.expect_value(t, unnamed, "proc(bool, i32)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_render_named_results_parenthesized :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	if root == 0 || params == 0 || results == 0 {
		return
	}
	argument, argument_error := artifact_symbol(artifact, "a", params, .Variable, i32, false, {})
	if argument_error != .None || argument == 0 {
		return
	}
	named, named_error := artifact_symbol(artifact, "x", results, .Variable, i32, false, source.Span{1, 1, 2})
	if named_error != .None || named == 0 {
		return
	}
	id, proc_error := artifact_proc(artifact, params, results, "odin")
	if proc_error != .None || id == 0 {
		return
	}
	rendered, rendered_ok := render_group_signature(artifact, id, call_description(), scratch)
	testing.expect_value(t, rendered_ok, true)
	testing.expect_value(t, rendered, "proc(a: i32) -> (x: i32)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_render_composite_and_defaulted_signatures :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	wide := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	if wide == 0 {
		return
	}
	wide_rendered, wide_ok := render_group_signature(artifact, wide, call_description(), scratch)
	testing.expect_value(t, wide_ok, true)
	testing.expect_value(t, wide_rendered, "proc(a: [4]i32) -> i32")
	narrow := call_proc(t, artifact, {"a"}, {i32}, {"5"}, 0)
	if narrow == 0 {
		return
	}
	narrow_rendered, narrow_ok := render_group_signature(artifact, narrow, call_description(), scratch)
	testing.expect_value(t, narrow_ok, true)
	testing.expect_value(t, narrow_rendered, "proc(a: i32 = 5)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_splat_untyped_into_fixed_arrays :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	take := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	if take == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, found, made_error := check_call(artifact, take, "take", one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	str_diagnostics: call_case
	str_const := operator_string_const(t, artifact, 0, "s")
	if str_const == 0 {
		return
	}
	str_arg := [?]Call_Argument{{value = Operand{constant = str_const}, spelling = `"s"`, folded = `"s"`}}
	_, str_found, str_error := check_call(artifact, take, "take", str_arg[:], {}, nil, call_description(), scratch, str_diagnostics.messages[:], str_diagnostics.labels[:], str_diagnostics.text[:])
	testing.expect_value(t, str_error, Error.None)
	testing.expect_value(t, str_found, 1)
	testing.expect_value(t, str_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, str_diagnostics.messages[0].message, `Cannot convert untyped value '"s"' to '[4]i32' from 'untyped string'`)
	half_diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	if half == 0 {
		return
	}
	half_arg := [?]Call_Argument{{value = Operand{constant = half}, spelling = "1.5", folded = "3/2"}}
	_, half_found, half_error := check_call(artifact, take, "take", half_arg[:], {}, nil, call_description(), scratch, half_diagnostics.messages[:], half_diagnostics.labels[:], half_diagnostics.text[:])
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, half_found, 1)
	testing.expect_value(t, half_diagnostics.messages[0].message, `Cannot convert untyped value '1.5' to '[4]i32' from 'untyped float'`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_splat_typed_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i16 := operator_int(t, artifact, true, 16)
	i32 := operator_int(t, artifact, true, 32)
	if i16 == 0 || i32 == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	take := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	if take == 0 {
		return
	}
	diagnostics: call_case
	five := Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}
	typed := [?]Call_Argument{{value = five, spelling = "v"}}
	made, found, made_error := check_call(artifact, take, "take", typed[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	whole_diagnostics: call_case
	whole := [?]Call_Argument{{value = Operand{type = array}, spelling = "v"}}
	whole_made, whole_found, whole_error := check_call(artifact, take, "take", whole[:], {}, nil, call_description(), scratch, whole_diagnostics.messages[:], whole_diagnostics.labels[:], whole_diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_found, 0)
	testing.expect_value(t, whole_made.type, i32)
	narrow_diagnostics: call_case
	small := Operand{type = i16, constant = operator_const(t, artifact, i16, "5")}
	narrow := [?]Call_Argument{{value = small, spelling = "v"}}
	_, narrow_found, narrow_error := check_call(artifact, take, "take", narrow[:], {}, nil, call_description(), scratch, narrow_diagnostics.messages[:], narrow_diagnostics.labels[:], narrow_diagnostics.text[:])
	testing.expect_value(t, narrow_error, Error.None)
	testing.expect_value(t, narrow_found, 1)
	testing.expect_value(t, narrow_diagnostics.messages[0].message, `Cannot assign value 'v' of type 'i16' to '[4]i32' in a procedure argument`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_slice_splat :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	slice, slice_error := artifact_slice(artifact, i32)
	if slice_error != .None || slice == 0 {
		return
	}
	take := call_proc(t, artifact, {"a"}, {slice}, {}, i32)
	if take == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, made_error := check_call(artifact, take, "take", one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, `Cannot convert untyped value '1' to '[]i32' from 'untyped integer'`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_filter_untryable_first_params :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	wide := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, string_type)
	if wide == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(wide, "wide", "test.wide", "proc(a: [4]i32) -> i32", "test.odin(1:1)", nil),
		group_member(text, "text", "test.text", "proc(a: string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, won, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 6)
	testing.expect_value(t, diagnostics.messages[0].notes[5], "\ttest.text :: proc(a: string) -> string at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_filter_exact_first_param :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	wide := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, string_type)
	if wide == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(wide, "wide", "test.wide", "proc(a: [4]i32) -> i32", "test.odin(1:1)", nil),
		group_member(text, "text", "test.text", "proc(a: string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{{value = Operand{type = array}, spelling = "v"}, call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	_, won, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 6)
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • [4]i32")
	testing.expect_value(t, diagnostics.messages[0].notes[5], "\ttest.wide :: proc(a: [4]i32) -> i32 at test.odin(1:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_filter_falls_back_to_all :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	four, four_error := artifact_array(artifact, i32, 4)
	two, two_error := artifact_array(artifact, string_type, 2)
	if four_error != .None || two_error != .None || four == 0 || two == 0 {
		return
	}
	first := call_proc(t, artifact, {"a"}, {four}, {}, i32)
	second := call_proc(t, artifact, {"a"}, {two}, {}, string_type)
	if first == 0 || second == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(first, "first", "test.first", "proc(a: [4]i32) -> i32", "test.odin(1:1)", nil),
		group_member(second, "second", "test.second", "proc(a: [2]string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, won, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 7)
	testing.expect_value(t, diagnostics.messages[0].notes[5], "\ttest.first  :: proc(a: [4]i32) -> i32       at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[6], "\ttest.second :: proc(a: [2]string) -> string at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_splat_winner_answers_element_result :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	array, array_error := artifact_array(artifact, i32, 4)
	if array_error != .None || array == 0 {
		return
	}
	wide := call_proc(t, artifact, {"a"}, {array}, {}, i32)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, string_type)
	if wide == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(wide, "wide", "test.wide", "proc(a: [4]i32) -> i32", "test.odin(1:1)", nil),
		group_member(text, "text", "test.text", "proc(a: string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, won, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, wide)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_generic_clean_loses_to_concrete :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	exact := call_proc(t, artifact, {"a"}, {i32}, {}, i32)
	if exact == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(exact, "exact", "test.exact", "proc(a: i32) -> i32", "test.odin(1:1)", nil),
		group_member(0, "poly", "test.poly", "proc(a: $T) -> T", "test.odin(2:1)", nil),
	}
	members[1].generic = .Clean
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	made, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, exact)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_generic_clean_wins_index :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	pair := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	if pair == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(pair, "pair", "test.pair", "proc(a: i32, b: i32) -> i32", "test.odin(1:1)", nil),
		group_member(0, "poly", "test.poly", "proc(a: $T, b: $U) -> T", "test.odin(2:1)", nil),
	}
	members[1].generic = .Clean
	diagnostics: call_case
	args := [?]Call_Argument{call_string_arg(t, artifact, "s"), call_string_arg(t, artifact, "s")}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, 1)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_generic_failed_forces_no_match :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	pair := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	if pair == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(pair, "pair", "test.pair", "proc(a: i32, b: i32) -> i32", "test.odin(1:1)", nil),
		group_member(0, "poly", "test.poly", "proc(a: $T, b: i32) -> T", "test.odin(2:1)", nil),
	}
	members[1].generic = .Failed
	diagnostics: call_case
	args := [?]Call_Argument{call_string_arg(t, artifact, "s"), call_string_arg(t, artifact, "s")}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_generic_recheck_wins_alone :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	single := call_proc(t, artifact, {"a"}, {i32}, {}, i32)
	if single == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(single, "single", "test.single", "proc(a: i32) -> i32", "test.odin(1:1)", nil),
		group_member(0, "poly", "test.poly", "proc(a: $T) -> T", "test.odin(2:1)", nil),
	}
	members[1].generic = .Failed
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, 1)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_two_hard_failures_no_match :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	first := call_proc(t, artifact, {"a", "b"}, {i32, i32}, {}, i32)
	second := call_proc(t, artifact, {"a", "b"}, {i32, string_type}, {}, i32)
	if first == 0 || second == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(first, "first", "test.first", "proc(a: i32, b: i32) -> i32", "test.odin(1:1)", nil),
		group_member(second, "second", "test.second", "proc(a: i32, b: string) -> i32", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{call_string_arg(t, artifact, "s"), call_string_arg(t, artifact, "s")}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_pointer_splat :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, i32)
	if link_error != .None || link == 0 {
		return
	}
	take := call_proc(t, artifact, {"a"}, {link}, {}, i32)
	if take == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, made_error := check_call(artifact, take, "take", one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, `Cannot convert untyped value '1' to '^i32' from 'untyped integer'`)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_suggest_pointer_address :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	if i32 == 0 || string_type == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, i32)
	if link_error != .None || link == 0 {
		return
	}
	pointed := call_proc(t, artifact, {"a"}, {link}, {}, i32)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, string_type)
	if pointed == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(pointed, "pointed", "test.pointed", "proc(a: ^i32) -> i32", "test.odin(1:1)", nil),
		group_member(text, "text", "test.text", "proc(a: string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "mismatched argument #1 in call to 'mix'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t\tmix(&1, 2, 3)")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "Did you mean one of the following overloads?")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_suggest_pointer_second :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, int_type)
	if link_error != .None || link == 0 {
		return
	}
	first := call_proc(t, artifact, {"a", "x"}, {int_type, link}, {}, int_type)
	second := call_proc(t, artifact, {"a", "x"}, {int_type, string_type}, {}, int_type)
	if first == 0 || second == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(first, "first", "test.first", "proc(a: int, x: ^int) -> int", "test.odin(1:1)", nil),
		group_member(second, "second", "test.second", "proc(a: int, x: string) -> int", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{
		{value = Operand{type = int_type}, spelling = "i", folded = "i"},
		{value = Operand{type = int_type}, spelling = "j", folded = "j"},
	}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "mismatched argument #2 in call to 'mix'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t\tmix(i, &j)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_suggest_pointer_named_kept :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, int_type)
	if link_error != .None || link == 0 {
		return
	}
	first := call_proc(t, artifact, {"x", "y"}, {link, int_type}, {}, int_type)
	second := call_proc(t, artifact, {"x", "y"}, {string_type, int_type}, {}, int_type)
	if first == 0 || second == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(first, "first", "test.first", "proc(x: ^int, y: int) -> int", "test.odin(1:1)", nil),
		group_member(second, "second", "test.second", "proc(x: string, y: int) -> int", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{
		{value = Operand{type = int_type}, spelling = "i", folded = "i"},
		{name = "y", value = Operand{type = int_type}, spelling = "j", folded = "j"},
	}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "mismatched argument #1 in call to 'mix'")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t\tmix(&i, y = j)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_pointer_suggestion_matrix :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	f32, float_error := artifact_float(artifact, 32)
	f64, float64_error := artifact_float(artifact, 64)
	if int_type == 0 || i32 == 0 || boolean == 0 || string_type == 0 || f32 == 0 || f64 == 0 {
		return
	}
	if !testing.expect_value(t, float_error, Error.None) {
		return
	}
	if !testing.expect_value(t, float64_error, Error.None) {
		return
	}
	distinct_int, distinct_error := artifact_distinct(artifact, int_type)
	if !testing.expect_value(t, distinct_error, Error.None) {
		return
	}
	link_int, link_int_error := artifact_pointer(artifact, int_type)
	link_i32, link_i32_error := artifact_pointer(artifact, i32)
	link_bool, link_bool_error := artifact_pointer(artifact, boolean)
	link_string, link_string_error := artifact_pointer(artifact, string_type)
	link_f32, link_f32_error := artifact_pointer(artifact, f32)
	link_f64, link_f64_error := artifact_pointer(artifact, f64)
	if link_int == 0 || link_i32 == 0 || link_bool == 0 || link_string == 0 || link_f32 == 0 || link_f64 == 0 {
		return
	}
	if !testing.expect_value(t, link_int_error, Error.None) {
		return
	}
	if !testing.expect_value(t, link_i32_error, Error.None) {
		return
	}
	if !testing.expect_value(t, link_bool_error, Error.None) {
		return
	}
	if !testing.expect_value(t, link_string_error, Error.None) {
		return
	}
	if !testing.expect_value(t, link_f32_error, Error.None) {
		return
	}
	if !testing.expect_value(t, link_f64_error, Error.None) {
		return
	}
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	whole, _ := artifact_constant_rational(artifact, 0, "4/2")
	Example :: struct {
		arg:     Call_Argument,
		elems:   [2]Type_ID,
		count:   int,
		want:    int,
	}
	examples := [?]Example{
		// Typed arguments match pointer elements by identity.
		{arg = {value = Operand{type = int_type}, spelling = "v"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = 0},
		{arg = {value = Operand{type = i32}, spelling = "v"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = -1},
		{arg = {value = Operand{type = distinct_int}, spelling = "v"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = -1},
		{arg = {value = Operand{type = int_type, constant = operator_const(t, artifact, int_type, "5")}, spelling = "c"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = 0},
		// Untyped integers convert exactly toward numeric elements.
		{arg = call_int_arg(t, artifact, "42"), elems = [2]Type_ID{link_i32, 0}, count = 1, want = 0},
		{arg = call_int_arg(t, artifact, "42"), elems = [2]Type_ID{link_f32, link_string}, count = 2, want = 0},
		{arg = call_int_arg(t, artifact, "42"), elems = [2]Type_ID{link_string, link_bool}, count = 2, want = -1},
		// Whole floats convert; fractional floats do not.
		{arg = {value = Operand{constant = half}, spelling = "1.5", folded = "1.5"}, elems = [2]Type_ID{link_f64, 0}, count = 1, want = 0},
		{arg = {value = Operand{constant = half}, spelling = "1.5", folded = "1.5"}, elems = [2]Type_ID{link_int, link_string}, count = 2, want = -1},
		{arg = {value = Operand{constant = whole}, spelling = "2.0", folded = "2.0"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = 0},
		// Untyped bools match bool and integer elements only.
		{arg = {value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = 0},
		{arg = {value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}, elems = [2]Type_ID{link_bool, 0}, count = 1, want = 0},
		{arg = {value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}, elems = [2]Type_ID{link_f64, link_string}, count = 2, want = -1},
		// Untyped strings match string elements only.
		{arg = call_string_arg(t, artifact, "hi"), elems = [2]Type_ID{link_string, 0}, count = 1, want = 0},
		{arg = call_string_arg(t, artifact, "hi"), elems = [2]Type_ID{link_int, link_f64}, count = 2, want = -1},
		// Named and unevaluated arguments never suggest.
		{arg = {name = "x", value = Operand{type = int_type}, spelling = "v"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = -1},
		{arg = {value = Operand{}, spelling = "&42"}, elems = [2]Type_ID{link_int, 0}, count = 1, want = -1},
	}
	for example in examples {
		members: [2]Call_Group_Member
		for i in 0..<example.count {
			take := call_proc(t, artifact, {"a"}, {example.elems[i]}, {}, example.elems[i])
			if take == 0 {
				return
			}
			members[i] = group_member(take, "take", "test.take", "proc", "test.odin(1:1)", nil)
		}
		args := [?]Call_Argument{example.arg}
		got := group_pointer_suggestion(artifact, members[:example.count], args[:], call_description(), scratch)
		testing.expect_value(t, got, example.want)
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_omit_unevaluated_bullets :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, int_type)
	if link_error != .None || link == 0 {
		return
	}
	pointed := call_proc(t, artifact, {"a"}, {link}, {}, int_type)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, string_type)
	if pointed == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(pointed, "pointed", "test.pointed", "proc(a: ^int) -> int", "test.odin(1:1)", nil),
		group_member(text, "text", "test.text", "proc(a: string) -> string", "test.odin(2:1)", nil),
	}
	diagnostics: call_case
	args := [?]Call_Argument{{value = Operand{}, spelling = "&42", folded = "&42"}}
	_, won, generic, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, won, 0)
	testing.expect_value(t, generic, -1)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_hint_pointer_address :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	link, link_error := artifact_pointer(artifact, i32)
	if link_error != .None || link == 0 {
		return
	}
	take := call_proc(t, artifact, {"a"}, {link}, {}, i32)
	if take == 0 {
		return
	}
	variable := [?]Call_Argument{{value = Operand{type = i32}, spelling = "v", folded = "v", addressable = true}}
	diagnostics: call_case
	_, found, check_error := check_call(artifact, take, "take", variable[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'v' of type 'i32' to '^i32' in a procedure argument")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean `&v`")
	// Constants name the same type but never hint.
	held := [?]Call_Argument{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "c", folded = "c", addressable = true}}
	held_diagnostics: call_case
	_, held_found, held_error := check_call(artifact, take, "take", held[:], {}, nil, call_description(), scratch, held_diagnostics.messages[:], held_diagnostics.labels[:], held_diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, held_found, 1)
	testing.expect_value(t, len(held_diagnostics.messages[0].notes), 0)
	// Unvouched shapes name the same type but never hint.
	shaped := [?]Call_Argument{{value = Operand{type = i32}, spelling = "get()", folded = "get()"}}
	shaped_diagnostics: call_case
	_, shaped_found, shaped_error := check_call(artifact, take, "take", shaped[:], {}, nil, call_description(), scratch, shaped_diagnostics.messages[:], shaped_diagnostics.labels[:], shaped_diagnostics.text[:])
	testing.expect_value(t, shaped_error, Error.None)
	testing.expect_value(t, shaped_found, 1)
	testing.expect_value(t, len(shaped_diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_first_param_zero_answers_zero :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	param, param_error := group_first_param(artifact, 0)
	testing.expect_value(t, param_error, Error.None)
	testing.expect_value(t, param, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_name_named_argument_types :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	integer := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || integer == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(integer, "integer", "test.integer", "proc(a: i32)", "test.odin(1:1)", {"i32"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	args := [?]Call_Argument{
		{name = "q", value = Operand{constant = operator_const(t, artifact, 0, "1")}},
		{name = "w", value = Operand{constant = operator_const(t, artifact, 0, "2")}},
	}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 6)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • q = untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\t • w = untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\ttest.integer :: proc(a: i32)    at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[5], "\ttest.text    :: proc(a: string) at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_report_typed_argument_types :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	flag := call_proc(t, artifact, {"a"}, {boolean}, {}, 0)
	if i32 == 0 || boolean == 0 || string_type == 0 || text == 0 || flag == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(1:1)", {"string"}),
		group_member(flag, "flag", "test.flag", "proc(a: bool)", "test.odin(2:1)", {"bool"}),
	}
	diagnostics: call_case
	args := [?]Call_Argument{{value = Operand{type = i32}}}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • i32")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\ttest.text :: proc(a: string) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\ttest.flag :: proc(a: bool)   at test.odin(2:1)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
groups_accept_distinct_integer_bool :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	rune_type, rune_error := artifact_distinct(artifact, i32)
	testing.expect_value(t, rune_error, Error.None)
	integer := call_proc(t, artifact, {"a"}, {rune_type}, {}, 0)
	text := call_proc(t, artifact, {"a"}, {string_type}, {}, 0)
	if i32 == 0 || string_type == 0 || rune_type == 0 || integer == 0 || text == 0 {
		return
	}
	members := [?]Call_Group_Member{
		group_member(integer, "integer", "test.integer", "proc(a: rune)", "test.odin(1:1)", {"rune"}),
		group_member(text, "text", "test.text", "proc(a: string)", "test.odin(2:1)", {"string"}),
	}
	diagnostics: call_case
	flag := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, _, _, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'rune' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_generic_int_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	generic := operator_int(t, artifact, true, 0)
	small := operator_int(t, artifact, false, 8)
	take_small := call_proc(t, artifact, {"a"}, {small}, {}, 0)
	if generic == 0 || small == 0 || take_small == 0 {
		return
	}
	diagnostics: call_case
	args := [?]Call_Argument{{value = Operand{type = generic}, spelling = "y", folded = "y"}}
	_, found, check_error := check_call(artifact, take_small, "take", args[:], {}, {"u8"}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in a procedure argument")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_suggest_distinct_cast :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	made := declare_distinct(t, artifact, small)
	take_made := call_proc(t, artifact, {"a"}, {made}, {}, 0)
	if small == 0 || made == 0 || take_made == 0 {
		return
	}
	diagnostics: call_case
	args := [?]Call_Argument{{value = Operand{type = small}, spelling = "y", folded = "y"}}
	_, found, check_error := check_call(artifact, take_made, "take", args[:], {}, {"D"}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'D' in a procedure argument")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_reject_bool_to_integer_legacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	take_int := call_proc(t, artifact, {"a"}, {i32}, {}, 0)
	take_float := call_proc(t, artifact, {"a"}, {f64}, {}, 0)
	if i32 == 0 || f64 == 0 || take_int == 0 || take_float == 0 {
		return
	}
	int_diagnostics: call_case
	int_arg := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, int_found, int_error := check_call(artifact, take_int, "take", int_arg[:], {}, {"i32"}, call_description(), scratch, int_diagnostics.messages[:], int_diagnostics.labels[:], int_diagnostics.text[:])
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, int_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	float_diagnostics: call_case
	float_arg := [?]Call_Argument{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	_, float_found, float_error := check_call(artifact, take_float, "take", float_arg[:], {}, {"f64"}, call_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, float_diagnostics.messages[0].message, "Cannot convert 'true' to 'f64' from 'untyped bool', got true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
calls_suppress_expansion_siblings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	if i32 == 0 || boolean == 0 {
		return
	}
	pair := call_proc(t, artifact, {"x", "y"}, {i32, i32}, {}, i32)
	if pair == 0 {
		return
	}
	shared := source.Span{start = 1, end = 2}
	one := operator_const(t, artifact, i32, "1")
	args := [?]Call_Argument{
		{span = shared, arg_span = shared, value = Operand{type = i32, constant = one}, spelling = "1", folded = "1", poisoned = true},
		{span = shared, arg_span = shared, value = Operand{type = boolean}, spelling = "true", folded = "true"},
	}
	diagnostics: call_case
	_, found, check_error := check_call(artifact, pair, "pair", args[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	split_diagnostics: call_case
	split := [?]Call_Argument{
		{span = shared, arg_span = shared, value = Operand{type = i32, constant = one}, spelling = "1", folded = "1", poisoned = true},
		{span = source.Span{start = 3, end = 4}, arg_span = source.Span{start = 3, end = 4}, value = Operand{type = boolean}, spelling = "true", folded = "true"},
	}
	_, split_found, split_error := check_call(artifact, pair, "pair", split[:], {}, nil, call_description(), scratch, split_diagnostics.messages[:], split_diagnostics.labels[:], split_diagnostics.text[:])
	testing.expect_value(t, split_error, Error.None)
	testing.expect_value(t, split_found, 1)
	testing.expect_value(t, split_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
proc_param_types_counts_in_order :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	if root == 0 || params == 0 || results == 0 {
		return
	}
	if id, error := artifact_symbol(artifact, "a", params, .Variable, int_type, false, {}); id == 0 || error != .None {
		return
	}
	if id, error := artifact_symbol(artifact, "b", params, .Variable, int_type, false, {}); id == 0 || error != .None {
		return
	}
	made, made_error := artifact_proc(artifact, params, results, "\"c\"")
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	got: [4]Type_ID
	count, count_error := proc_param_types(artifact, made, got[:])
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, got[0], int_type)
	testing.expect_value(t, got[1], int_type)
	void_count, void_error := proc_result_count(artifact, made)
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_count, 0)
	_, non_error := proc_param_types(artifact, int_type, got[:])
	testing.expect(t, non_error != .None)
}
