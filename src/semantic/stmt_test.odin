package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

@(private="package")
stmt_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
stmt_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(private="package")
stmt_value :: proc(t: ^testing.T, artifact: Artifact, text: string) -> Declare_Value {
	return Declare_Value{value = Operand{constant = operator_const(t, artifact, 0, text)}, spelling = text, folded = text}
}

@(test)
defers_check_statements :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_defer(false, "cleanup()", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	valued_diagnostics: stmt_case
	valued_found, valued_error := check_defer(true, "1 + 1", {}, valued_diagnostics.messages[:], valued_diagnostics.labels[:], valued_diagnostics.text[:])
	testing.expect_value(t, valued_error, Error.None)
	testing.expect_value(t, valued_found, 1)
	testing.expect_value(t, valued_diagnostics.messages[0].code, "SEM022")
	testing.expect_value(t, valued_diagnostics.messages[0].message, "Expression is not used: '1 + 1'")
}

@(test)
unreachable_return_reports :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_unreachable_return({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM026")
	testing.expect_value(t, diagnostics.messages[0].message, "Statements after this 'return' are never executed")
}

@(test)
unreachable_diverging_call_reports :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_diverging_call({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM026")
	testing.expect_value(t, diagnostics.messages[0].message, "Statements after a diverging procedure call are never executed")
}

@(test)
switch_extra_default_reports :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_switch_default({}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "multiple default clauses")
}

@(test)
unreachable_branch_reports_keyword :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_unreachable_branch(.Break, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM026")
	testing.expect_value(t, diagnostics.messages[0].message, "Statements after this 'break' are never executed")
	next_diagnostics: stmt_case
	next_found, next_error := check_unreachable_branch(.Continue, {}, next_diagnostics.messages[:], next_diagnostics.labels[:], next_diagnostics.text[:])
	testing.expect_value(t, next_error, Error.None)
	testing.expect_value(t, next_found, 1)
	testing.expect_value(t, next_diagnostics.messages[0].message, "Statements after this 'continue' are never executed")
}

@(test)
when_taken_folds_constant_booleans :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	truth, truth_error := check_when_taken(artifact, Operand{constant = operator_bool_const(t, artifact, 0, true)}, stmt_description())
	testing.expect_value(t, truth_error, Error.None)
	testing.expect_value(t, truth, Body_When.True)
	falsity, falsity_error := check_when_taken(artifact, Operand{constant = operator_bool_const(t, artifact, 0, false)}, stmt_description())
	testing.expect_value(t, falsity_error, Error.None)
	testing.expect_value(t, falsity, Body_When.False)
	plain, plain_error := check_when_taken(artifact, Operand{constant = operator_const(t, artifact, 0, "1")}, stmt_description())
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain, Body_When.Unknown)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
distinct_booleans_work_as_conditions :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	wrapped, _ := artifact_distinct(artifact, boolean)
	nested, _ := artifact_distinct(artifact, wrapped)
	truth, _ := artifact_constant_boolean(artifact, nested, "true")
	falsity, _ := artifact_constant_boolean(artifact, nested, "false")
	for item in ([?]struct {value: Constant_ID, expected: Body_When}{{truth, .True}, {falsity, .False}}) {
		operand := Operand{type = nested, constant = item.value}
		diagnostics: stmt_case
		if_found, if_error := check_if(artifact, operand, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, if_error, Error.None)
		testing.expect_value(t, if_found, 0)
		for_found, for_error := check_for_cond(artifact, operand, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, for_error, Error.None)
		testing.expect_value(t, for_found, 0)
		when_found, when_error := check_when(artifact, operand, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, when_error, Error.None)
		testing.expect_value(t, when_found, 0)
		taken, taken_error := check_when_taken(artifact, operand, stmt_description())
		testing.expect_value(t, taken_error, Error.None)
		testing.expect_value(t, taken, item.expected)
	}
	diagnostics: stmt_case
	found, when_error := check_when(artifact, Operand{type = nested}, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, when_error, Error.None)
	testing.expect_value(t, found, 1)
	integer := operator_int(t, artifact, true, 0)
	integer_distinct, _ := artifact_distinct(artifact, integer)
	integer_value := operator_const(t, artifact, integer_distinct, "1")
	invalid := Operand{type = integer_distinct, constant = integer_value}
	invalid_found, invalid_error := check_if(artifact, invalid, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.None)
	testing.expect_value(t, invalid_found, 1)
	taken, taken_error := check_when_taken(artifact, invalid, stmt_description())
	testing.expect_value(t, taken_error, Error.None)
	testing.expect_value(t, taken, Body_When.Unknown)
}

