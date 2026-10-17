package semantic

import "../diagnostic"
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

// Builds a procedure group with one member symbol per type.
@(private="package")
call_group :: proc(t: ^testing.T, artifact: Artifact, name: string, member_names: []string, member_types: []Type_ID) -> Symbol_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	if root == 0 {
		return 0
	}
	group, group_error := artifact_symbol(artifact, name, root, .Procedure_Group, 0, false, {})
	if !testing.expect_value(t, group_error, Error.None) {
		return 0
	}
	if group == 0 {
		return 0
	}
	for member_name, i in member_names {
		member, member_error := artifact_symbol(artifact, member_name, root, .Procedure, member_types[i], false, {})
		if !testing.expect_value(t, member_error, Error.None) {
			return 0
		}
		if member == 0 {
			return 0
		}
		link_error := artifact_proc_group_member(artifact, group, member)
		if !testing.expect_value(t, link_error, Error.None) {
			return 0
		}
	}
	return group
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
	mix := call_group(t, artifact, "mix", {"ints", "floats"}, {ints, floats})
	if mix == 0 {
		return
	}
	diagnostics: call_case
	pair := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	made, found, made_error := check_call_group(artifact, mix, pair[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, made.type, i32)
	single_diagnostics: call_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	if half == 0 {
		return
	}
	single := [?]Call_Argument{{value = Operand{constant = half}}}
	single_made, single_found, single_error := check_call_group(artifact, mix, single[:], {}, nil, call_description(), scratch, single_diagnostics.messages[:], single_diagnostics.labels[:], single_diagnostics.text[:])
	testing.expect_value(t, single_error, Error.None)
	testing.expect_value(t, single_found, 0)
	testing.expect_value(t, single_made.type, f64)
	miss_diagnostics: call_case
	miss := [?]Call_Argument{{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}}}
	_, miss_found, miss_error := check_call_group(artifact, mix, miss[:], {}, nil, call_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_found, 1)
	testing.expect_value(t, miss_diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, miss_diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments.")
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
	tie := call_group(t, artifact, "tie", {"first", "second"}, {first, second})
	if tie == 0 {
		return
	}
	diagnostics: call_case
	pair := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2")}
	_, found, check_error := check_call_group(artifact, tie, pair[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'tie' that match with the given arguments.")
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
	solo := call_group(t, artifact, "solo", {"add"}, {add})
	if solo == 0 {
		return
	}
	diagnostics: call_case
	many := [?]Call_Argument{call_int_arg(t, artifact, "1"), call_int_arg(t, artifact, "2"), call_int_arg(t, artifact, "3")}
	_, found, check_error := check_call_group(artifact, solo, many[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	root, _ := artifact_scope(artifact, 0, .Package)
	empty, empty_error := artifact_symbol(artifact, "empty", root, .Procedure_Group, 0, false, {})
	testing.expect_value(t, empty_error, Error.None)
	if root == 0 || empty == 0 {
		return
	}
	diagnostics: call_case
	one := [?]Call_Argument{call_int_arg(t, artifact, "1")}
	_, found, check_error := check_call_group(artifact, empty, one[:], {}, nil, call_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM015")
	testing.expect_value(t, diagnostics.messages[0].message, "No procedures or ambiguous call for procedure group 'empty' that match with the given arguments.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
