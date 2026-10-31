package semantic

import "../diagnostic"
import "../target"
import "core:testing"

@(private="package")
sig_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
sig_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(test)
signatures_accept_plain_bindings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f64 == 0 {
		return
	}
	diagnostics: sig_case
	params := [?]Signature_Binding{{name = "a", type = i32}, {name = "b", type = i32}}
	results := [?]Signature_Binding{{name = "c", type = f64}}
	types := [?]Type_ID{0, 0, 0}
	found, check_error := check_signature(artifact, params[:], results[:], sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], i32)
	testing.expect_value(t, types[1], i32)
	testing.expect_value(t, types[2], f64)
	short_types := [?]Type_ID{0, 0}
	_, short_error := check_signature(artifact, params[:], results[:], sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], short_types[:])
	testing.expect_value(t, short_error, Error.Too_Small)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_convert_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	u8 := operator_int(t, artifact, false, 8)
	if int_type == 0 || i32 == 0 || u8 == 0 {
		return
	}
	diagnostics: sig_case
	wide := [?]Signature_Binding{{name = "x", type = u8, has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "300")}, default_spelling = "300", default_folded = "300"}}
	wide_types := [?]Type_ID{0}
	wide_found, wide_error := check_signature(artifact, wide[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], wide_types[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	fraction_diagnostics: sig_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Signature_Binding{{name = "x", type = i32, has_default = true, default = Operand{constant = half}, default_spelling = "1.5"}}
	fraction_types := [?]Type_ID{0}
	fraction_found, fraction_error := check_signature(artifact, fraction[:], nil, sig_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:], fraction_types[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "'1.5' truncated to 'i32', got 3.0/2")
	color := operator_enum(t, artifact, "0", "2")
	if color == 0 {
		return
	}
	hue_diagnostics: sig_case
	hue := [?]Signature_Binding{{name = "hue", type = color, type_spelling = "Color", has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "5")}, default_spelling = "C", default_folded = "5"}}
	hue_types := [?]Type_ID{0}
	hue_found, hue_error := check_signature(artifact, hue[:], nil, sig_description(), scratch, hue_diagnostics.messages[:], hue_diagnostics.labels[:], hue_diagnostics.text[:], hue_types[:])
	testing.expect_value(t, hue_error, Error.None)
	testing.expect_value(t, hue_found, 1)
	testing.expect_value(t, hue_diagnostics.messages[0].message, "Cannot convert untyped value 'C' to 'Color' from 'untyped integer'")
	typed_diagnostics: sig_case
	five := [?]Signature_Binding{{name = "x", type = u8, has_default = true, default = Operand{type = int_type}, default_name = "y", default_bare = true, default_spelling = "y"}}
	typed_types := [?]Type_ID{0}
	typed_found, typed_error := check_signature(artifact, five[:], nil, sig_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:], typed_types[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in parameter value")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_check_nil_and_aggregate_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	// Nil toward a plain goal reports the convert shape.
	diagnostics: sig_case
	nothing := [?]Signature_Binding{{name = "x", type = int_type, has_default = true, default_nil = true, default_spelling = "nil"}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, nothing[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	// Nil toward a pointer goal fits cleanly.
	reference, _ := artifact_pointer(artifact, int_type)
	if reference == 0 {
		return
	}
	clean_diagnostics: sig_case
	clean := [?]Signature_Binding{{name = "p", type = reference, has_default = true, default_nil = true, default_spelling = "nil"}}
	clean_types := [?]Type_ID{0}
	clean_found, clean_error := check_signature(artifact, clean[:], nil, sig_description(), scratch, clean_diagnostics.messages[:], clean_diagnostics.labels[:], clean_diagnostics.text[:], clean_types[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	// Untyped values toward aggregate goals take the head shape.
	root, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, root, .Block)
	made, _ := artifact_struct(artifact, members)
	if made == 0 || members == 0 {
		return
	}
	named, _ := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if named == 0 {
		return
	}
	goal_diagnostics: sig_case
	goal := [?]Signature_Binding{{name = "x", type = made, type_spelling = "S", has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "1")}, default_spelling = "1", default_folded = "1"}}
	goal_types := [?]Type_ID{0}
	goal_found, goal_error := check_signature(artifact, goal[:], nil, sig_description(), scratch, goal_diagnostics.messages[:], goal_diagnostics.labels[:], goal_diagnostics.text[:], goal_types[:])
	testing.expect_value(t, goal_error, Error.None)
	testing.expect_value(t, goal_found, 1)
	testing.expect_value(t, goal_diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, goal_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signature_parameter_default_reference_reports :: proc(t: ^testing.T) {
	diagnostics: sig_case
	found, err := check_parameter_default_reference({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Default parameter cannot be another parameter")
}

@(test)
signature_invalid_parameter_default_reports_operand :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: sig_case
	found, err := check_invalid_parameter_default(artifact, {}, true, {}, "nil", sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'nil' of type 'untyped nil' to 'invalid type' in parameter value")
	one := operator_const(t, artifact, 0, "1")
	integer_diagnostics: sig_case
	integer_found, integer_err := check_invalid_parameter_default(artifact, {constant = one}, false, {}, "1", sig_description(), context.allocator, integer_diagnostics.messages[:], integer_diagnostics.labels[:], integer_diagnostics.text[:])
	testing.expect_value(t, integer_err, Error.None)
	testing.expect_value(t, integer_found, 1)
	testing.expect_value(t, integer_diagnostics.messages[0].message, "Cannot assign value '1' of type 'untyped integer' to 'invalid type' in parameter value")
	empty: Artifact
	bad: sig_case
	bad_found, bad_error := check_invalid_parameter_default(empty, {}, true, {}, "nil", sig_description(), context.allocator, bad.messages[:], bad.labels[:], bad.text[:])
	testing.expect_value(t, bad_error, Error.Invalid_Artifact)
	testing.expect_value(t, bad_found, 0)
}

@(test)
signature_nil_inference_reports_capture_note :: proc(t: ^testing.T) {
	diagnostics: sig_case
	found, err := check_parameter_nil_inference({}, true, context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	if diagnostics.messages[0].notes != nil {defer delete(diagnostics.messages[0].notes, context.allocator)}
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot determine parameter type from a nil")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\t'#no_capture' does not currently do anything useful")}
	plain: sig_case
	plain_found, plain_err := check_parameter_nil_inference({}, false, context.allocator, plain.messages[:], plain.labels[:], plain.text[:])
	testing.expect_value(t, plain_err, Error.None)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, len(plain.messages[0].notes), 0)
}

@(test)
signature_untyped_default_names_multi_pointer :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_multi_pointer(artifact, integer)
	one := operator_const(t, artifact, 0, "1")
	params := [?]Signature_Binding{{type = pointer, type_spelling = "[^]int", has_default = true, default = {constant = one}, default_spelling = "1"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to '[^]int' from 'untyped integer'")
}

@(test)
signature_runtime_default_checks_conversion_first :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	params := [?]Signature_Binding{{type = boolean, has_default = true, default = {type = integer}, default_spelling = "q + 1"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'q + 1' of type 'int' to 'bool' in parameter value")
}

@(test)
signature_addressable_default_suggests_address :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	wrapped, _ := artifact_distinct(artifact, pointer)
	params := [?]Signature_Binding{{type = wrapped, type_spelling = "P", has_default = true, default = {type = integer}, default_bare = true, default_addressable = true, default_spelling = "x"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean `&x`")}
}

@(test)
signature_global_pointer_default_suggests_dereference :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	params := [?]Signature_Binding{{type = integer, has_default = true, default = {type = pointer}, default_bare = true, default_spelling = "x"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean `x^`")}
}

@(test)
signature_parameter_distinct_default_suggests_cast :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	wrapped, _ := artifact_distinct(artifact, integer)
	params := [?]Signature_Binding{{type = wrapped, type_spelling = "I", has_default = true, default = {type = integer}, default_bare = true, default_bare_param = true, default_spelling = "q"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type I")}
}

@(test)
signature_parameter_distinct_pointer_default_suggests_dereference :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	wrapped, _ := artifact_distinct(artifact, pointer)
	params := [?]Signature_Binding{{type = integer, has_default = true, default = {type = wrapped}, default_bare = true, default_bare_param = true, default_spelling = "q"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean `q^`")}
}

@(test)
signature_parameter_pointer_default_suggests_dereference :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	params := [?]Signature_Binding{{type = integer, has_default = true, default = {type = pointer}, default_bare = true, default_bare_param = true, default_spelling = "q"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean `q^`")}
}

@(test)
signature_parameter_default_checks_conversion_first :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	params := [?]Signature_Binding{{type = boolean, has_default = true, default = {type = integer}, default_bare = true, default_bare_param = true, default_spelling = "q"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'q' of type 'int' to 'bool' in parameter value")
}

@(test)
signature_boolean_default_names_integer_array_leaf :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	inner, _ := artifact_array(artifact, integer, 3)
	outer, _ := artifact_array(artifact, inner, 2)
	wrapped, _ := artifact_distinct(artifact, outer)
	value, _ := artifact_constant_boolean(artifact, 0, "false")
	params := [?]Signature_Binding{{type = wrapped, type_spelling = "D", has_default = true, default = {constant = value}, default_spelling = "false"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'false' to 'int' from 'untyped bool'")
}

@(test)
signature_zero_default_suggests_empty_string :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	word, _ := artifact_type(artifact, .String)
	zero := operator_const(t, artifact, 0, "0")
	params := [?]Signature_Binding{{type = word, type_spelling = "string", has_default = true, default = {constant = zero}, default_spelling = "0"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0' to 'string' from 'untyped integer', got 0 - Did you want '\"\"'?")
}

@(test)
signature_zero_default_suggests_nil_for_pointer :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	zero := operator_const(t, artifact, 0, "0")
	params := [?]Signature_Binding{{type = pointer, type_spelling = "^int", has_default = true, default = {constant = zero}, default_spelling = "0"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '0' to '^int' from 'untyped integer' - Did you want 'nil'?")
}

@(test)
signature_false_default_suggests_empty_literal_for_integer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	false_value, _ := artifact_constant_boolean(artifact, 0, "false")
	params := [?]Signature_Binding{{type = integer, has_default = true, default = {constant = false_value}, default_spelling = "false"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'false' to 'int' from 'untyped bool' - Did you want '{}'?")
}

@(test)
signature_false_result_default_suggests_empty_literal :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	false_value, _ := artifact_constant_boolean(artifact, 0, "false")
	params := [?]Signature_Binding{{type = integer, has_default = true, default = {type = boolean, constant = false_value, boolean_result = true}, default_spelling = "1 == 2"}}
	diagnostics: sig_case
	types_out: [1]Type_ID
	found, err := check_signature(artifact, params[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types_out[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	expected := "Cannot convert untyped value '1 == 2' to 'int' from 'untyped bool' - Did you want '{}'?"
	testing.expect_value(t, diagnostics.messages[0].message, expected)
}

@(test)
signatures_reject_parameter_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: sig_case
	self := [?]Signature_Binding{{name = "b", type = int_type, has_default = true, default = Operand{type = int_type}, default_name = "a", default_bare = true, default_bare_param = true}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, self[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Default parameter cannot be another parameter")
	testing.expect_value(t, types[0], int_type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_reject_bool_default_legacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: sig_case
	flag := [?]Signature_Binding{{name = "x", type = i32, has_default = true, default = Operand{constant = operator_bool_const(t, artifact, 0, true)}, default_spelling = "true", default_folded = "true"}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, flag[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_reject_compound_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: sig_case
	made := [?]Signature_Binding{{name = "b", type = int_type, has_default = true, default = Operand{type = int_type}, default_spelling = "f()"}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, made[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Default parameter must be a constant, got f()")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_infer_default_types :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: sig_case
	inferred := [?]Signature_Binding{{name = "a", has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "1")}}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, inferred[:], nil, sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	whole_equal, _ := types_equal(artifact, types[0], int_type)
	testing.expect_value(t, whole_equal, true)
	global_diagnostics: sig_case
	global := [?]Signature_Binding{{name = "x", has_default = true, default = Operand{type = int_type}, default_name = "y", default_bare = true}}
	global_types := [?]Type_ID{0}
	global_found, global_error := check_signature(artifact, global[:], nil, sig_description(), scratch, global_diagnostics.messages[:], global_diagnostics.labels[:], global_diagnostics.text[:], global_types[:])
	testing.expect_value(t, global_error, Error.None)
	testing.expect_value(t, global_found, 0)
	global_equal, _ := types_equal(artifact, global_types[0], int_type)
	testing.expect_value(t, global_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
signatures_check_result_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	u8 := operator_int(t, artifact, false, 8)
	if int_type == 0 || u8 == 0 {
		return
	}
	diagnostics: sig_case
	results := [?]Signature_Binding{{name = "c", type = u8, has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "300")}, default_spelling = "300", default_folded = "300"}}
	types := [?]Type_ID{0}
	found, check_error := check_signature(artifact, nil, results[:], sig_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM017")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, types[0], u8)
	param_diagnostics: sig_case
	params := [?]Signature_Binding{{name = "a", type = int_type, has_default = true, default = Operand{constant = operator_const(t, artifact, 0, "1")}}}
	mixed := [?]Signature_Binding{{name = "c", type = int_type, has_default = true, default = Operand{type = int_type}, default_name = "a", default_bare = true, default_bare_param = true}}
	mixed_types := [?]Type_ID{0, 0}
	mixed_found, mixed_error := check_signature(artifact, params[:], mixed[:], sig_description(), scratch, param_diagnostics.messages[:], param_diagnostics.labels[:], param_diagnostics.text[:], mixed_types[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, param_diagnostics.messages[0].message, "Default parameter cannot be another parameter")
	testing.expect_value(t, mixed_types[1], int_type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