@(test)
defer_declaration_reports :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_defer_declaration({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM022")
	testing.expect_value(t, diagnostics.messages[0].message, "You cannot defer a declaration")
}

@(test)
switches_convert_cases :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	u8 := operator_int(t, artifact, false, 8)
	if int_type == 0 || u8 == 0 {
		return
	}
	diagnostics: stmt_case
	whole := [?]Switch_Case{{value = Operand{constant = operator_const(t, artifact, 0, "1")}, spelling = "1", folded = "1"}}
	found, check_error := check_switch(artifact, Operand{type = int_type}, true, whole[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	word_diagnostics: stmt_case
	word := [?]Switch_Case{{value = Operand{constant = operator_string_const(t, artifact, 0, "s")}, spelling = "\"s\"", folded = "\"s\""}}
	word_found, word_error := check_switch(artifact, Operand{type = int_type}, true, word[:], "", stmt_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, word_diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	typed_diagnostics: stmt_case
	string_type := operator_string(t, artifact)
	named := [?]Switch_Case{{value = Operand{type = string_type}}}
	typed_found, typed_error := check_switch(artifact, Operand{type = int_type}, true, named[:], "", stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'string' and 'int'.")
	wide_diagnostics: stmt_case
	wide := [?]Switch_Case{{value = Operand{constant = operator_const(t, artifact, 0, "300")}, spelling = "300", folded = "300"}}
	wide_found, wide_error := check_switch(artifact, Operand{type = u8}, true, wide[:], "", stmt_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, wide_diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_name_typed_case_domains :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	diagnostics: stmt_case
	named := [?]Switch_Case{{value = Operand{type = int_type, constant = operator_const(t, artifact, int_type, "5")}, spelling = "K", folded = "5"}}
	found, check_error := check_switch(artifact, Operand{type = string_type}, true, named[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'int' and 'string'.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_reject_duplicates :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	one := operator_const(t, artifact, 0, "1")
	if int_type == 0 || one == 0 {
		return
	}
	diagnostics: stmt_case
	first_span := source.Span{start = 10, end = 11}
	second_span := source.Span{start = 20, end = 23}
	pair := [?]Switch_Case{{value = Operand{constant = one}, span = first_span}, {value = Operand{constant = one}, span = second_span}}
	found, check_error := check_switch(artifact, Operand{type = int_type}, true, pair[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Duplicate case '1'")
	testing.expect_value(t, len(diagnostics.messages[0].labels), 1)
	testing.expect_value(t, diagnostics.messages[0].labels[0].span, first_span)
	testing.expect_value(t, diagnostics.messages[0].labels[0].message, "previous case")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_check_tagless :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	held := [?]Switch_Case{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}}}
	found, check_error := check_switch(artifact, {}, false, held[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	typed_diagnostics: stmt_case
	flowing := [?]Switch_Case{{value = Operand{type = int_type}}}
	typed_found, typed_error := check_switch(artifact, {}, false, flowing[:], "", stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	counted_diagnostics: stmt_case
	counted := [?]Switch_Case{{value = Operand{constant = operator_const(t, artifact, 0, "1")}}}
	counted_found, counted_error := check_switch(artifact, {}, false, counted[:], "", stmt_description(), scratch, counted_diagnostics.messages[:], counted_diagnostics.labels[:], counted_diagnostics.text[:])
	testing.expect_value(t, counted_error, Error.None)
	testing.expect_value(t, counted_found, 1)
	testing.expect_value(t, counted_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, counted_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'untyped bool' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_infer_untyped_operands :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Switch_Case{{value = Operand{constant = half}, spelling = "1.5"}}
	found, check_error := check_switch(artifact, Operand{constant = operator_const(t, artifact, 0, "1")}, true, fraction[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_switches_check_union_coverage :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	fields := aggregate_member_scope(t, artifact)
	tagged, _ := artifact_union(artifact, fields)
	if int_type == 0 || string_type == 0 || fields == 0 || tagged == 0 {
		return
	}
	union_case: stmt_case
	union_variants := [?]Union_Variant{{type = int_type}, {type = string_type}}
	union_found, union_error := check_union_variants(artifact, tagged, union_variants[:], union_case.messages[:], union_case.labels[:], union_case.text[:])
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 0)
	diagnostics: stmt_case
	whole := [?]Type_Switch_Case{
		{type = int_type, spelling = "int", kind = .Type},
		{type = string_type, spelling = "string", kind = .Type},
	}
	found, check_error := check_type_switch(artifact, tagged, {}, {}, whole[:], false, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	bare_diagnostics: stmt_case
	bare := [?]Type_Switch_Case{{type = int_type, spelling = "int", kind = .Type}}
	bare_found, bare_error := check_type_switch(artifact, tagged, {}, {}, bare[:], false, stmt_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:])
	testing.expect_value(t, bare_error, Error.None)
	testing.expect_value(t, bare_found, 1)
	testing.expect_value(t, bare_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, bare_diagnostics.messages[0].message, "Unhandled switch case: string")
	testing.expect_value(t, len(bare_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, bare_diagnostics.messages[0].notes[0], "\tSuggestion: Was '#partial switch' wanted?")
	partial_diagnostics: stmt_case
	partial_found, partial_error := check_type_switch(artifact, tagged, {}, {}, bare[:], true, stmt_description(), scratch, partial_diagnostics.messages[:], partial_diagnostics.labels[:], partial_diagnostics.text[:])
	testing.expect_value(t, partial_error, Error.None)
	testing.expect_value(t, partial_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_switches_list_every_missing_variant :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	bool_type := operator_bool(t, artifact)
	fields := aggregate_member_scope(t, artifact)
	tagged, _ := artifact_union(artifact, fields)
	if int_type == 0 || string_type == 0 || bool_type == 0 || fields == 0 || tagged == 0 {
		return
	}
	union_case: stmt_case
	union_variants := [?]Union_Variant{{type = int_type}, {type = string_type}, {type = bool_type}}
	union_found, union_error := check_union_variants(artifact, tagged, union_variants[:], union_case.messages[:], union_case.labels[:], union_case.text[:])
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 0)
	diagnostics: stmt_case
	bare := [?]Type_Switch_Case{{type = int_type, spelling = "int", kind = .Type}}
	found, check_error := check_type_switch(artifact, tagged, {}, {}, bare[:], false, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Unhandled switch cases:")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tstring")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tbool")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_switches_reject_repeats_and_unknowns :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	small, _ := artifact_integer(artifact, false, 8)
	fields := aggregate_member_scope(t, artifact)
	tagged, _ := artifact_union(artifact, fields)
	if int_type == 0 || string_type == 0 || small == 0 || fields == 0 || tagged == 0 {
		return
	}
	union_case: stmt_case
	union_variants := [?]Union_Variant{{type = int_type}, {type = string_type}}
	union_found, union_error := check_union_variants(artifact, tagged, union_variants[:], union_case.messages[:], union_case.labels[:], union_case.text[:])
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 0)
	diagnostics: stmt_case
	first_span := source.Span{start = 10, end = 13}
	second_span := source.Span{start = 20, end = 23}
	pair := [?]Type_Switch_Case{
		{type = int_type, span = first_span, spelling = "int", kind = .Type},
		{type = string_type, spelling = "string", kind = .Type},
		{type = int_type, span = second_span, spelling = "int", kind = .Type},
	}
	found, check_error := check_type_switch(artifact, tagged, {}, {}, pair[:], false, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Duplicate type case 'int'")
	testing.expect_value(t, len(diagnostics.messages[0].labels), 1)
	testing.expect_value(t, diagnostics.messages[0].labels[0].span, first_span)
	testing.expect_value(t, diagnostics.messages[0].labels[0].message, "previous type case")
	outside_diagnostics: stmt_case
	outside := [?]Type_Switch_Case{
		{type = int_type, spelling = "int", kind = .Type},
		{type = small, spelling = "u8", kind = .Type},
		{type = string_type, spelling = "string", kind = .Type},
	}
	outside_found, outside_error := check_type_switch(artifact, tagged, {}, {}, outside[:], false, stmt_description(), scratch, outside_diagnostics.messages[:], outside_diagnostics.labels[:], outside_diagnostics.text[:])
	testing.expect_value(t, outside_error, Error.None)
	testing.expect_value(t, outside_found, 1)
	testing.expect_value(t, outside_diagnostics.messages[0].message, "Unknown variant type, got 'u8'")
	nil_diagnostics: stmt_case
	repeated := [?]Type_Switch_Case{
		{type = int_type, spelling = "int", kind = .Type},
		{kind = .Nil},
		{kind = .Nil},
		{type = string_type, spelling = "string", kind = .Type},
	}
	nil_found, nil_error := check_type_switch(artifact, tagged, {}, {}, repeated[:], false, stmt_description(), scratch, nil_diagnostics.messages[:], nil_diagnostics.labels[:], nil_diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_found, 1)
	testing.expect_value(t, nil_diagnostics.messages[0].message, "'nil' case has already been handled previously")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_switches_reject_bad_tags_and_items :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	fields := aggregate_member_scope(t, artifact)
	tagged, _ := artifact_union(artifact, fields)
	if int_type == 0 || string_type == 0 || fields == 0 || tagged == 0 {
		return
	}
	union_case: stmt_case
	union_variants := [?]Union_Variant{{type = int_type}, {type = string_type}}
	union_found, union_error := check_union_variants(artifact, tagged, union_variants[:], union_case.messages[:], union_case.labels[:], union_case.text[:])
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 0)
	diagnostics: stmt_case
	tag_span := source.Span{start = 5, end = 6}
	found, check_error := check_type_switch(artifact, int_type, tag_span, {}, nil, false, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Invalid type for this type switch expression, got 'int'")
	testing.expect_value(t, diagnostics.messages[0].primary, tag_span)
	item_diagnostics: stmt_case
	valued := [?]Type_Switch_Case{
		{type = string_type, spelling = "string", kind = .Type},
		{spelling = "1", kind = .Other},
	}
	item_found, item_error := check_type_switch(artifact, tagged, {}, {}, valued[:], false, stmt_description(), scratch, item_diagnostics.messages[:], item_diagnostics.labels[:], item_diagnostics.text[:])
	testing.expect_value(t, item_error, Error.None)
	testing.expect_value(t, item_found, 2)
	testing.expect_value(t, item_diagnostics.messages[0].message, "Unhandled switch case: int")
	testing.expect_value(t, item_diagnostics.messages[1].message, "Expected a type as a case, got 1")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_switch_clauses_report_repeats :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_type_switch_default({}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Multiple default clauses")
	fall_diagnostics: stmt_case
	fall_found, fall_error := check_type_switch_fallthrough({}, fall_diagnostics.messages[:], fall_diagnostics.labels[:], fall_diagnostics.text[:])
	testing.expect_value(t, fall_error, Error.None)
	testing.expect_value(t, fall_found, 1)
	testing.expect_value(t, fall_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, fall_diagnostics.messages[0].message, "'fallthrough' statement not allowed within a type switch statement")
}

@(test)
branches_check_placement :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_branch(.Break, false, false, false, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
	loop_diagnostics: stmt_case
	loop_found, loop_error := check_branch(.Break, true, false, false, {}, loop_diagnostics.messages[:], loop_diagnostics.labels[:], loop_diagnostics.text[:])
	testing.expect_value(t, loop_error, Error.None)
	testing.expect_value(t, loop_found, 0)
	case_diagnostics: stmt_case
	case_found, case_error := check_branch(.Break, false, true, false, {}, case_diagnostics.messages[:], case_diagnostics.labels[:], case_diagnostics.text[:])
	testing.expect_value(t, case_error, Error.None)
	testing.expect_value(t, case_found, 0)
	continue_diagnostics: stmt_case
	continue_found, continue_error := check_branch(.Continue, false, true, false, {}, continue_diagnostics.messages[:], continue_diagnostics.labels[:], continue_diagnostics.text[:])
	testing.expect_value(t, continue_error, Error.None)
	testing.expect_value(t, continue_found, 1)
	testing.expect_value(t, continue_diagnostics.messages[0].message, "'continue' only allowed in non-inline loops")
	fall_diagnostics: stmt_case
	fall_found, fall_error := check_branch(.Fallthrough, false, true, true, {}, fall_diagnostics.messages[:], fall_diagnostics.labels[:], fall_diagnostics.text[:])
	testing.expect_value(t, fall_error, Error.None)
	testing.expect_value(t, fall_found, 0)
	early_diagnostics: stmt_case
	early_found, early_error := check_branch(.Fallthrough, false, true, false, {}, early_diagnostics.messages[:], early_diagnostics.labels[:], early_diagnostics.text[:])
	testing.expect_value(t, early_error, Error.None)
	testing.expect_value(t, early_found, 1)
	testing.expect_value(t, early_diagnostics.messages[0].message, "'fallthrough' statement in illegal position, expected at the end of a 'case' block")
	_, invalid_error := check_branch(.Invalid, true, true, true, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.Invalid_Kind)
}

@(test)
labeled_branches_resolve_targets :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_labeled_branch(.Break, "outer", .Loop, false, false, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	switch_diagnostics: stmt_case
	switch_found, switch_error := check_labeled_branch(.Break, "sw", .Switch, false, false, {}, switch_diagnostics.messages[:], switch_diagnostics.labels[:], switch_diagnostics.text[:])
	testing.expect_value(t, switch_error, Error.None)
	testing.expect_value(t, switch_found, 0)
	continue_diagnostics: stmt_case
	continue_found, continue_error := check_labeled_branch(.Continue, "outer", .Loop, false, false, {}, continue_diagnostics.messages[:], continue_diagnostics.labels[:], continue_diagnostics.text[:])
	testing.expect_value(t, continue_error, Error.None)
	testing.expect_value(t, continue_found, 0)
	break_only_diagnostics: stmt_case
	break_only_found, break_only_error := check_labeled_branch(.Continue, "sw", .Switch, false, false, {}, break_only_diagnostics.messages[:], break_only_diagnostics.labels[:], break_only_diagnostics.text[:])
	testing.expect_value(t, break_only_error, Error.None)
	testing.expect_value(t, break_only_found, 1)
	testing.expect_value(t, break_only_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, break_only_diagnostics.messages[0].message, "Label 'sw' can only be used with 'break'")
	named_diagnostics: stmt_case
	named_found, named_error := check_labeled_branch(.Break, "outer", .None, true, false, {}, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, named_diagnostics.messages[0].message, "'outer' is not a label")
	missing_diagnostics: stmt_case
	missing_found, missing_error := check_labeled_branch(.Break, "nowhere", .None, false, false, {}, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 0)
	_, invalid_error := check_labeled_branch(.Fallthrough, "outer", .Loop, false, false, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.Invalid_Kind)
}

@(test)
labeled_branches_in_defer_report :: proc(t: ^testing.T) {
	break_diagnostics: stmt_case
	break_found, break_error := check_labeled_branch(.Break, "outer", .Loop, false, true, {}, break_diagnostics.messages[:], break_diagnostics.labels[:], break_diagnostics.text[:])
	testing.expect_value(t, break_error, Error.None)
	testing.expect_value(t, break_found, 1)
	testing.expect_value(t, break_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, break_diagnostics.messages[0].message, "A labelled 'break' cannot be used within a 'defer'")
	continue_diagnostics: stmt_case
	continue_found, continue_error := check_labeled_branch(.Continue, "outer", .Loop, false, true, {}, continue_diagnostics.messages[:], continue_diagnostics.labels[:], continue_diagnostics.text[:])
	testing.expect_value(t, continue_error, Error.None)
	testing.expect_value(t, continue_found, 1)
	testing.expect_value(t, continue_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, continue_diagnostics.messages[0].message, "A labelled 'continue' cannot be used within a 'defer'")
}

@(test)
defer_returns_report :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_defer_return({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "'return' cannot be used within a defer statement")
}

@(test)
blank_labels_report :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_blank_label({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "A label's name cannot be a blank identifier")
	branch_diagnostics: stmt_case
	branch_found, branch_error := check_blank_branch({}, branch_diagnostics.messages[:], branch_diagnostics.labels[:], branch_diagnostics.text[:])
	testing.expect_value(t, branch_error, Error.None)
	testing.expect_value(t, branch_found, 1)
	testing.expect_value(t, branch_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, branch_diagnostics.messages[0].message, "'_' cannot be used as a value")
}

@(test)
duplicate_labels_report :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_duplicate_label("bl", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Duplicate label with the name 'bl'")
}

@(test)
fors_iterate_arrays :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	trio, _ := artifact_array(artifact, int_type, 3)
	reference, _ := artifact_pointer(artifact, trio)
	if int_type == 0 || trio == 0 || reference == 0 {
		return
	}
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{type = trio}, {}, "", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	first_equal, _ := types_equal(artifact, types[0], int_type)
	testing.expect_value(t, first_equal, true)
	second_equal, _ := types_equal(artifact, types[1], int_type)
	testing.expect_value(t, second_equal, true)
	pointed_diagnostics: stmt_case
	pointed_types := [?]Type_ID{0, 0}
	pointed_found, pointed_error := check_for_in(artifact, Operand{type = reference}, {}, "", 2, {}, stmt_description(), scratch, pointed_diagnostics.messages[:], pointed_diagnostics.labels[:], pointed_diagnostics.text[:], pointed_types[:])
	testing.expect_value(t, pointed_error, Error.None)
	testing.expect_value(t, pointed_found, 0)
	pointed_equal, _ := types_equal(artifact, pointed_types[0], int_type)
	testing.expect_value(t, pointed_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_iterate_maps_and_strings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	table, _ := artifact_map(artifact, string_type, int_type)
	if int_type == 0 || i32 == 0 || string_type == 0 || table == 0 {
		return
	}
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{type = table}, {}, "", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], string_type)
	keyed_diagnostics: stmt_case
	keyed_types := [?]Type_ID{0, 0}
	keyed_found, keyed_error := check_for_in(artifact, Operand{type = table}, {}, "", 2, {}, stmt_description(), scratch, keyed_diagnostics.messages[:], keyed_diagnostics.labels[:], keyed_diagnostics.text[:], keyed_types[:])
	testing.expect_value(t, keyed_error, Error.None)
	testing.expect_value(t, keyed_found, 0)
	testing.expect_value(t, keyed_types[0], string_type)
	keyed_equal, _ := types_equal(artifact, keyed_types[1], int_type)
	testing.expect_value(t, keyed_equal, true)
	word_diagnostics: stmt_case
	word_types := [?]Type_ID{0, 0}
	word_found, word_error := check_for_in(artifact, Operand{type = string_type}, {}, "", 2, {}, stmt_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:], word_types[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 0)
	word_info, _ := type_info(artifact, word_types[0])
	testing.expect_value(t, word_info.kind, Type_Kind.Distinct)
	word_equal, _ := types_equal(artifact, word_info.elem_a, i32)
	testing.expect_value(t, word_equal, true)
	index_equal, _ := types_equal(artifact, word_types[1], int_type)
	testing.expect_value(t, index_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_iterate_untyped_strings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	if int_type == 0 || i32 == 0 {
		return
	}
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{constant = operator_string_const(t, artifact, 0, "hi")}, {}, "", 2, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	value_info, _ := type_info(artifact, types[0])
	testing.expect_value(t, value_info.kind, Type_Kind.Distinct)
	value_equal, _ := types_equal(artifact, value_info.elem_a, i32)
	testing.expect_value(t, value_equal, true)
	index_equal, _ := types_equal(artifact, types[1], int_type)
	testing.expect_value(t, index_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_reject_bad_headers :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, "", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot iterate over '5' of type 'untyped integer'")
	testing.expect_value(t, types[0], Type_ID(0))
	crowded_diagnostics: stmt_case
	crowded_types := [?]Type_ID{0, 0}
	crowded_found, crowded_error := check_for_in(artifact, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, "", 3, {}, stmt_description(), scratch, crowded_diagnostics.messages[:], crowded_diagnostics.labels[:], crowded_diagnostics.text[:], crowded_types[:])
	testing.expect_value(t, crowded_error, Error.None)
	testing.expect_value(t, crowded_found, 2)
	testing.expect_value(t, crowded_diagnostics.messages[0].message, "Expected a maximum of 2 identifiers, got 3")
	testing.expect_value(t, crowded_diagnostics.messages[1].message, "Cannot iterate over '5' of type 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_iterate_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	// A driver spelling quotes the written iterable with the
	// nominal goal rendered structurally.
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{type = int_type}, {}, "x", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot iterate over 'x' of type 'int'")
	// An empty operand without a spelling keeps the legacy
	// unquoted shape with the untyped-nil domain.
	nil_diagnostics: stmt_case
	nil_types := [?]Type_ID{0, 0}
	nil_found, nil_error := check_for_in(artifact, Operand{}, {}, "", 1, {}, stmt_description(), scratch, nil_diagnostics.messages[:], nil_diagnostics.labels[:], nil_diagnostics.text[:], nil_types[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_found, 1)
	testing.expect_value(t, nil_diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, nil_diagnostics.messages[0].message, "Cannot iterate over value of type 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_iterate_distinct :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	trio, _ := artifact_array(artifact, int_type, 3)
	string_type := operator_string(t, artifact)
	if int_type == 0 || trio == 0 || string_type == 0 {
		return
	}
	// A distinct array iterates like its base element type.
	made, made_error := artifact_distinct(artifact, trio)
	if made_error != .None || made == 0 {
		return
	}
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{type = made}, {}, "d", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	first_equal, _ := types_equal(artifact, types[0], int_type)
	testing.expect_value(t, first_equal, true)
	// A distinct string answers the rune shape like a string.
	words, words_error := artifact_distinct(artifact, string_type)
	if words_error != .None || words == 0 {
		return
	}
	word_diagnostics: stmt_case
	word_types := [?]Type_ID{0, 0}
	word_found, word_error := check_for_in(artifact, Operand{type = words}, {}, "d", 1, {}, stmt_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:], word_types[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 0)
	word_info, _ := type_info(artifact, word_types[0])
	testing.expect_value(t, word_info.kind, Type_Kind.Distinct)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_check_conditions :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_for_cond(artifact, Operand{type = boolean}, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	counted_diagnostics: stmt_case
	counted_found, counted_error := check_for_cond(artifact, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, stmt_description(), counted_diagnostics.messages[:], counted_diagnostics.labels[:], counted_diagnostics.text[:])
	testing.expect_value(t, counted_error, Error.None)
	testing.expect_value(t, counted_found, 1)
	testing.expect_value(t, counted_diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, counted_diagnostics.messages[0].message, "Non-boolean condition in 'for' statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
ifs_check_conditions :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	diagnostics: stmt_case
	flowing_found, flowing_error := check_if(artifact, Operand{type = boolean}, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, flowing_error, Error.None)
	testing.expect_value(t, flowing_found, 0)
	held_diagnostics: stmt_case
	held_found, held_error := check_if(artifact, Operand{constant = operator_bool_const(t, artifact, 0, true)}, {}, stmt_description(), held_diagnostics.messages[:], held_diagnostics.labels[:], held_diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, held_found, 0)
	counted_diagnostics: stmt_case
	counted_found, counted_error := check_if(artifact, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, stmt_description(), counted_diagnostics.messages[:], counted_diagnostics.labels[:], counted_diagnostics.text[:])
	testing.expect_value(t, counted_error, Error.None)
	testing.expect_value(t, counted_found, 1)
	testing.expect_value(t, counted_diagnostics.messages[0].code, "SEM019")
	testing.expect_value(t, counted_diagnostics.messages[0].message, "Non-boolean condition in 'if' statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
whens_check_conditions :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	int_type := operator_int(t, artifact, true, 0)
	if boolean == 0 || int_type == 0 {
		return
	}
	diagnostics: stmt_case
	held_found, held_error := check_when(artifact, Operand{constant = operator_bool_const(t, artifact, 0, true)}, {}, stmt_description(), diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, held_found, 0)
	typed_diagnostics: stmt_case
	typed_found, typed_error := check_when(artifact, Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}, {}, stmt_description(), typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	flowing_diagnostics: stmt_case
	flowing_found, flowing_error := check_when(artifact, Operand{type = boolean}, {}, stmt_description(), flowing_diagnostics.messages[:], flowing_diagnostics.labels[:], flowing_diagnostics.text[:])
	testing.expect_value(t, flowing_error, Error.None)
	testing.expect_value(t, flowing_found, 1)
	testing.expect_value(t, flowing_diagnostics.messages[0].code, "SEM019")
	testing.expect_value(t, flowing_diagnostics.messages[0].message, "Non-constant condition in 'when' statement")
	counted_diagnostics: stmt_case
	counted_found, counted_error := check_when(artifact, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, stmt_description(), counted_diagnostics.messages[:], counted_diagnostics.labels[:], counted_diagnostics.text[:])
	testing.expect_value(t, counted_error, Error.None)
	testing.expect_value(t, counted_found, 1)
	testing.expect_value(t, counted_diagnostics.messages[0].message, "Non-boolean condition in 'when' statement")
	runtime_diagnostics: stmt_case
	runtime_found, runtime_error := check_when(artifact, Operand{type = int_type}, {}, stmt_description(), runtime_diagnostics.messages[:], runtime_diagnostics.labels[:], runtime_diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime_found, 1)
	testing.expect_value(t, runtime_diagnostics.messages[0].code, "SEM019")
	testing.expect_value(t, runtime_diagnostics.messages[0].message, "Non-boolean condition in 'when' statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_match_results :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type, string_type}
	values := [?]Declare_Value{stmt_value(t, artifact, "1"), {value = Operand{constant = operator_string_const(t, artifact, 0, "s")}}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	bare_diagnostics: stmt_case
	bare_found, bare_error := check_return(artifact, nil, nil, false, nil, {}, stmt_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:])
	testing.expect_value(t, bare_error, Error.None)
	testing.expect_value(t, bare_found, 0)
	named_diagnostics: stmt_case
	named_found, named_error := check_return(artifact, results[:], nil, true, nil, {}, stmt_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_bool_to_integer_legacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{i32}
	spellings := [?]string{"i32"}
	values := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_reject_bool_case_legacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: stmt_case
	flag := [?]Switch_Case{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	found, check_error := check_switch(artifact, Operand{type = i32}, true, flag[:], "", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_bare_unnamed :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type}
	found, check_error := check_return(artifact, results[:], nil, false, nil, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 return values, got 0")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
bare_returns_check_counts :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_bare_arity(1, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 return values, got 0")
	void_diagnostics: stmt_case
	void_found, void_error := check_bare_arity(0, {}, void_diagnostics.messages[:], void_diagnostics.labels[:], void_diagnostics.text[:])
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_found, 0)
}

@(test)
returns_reject_void_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	one := [?]Declare_Value{stmt_value(t, artifact, "1")}
	found, check_error := check_return(artifact, nil, nil, false, one[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "No return values expected")
	many_diagnostics: stmt_case
	many := [?]Declare_Value{stmt_value(t, artifact, "1"), stmt_value(t, artifact, "2")}
	many_found, many_error := check_return(artifact, nil, nil, false, many[:], {}, stmt_description(), scratch, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].message, "No return values expected")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_convert_positions :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	f64, _ := artifact_float(artifact, 64)
	i32 := operator_int(t, artifact, true, 32)
	u8 := operator_int(t, artifact, false, 8)
	if int_type == 0 || string_type == 0 || f64 == 0 || i32 == 0 || u8 == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type, string_type}
	values := [?]Declare_Value{{value = Operand{constant = operator_string_const(t, artifact, 0, "s")}, spelling = "\"s\"", folded = "\"s\""}, stmt_value(t, artifact, "1")}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, diagnostics.messages[1].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
	typed_diagnostics: stmt_case
	single := [?]Type_ID{f64}
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "5"}}
	typed_found, typed_error := check_return(artifact, single[:], nil, false, five[:], {}, stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in return statement")
	wide_diagnostics: stmt_case
	wide_results := [?]Type_ID{u8}
	wide := [?]Declare_Value{stmt_value(t, artifact, "300")}
	wide_found, wide_error := check_return(artifact, wide_results[:], nil, false, wide[:], {}, stmt_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, wide_diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_suppress_expansion_siblings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f64 == 0 {
		return
	}
	shared := source.Span{start = 1, end = 2}
	five := operator_const(t, artifact, i32, "5")
	six := operator_const(t, artifact, i32, "6")
	results := [?]Type_ID{f64, f64}
	values := [?]Declare_Value{
		{span = shared, value = Operand{type = i32, constant = five}, spelling = "5"},
		{span = shared, value = Operand{type = i32, constant = six}, spelling = "6"},
	}
	diagnostics: stmt_case
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in return statement")
	quiet_diagnostics: stmt_case
	quiet := [?]Declare_Value{
		{span = shared, value = Operand{type = i32, constant = five}, spelling = "5", poisoned = true},
		{span = shared, value = Operand{type = i32, constant = six}, spelling = "6", poisoned = true},
	}
	quiet_found, quiet_error := check_return(artifact, results[:], nil, false, quiet[:], {}, stmt_description(), scratch, quiet_diagnostics.messages[:], quiet_diagnostics.labels[:], quiet_diagnostics.text[:])
	testing.expect_value(t, quiet_error, Error.None)
	testing.expect_value(t, quiet_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_enum_mismatches :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	color := operator_enum(t, artifact, "0", "2")
	if color == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{color}
	spellings := [?]string{"E"}
	values := [?]Declare_Value{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "C", folded = "5"}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'C' to 'E' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_reject_enum_cases :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	color := operator_enum(t, artifact, "0", "2")
	if color == 0 {
		return
	}
	diagnostics: stmt_case
	cases := [?]Switch_Case{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "C", folded = "5"}}
	found, check_error := check_switch(artifact, Operand{type = color}, true, cases[:], "E", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'C' to 'E' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_report_arity :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	if int_type == 0 || i32 == 0 {
		return
	}
	diagnostics: stmt_case
	single := [?]Type_ID{int_type}
	pair := [?]Declare_Value{stmt_value(t, artifact, "1"), stmt_value(t, artifact, "2")}
	found, check_error := check_return(artifact, single[:], nil, false, pair[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 return values, got 2")
	untyped_diagnostics: stmt_case
	dual := [?]Type_ID{int_type, int_type}
	one := [?]Declare_Value{stmt_value(t, artifact, "1")}
	untyped_found, untyped_error := check_return(artifact, dual[:], nil, false, one[:], {}, stmt_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_found, 1)
	testing.expect_value(t, untyped_diagnostics.messages[0].message, "Expected 2 return values, got 1 (untyped integer)")
	typed_diagnostics: stmt_case
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "5"}}
	typed_found, typed_error := check_return(artifact, dual[:], nil, false, five[:], {}, stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Expected 2 return values, got 1 (i32)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_accept_nil_pointer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	if int_type == 0 || pointer == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{pointer}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_nil_to_integer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type}
	spellings := [?]string{"int"}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_accept_nil_union :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{tagged}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_accept_union_variants :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{tagged}
	values := [?]Declare_Value{stmt_value(t, artifact, "7")}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	typed_diagnostics: stmt_case
	typed := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "i", folded = "i"}}
	typed_found, typed_error := check_return(artifact, results[:], nil, false, typed[:], {}, stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_union_unlisted :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{tagged}
	spellings := [?]string{"Value"}
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	values := [?]Declare_Value{{value = Operand{constant = half}, spelling = "1.5", folded = "1.5"}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1.5' to 'Value' from 'untyped float'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "'Value' is a union which only accepts the following types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'int' or 'string'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_report_union_ambiguous :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	wide := operator_int(t, artifact, false, 16)
	tagged := declare_union(t, artifact, {small, wide})
	if small == 0 || wide == 0 || tagged == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{tagged}
	spellings := [?]string{"A"}
	values := [?]Declare_Value{stmt_value(t, artifact, "1")}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'A' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "Ambiguous type conversion to 'A', which variant did you mean:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'u8' or 'u16'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_suggest_distinct_cast :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	made := declare_distinct(t, artifact, small)
	if small == 0 || made == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{made}
	spellings := [?]string{"D"}
	values := [?]Declare_Value{{value = Operand{type = small}, spelling = "y", folded = "y"}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'D' in return statement")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_generic_int_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	generic := operator_int(t, artifact, true, 0)
	small := operator_int(t, artifact, false, 8)
	if generic == 0 || small == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{small}
	spellings := [?]string{"u8"}
	values := [?]Declare_Value{{value = Operand{type = generic}, spelling = "y", folded = "y"}}
	found, check_error := check_return(artifact, results[:], spellings[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in return statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_report_union_close_variant :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{tagged}
	values := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'int' from 'untyped bool'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loops_report_splat_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	signed := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	if signed == 0 || boolean == 0 {
		return
	}
	span := source.Span{}
	max_case: stmt_case
	max_found, max_error := check_loop_max_names(1, 2, span, max_case.messages[:], max_case.labels[:], max_case.text[:])
	testing.expect_value(t, max_error, Error.None)
	testing.expect_value(t, max_found, 1)
	testing.expect_value(t, max_case.messages[0].code, "SEM020")
	testing.expect_value(t, max_case.messages[0].message, "Expected a maximum of 1 identifier, got 2")
	rhs_case: stmt_case
	results := [?]Type_ID{signed, boolean}
	rhs_found, rhs_error := check_loop_splat_rhs(artifact, span, 3, results[:], scratch, rhs_case.messages[:], rhs_case.labels[:], rhs_case.text[:])
	testing.expect_value(t, rhs_error, Error.None)
	testing.expect_value(t, rhs_found, 1)
	testing.expect_value(t, rhs_case.messages[0].code, "SEM020")
	testing.expect_value(t, rhs_case.messages[0].message, "Expected a 3-valued expression on the rhs, got (int, bool)")
	final_case: stmt_case
	final_found, final_error := check_loop_final_bool(artifact, span, 2, signed, final_case.messages[:], final_case.labels[:], final_case.text[:])
	testing.expect_value(t, final_error, Error.None)
	testing.expect_value(t, final_found, 1)
	testing.expect_value(t, final_case.messages[0].code, "SEM020")
	testing.expect_value(t, final_case.messages[0].message, "The final type of 2-valued expression must be a boolean, got int")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_nil_arity_tail :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type, int_type}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 2 return values, got 1 (untyped nil)")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loops_reject_reversed_ranges :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	found, check_error := check_reverse_range({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loops_reject_reversed_maps :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	table, _ := artifact_map(artifact, string_type, int_type)
	array, _ := artifact_array(artifact, int_type, 3)
	if int_type == 0 || string_type == 0 || table == 0 || array == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_reverse_iterable(artifact, table, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "#reverse for is not supported for map types, as maps are unordered")
	clean_diagnostics: stmt_case
	clean_found, clean_error := check_reverse_iterable(artifact, array, {}, clean_diagnostics.messages[:], clean_diagnostics.labels[:], clean_diagnostics.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
switches_reject_partial_non_enum_tags :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	color := operator_enum(t, artifact, "0", "2")
	if int_type == 0 || color == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_partial_tag(artifact, int_type, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "#partial switch statement can be only used with an enum type")
	clean_diagnostics: stmt_case
	clean_found, clean_error := check_partial_tag(artifact, color, {}, clean_diagnostics.messages[:], clean_diagnostics.labels[:], clean_diagnostics.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	blank_diagnostics: stmt_case
	blank_found, blank_error := check_partial_tagless({}, blank_diagnostics.messages[:], blank_diagnostics.labels[:], blank_diagnostics.text[:])
	testing.expect_value(t, blank_error, Error.None)
	testing.expect_value(t, blank_found, 1)
	testing.expect_value(t, blank_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fors_iterate_enums :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	color := operator_enum(t, artifact, "0", "2")
	if int_type == 0 || color == 0 {
		return
	}
	diagnostics: stmt_case
	types := [?]Type_ID{0, 0}
	found, check_error := check_for_in(artifact, Operand{type = color}, {}, "E", 1, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], color)
	keyed_diagnostics: stmt_case
	keyed_types := [?]Type_ID{0, 0}
	keyed_found, keyed_error := check_for_in(artifact, Operand{type = color}, {}, "E", 2, {}, stmt_description(), scratch, keyed_diagnostics.messages[:], keyed_diagnostics.labels[:], keyed_diagnostics.text[:], keyed_types[:])
	testing.expect_value(t, keyed_error, Error.None)
	testing.expect_value(t, keyed_found, 0)
	testing.expect_value(t, keyed_types[0], color)
	keyed_equal, _ := types_equal(artifact, keyed_types[1], int_type)
	testing.expect_value(t, keyed_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loops_reject_inline_branches :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	found, check_error := check_inline_branch(.Break, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
	again_diagnostics: stmt_case
	again_found, again_error := check_inline_branch(.Continue, {}, again_diagnostics.messages[:], again_diagnostics.labels[:], again_diagnostics.text[:])
	testing.expect_value(t, again_error, Error.None)
	testing.expect_value(t, again_found, 1)
	testing.expect_value(t, again_diagnostics.messages[0].message, "'continue' only allowed in non-inline loops")
	_, kind_error := check_inline_branch(.Invalid, {}, again_diagnostics.messages[:], again_diagnostics.labels[:], again_diagnostics.text[:])
	testing.expect_value(t, kind_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loops_check_unroll_amounts :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_unroll_argument("n", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected a constant integer for #unroll, got 'n'")
	low_diagnostics: stmt_case
	low_found, low_error := check_unroll_amount("0", {}, low_diagnostics.messages[:], low_diagnostics.labels[:], low_diagnostics.text[:])
	testing.expect_value(t, low_error, Error.None)
	testing.expect_value(t, low_found, 1)
	testing.expect_value(t, low_diagnostics.messages[0].message, "Expected a constant integer >= 1 for #unroll, got 0")
	arity_diagnostics: stmt_case
	arity_found, arity_error := check_unroll_arity({}, arity_diagnostics.messages[:], arity_diagnostics.labels[:], arity_diagnostics.text[:])
	testing.expect_value(t, arity_error, Error.None)
	testing.expect_value(t, arity_found, 1)
	testing.expect_value(t, arity_diagnostics.messages[0].message, "#unroll only supports a single argument for the unroll per loop amount")
	named_diagnostics: stmt_case
	named_found, named_error := check_unroll_named({}, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "#unroll does not yet support named arguments")
	// A typed constant below one quotes its folded value.
	value_diagnostics: stmt_case
	value_found, value_error := check_unroll_amount_value(artifact, Operand{type = i32, constant = operator_const(t, artifact, 0, "-1")}, "-1", {}, stmt_description(), value_diagnostics.messages[:], value_diagnostics.labels[:], value_diagnostics.text[:])
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value_found, 1)
	testing.expect_value(t, value_diagnostics.messages[0].message, "Expected a constant integer >= 1 for #unroll, got -1")
	// A typed variable is not constant.
	variable_diagnostics: stmt_case
	variable_found, variable_error := check_unroll_amount_value(artifact, Operand{type = i32}, "n", {}, stmt_description(), variable_diagnostics.messages[:], variable_diagnostics.labels[:], variable_diagnostics.text[:])
	testing.expect_value(t, variable_error, Error.None)
	testing.expect_value(t, variable_found, 1)
	testing.expect_value(t, variable_diagnostics.messages[0].message, "Expected a constant integer for #unroll, got 'n'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assignment_parameter_reports_suggestion :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	span := source.Span{1, 4, 5}
	found, err := check_assign_parameter("x", "x", span, false, context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].primary, source.Span{span.file, span.start, span.start})
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign to 'x' which is a procedure parameter")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {
		testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean to pass 'x' by pointer?")
		delete(diagnostics.messages[0].notes, context.allocator)
	}
}

@(test)
assignment_parameter_field_reports_root_suggestion :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	span := source.Span{1, 4, 7}
	found, err := check_assign_parameter("x", "x.a", span, false, context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].primary, source.Span{span.file, span.start, span.start})
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign to 'x.a' which is a procedure parameter")
	if len(diagnostics.messages[0].notes) == 1 {
		testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean to pass 'x' by pointer?")
		delete(diagnostics.messages[0].notes, context.allocator)
	} else {
		testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	}
}

@(test)
assignment_parameter_reports_shadow_suggestion :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	span := source.Span{1, 4, 5}
	found, err := check_assign_parameter("value", "value", span, true, context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].primary, source.Span{span.file, span.start, span.start})
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign to 'value' which is a procedure parameter")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	if len(diagnostics.messages[0].notes) == 1 {
		testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean to shadow it? 'value := value'?")
		delete(diagnostics.messages[0].notes, context.allocator)
	}
}

@(test)
ambiguous_type_value_reports_and_checks_capacity :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	span := source.Span{1, 4, 7}
	found, err := check_ambiguous_type_value("int", span, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].primary, span)
	testing.expect_value(t, diagnostics.messages[0].message, "'int' is not an expression but a type, in this context it is ambiguous")
	_, exhausted := check_ambiguous_type_value("int", span, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:1])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
constant_type_value_reports_and_checks_capacity :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	span := source.Span{1, 4, 7}
	found, err := check_constant_type_value("int", span, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].primary, span)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign 'int', a type, to a constant declaration")
	_, exhausted := check_constant_type_value("int", span, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:1])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
returns_reject_type_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type}
	values := [?]Declare_Value{{spelling = "^int", invalid_text = "^int", poisoned = true}}
	found, check_error := check_return(artifact, results[:], nil, false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign '^int', a type, to return statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
for_post_rejects_declarations :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_for_post({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "'for' statement post statement must be a simple statement")
}

@(test)
unroll_iterable_rejects_nil :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	found, check_error := check_unroll_iterable(artifact, Operand{}, {}, "nil", stmt_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot iterate over 'nil' of type 'untyped nil' in an '#unroll for' statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
unroll_iterable_rejects_maps :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	mapping, map_error := artifact_map(artifact, int_type, int_type)
	if !testing.expect_value(t, map_error, Error.None) || mapping == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_unroll_iterable(artifact, Operand{type = mapping}, {}, "m", stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot iterate over 'm' of type 'map[int]int' in an '#unroll for' statement")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
for_type_literals_report :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: stmt_case
	found, check_error := check_for_type_lit(artifact, int_type, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot iterate over the type 'int'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
loop_shadow_names_iterable :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_loop_shadow("x", {}, "m", diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], context.allocator)
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM020")
	testing.expect_value(t, diagnostics.messages[0].message, "'x' shadows a previous declaration which might be ambiguous with 'for (x in m)'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Use a different identifier if iteration is wanted, or surround in parentheses if a normal for loop is wanted")
}

@(test)
type_switch_bindings_need_one_name :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_type_switch_bindings({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 name before 'in'")
}

@(test)
or_exits_report_operands :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_or_optional("or_else", {}, "int", diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM034")
	testing.expect_value(t, diagnostics.messages[0].message, "'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int")
	void_diagnostics: stmt_case
	void_found, void_error := check_or_return_void({}, void_diagnostics.messages[:], void_diagnostics.labels[:], void_diagnostics.text[:])
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_found, 1)
	testing.expect_value(t, void_diagnostics.messages[0].code, "SEM034")
	testing.expect_value(t, void_diagnostics.messages[0].message, "'or_return' requires the current procedure to have at least one return value")
	named_diagnostics: stmt_case
	named_found, named_error := check_or_return_named({}, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return")
}

@(test)
or_exits_report_context :: proc(t: ^testing.T) {
	diagnostics: stmt_case
	found, check_error := check_or_return_end({}, "bool", "int", diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], context.allocator)
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM034")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign end value of type 'bool' to 'int' in 'or_return'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tProcedure return value type: int")
	defer_diagnostics: stmt_case
	defer_found, defer_error := check_or_return_defer({}, defer_diagnostics.messages[:], defer_diagnostics.labels[:], defer_diagnostics.text[:])
	testing.expect_value(t, defer_error, Error.None)
	testing.expect_value(t, defer_found, 1)
	testing.expect_value(t, defer_diagnostics.messages[0].message, "'or_return' cannot be used within a defer statement")
	branch_diagnostics: stmt_case
	branch_found, branch_error := check_or_branch_defer("or_break", false, {}, branch_diagnostics.messages[:], branch_diagnostics.labels[:], branch_diagnostics.text[:])
	testing.expect_value(t, branch_error, Error.None)
	testing.expect_value(t, branch_found, 1)
	testing.expect_value(t, branch_diagnostics.messages[0].message, "'or_break' cannot be used within a 'defer'")
	labeled_diagnostics: stmt_case
	labeled_found, labeled_error := check_or_branch_defer("or_continue", true, {}, labeled_diagnostics.messages[:], labeled_diagnostics.labels[:], labeled_diagnostics.text[:])
	testing.expect_value(t, labeled_error, Error.None)
	testing.expect_value(t, labeled_found, 1)
	testing.expect_value(t, labeled_diagnostics.messages[0].message, "A labelled 'or_continue' cannot be used within a 'defer'")
	break_diagnostics: stmt_case
	break_found, break_error := check_or_branch_contain(false, {}, break_diagnostics.messages[:], break_diagnostics.labels[:], break_diagnostics.text[:])
	testing.expect_value(t, break_error, Error.None)
	testing.expect_value(t, break_found, 1)
	testing.expect_value(t, break_diagnostics.messages[0].message, "'or_break' only allowed in non-inline loops or 'switch' statements")
	continue_diagnostics: stmt_case
	continue_found, continue_error := check_or_branch_contain(true, {}, continue_diagnostics.messages[:], continue_diagnostics.labels[:], continue_diagnostics.text[:])
	testing.expect_value(t, continue_error, Error.None)
	testing.expect_value(t, continue_found, 1)
	testing.expect_value(t, continue_diagnostics.messages[0].message, "'or_continue' only allowed in non-inline loops")
	switch_diagnostics: stmt_case
	switch_found, switch_error := check_or_continue_switch("lab", {}, switch_diagnostics.messages[:], switch_diagnostics.labels[:], switch_diagnostics.text[:])
	testing.expect_value(t, switch_error, Error.None)
	testing.expect_value(t, switch_found, 1)
	testing.expect_value(t, switch_diagnostics.messages[0].message, "Label 'lab' can only be used with 'or_break'")
	label_diagnostics: stmt_case
	label_found, label_error := check_or_label_mismatch("x", {}, label_diagnostics.messages[:], label_diagnostics.labels[:], label_diagnostics.text[:])
	testing.expect_value(t, label_error, Error.None)
	testing.expect_value(t, label_found, 1)
	testing.expect_value(t, label_diagnostics.messages[0].code, "SEM021")
	testing.expect_value(t, label_diagnostics.messages[0].message, "'x' is not a label")
	unused_diagnostics: stmt_case
	unused_found, unused_error := check_or_else_unused({}, "f() or_else q", unused_diagnostics.messages[:], unused_diagnostics.labels[:], unused_diagnostics.text[:])
	testing.expect_value(t, unused_error, Error.None)
	testing.expect_value(t, unused_found, 1)
	testing.expect_value(t, unused_diagnostics.messages[0].message, "Expression is not used: 'f() or_else q'")
	novalue_diagnostics: stmt_case
	novalue_found, novalue_error := check_or_no_value({}, "bool", novalue_diagnostics.messages[:], novalue_diagnostics.labels[:], novalue_diagnostics.text[:])
	testing.expect_value(t, novalue_error, Error.None)
	testing.expect_value(t, novalue_found, 1)
	testing.expect_value(t, novalue_diagnostics.messages[0].message, "'or_else' does not return a value, value is of type bool")
}
