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
			default_error := artifact_param_default(artifact, symbol, value)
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
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'\n\tThe maximum value that can be represented by 'u8' is '255'")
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
	made, found, made_error := check_call_group(artifact, "mix", members[:], pair[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	single_diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	if half == 0 {
		return
	}
	single := [?]Call_Argument{{value = Operand{constant = half}}}
	single_made, single_found, single_error := check_call_group(artifact, "mix", members[:], single[:], {}, {}, call_description(), scratch, single_diagnostics.messages[:], single_diagnostics.labels[:], single_diagnostics.text[:])
	testing.expect_value(t, single_error, Error.None)
	testing.expect_value(t, single_found, 0)
	testing.expect_value(t, single_made.type, f64)
	miss_diagnostics: call_case
	miss := [?]Call_Argument{{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}, spelling = `"hi"`, folded = `"hi"`}}
	_, miss_found, miss_error := check_call_group(artifact, "mix", members[:], miss[:], {}, {}, call_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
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
	_, found, check_error := check_call_group(artifact, "tie", members[:], pair[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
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
	_, found, check_error := check_call_group(artifact, "solo", members[:], many[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	_, found, check_error := check_call_group(artifact, "empty", nil, one[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'empty' that match with the given arguments.")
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], fraction[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments.")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 5)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • untyped float")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\ttest.integer :: proc(a: i32) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\ttest.text :: proc(a: string) at test.odin(2:1)")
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], nil, {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments.")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 4)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tNo given arguments")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\ttest.integer :: proc(a: i32) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "\ttest.text :: proc(a: string) at test.odin(2:1)")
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments.")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 6)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t • q = untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\t • w = untyped integer")
	testing.expect_value(t, diagnostics.messages[0].notes[3], "Did you mean one of the following overloads?")
	testing.expect_value(t, diagnostics.messages[0].notes[4], "\ttest.integer :: proc(a: i32) at test.odin(1:1)")
	testing.expect_value(t, diagnostics.messages[0].notes[5], "\ttest.text :: proc(a: string) at test.odin(2:1)")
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], args[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments.")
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
	_, found, check_error := check_call_group(artifact, "mix", members[:], flag[:], {}, {}, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
