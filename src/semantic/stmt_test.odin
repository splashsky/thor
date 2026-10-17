package semantic

import "../diagnostic"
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
	return Declare_Value{value = Operand{constant = operator_const(t, artifact, 0, text)}}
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
	found, check_error := check_return(artifact, results[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	bare_diagnostics: stmt_case
	bare_found, bare_error := check_return(artifact, nil, false, nil, {}, stmt_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:])
	testing.expect_value(t, bare_error, Error.None)
	testing.expect_value(t, bare_found, 0)
	named_diagnostics: stmt_case
	named_found, named_error := check_return(artifact, results[:], true, nil, {}, stmt_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 0)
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
	found, check_error := check_return(artifact, results[:], false, nil, {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 return values, got 0.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
returns_reject_void_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: stmt_case
	one := [?]Declare_Value{stmt_value(t, artifact, "1")}
	found, check_error := check_return(artifact, nil, false, one[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "No return values expected.")
	many_diagnostics: stmt_case
	many := [?]Declare_Value{stmt_value(t, artifact, "1"), stmt_value(t, artifact, "2")}
	many_found, many_error := check_return(artifact, nil, false, many[:], {}, stmt_description(), scratch, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].message, "No return values expected.")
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
	if int_type == 0 || string_type == 0 || f64 == 0 || i32 == 0 {
		return
	}
	diagnostics: stmt_case
	results := [?]Type_ID{int_type, string_type}
	values := [?]Declare_Value{{value = Operand{constant = operator_string_const(t, artifact, 0, "s")}}, stmt_value(t, artifact, "1")}
	found, check_error := check_return(artifact, results[:], false, values[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '\"s\"' to 'int' from 'untyped string'.")
	testing.expect_value(t, diagnostics.messages[1].message, "Cannot convert untyped value '1' to 'string' from 'untyped integer'.")
	typed_diagnostics: stmt_case
	single := [?]Type_ID{f64}
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}}}
	typed_found, typed_error := check_return(artifact, single[:], false, five[:], {}, stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in return statement.")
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
	found, check_error := check_return(artifact, single[:], false, pair[:], {}, stmt_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM018")
	testing.expect_value(t, diagnostics.messages[0].message, "Expected 1 return values, got 2.")
	untyped_diagnostics: stmt_case
	dual := [?]Type_ID{int_type, int_type}
	one := [?]Declare_Value{stmt_value(t, artifact, "1")}
	untyped_found, untyped_error := check_return(artifact, dual[:], false, one[:], {}, stmt_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_found, 1)
	testing.expect_value(t, untyped_diagnostics.messages[0].message, "Expected 2 return values, got 1 (untyped integer).")
	typed_diagnostics: stmt_case
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}}}
	typed_found, typed_error := check_return(artifact, dual[:], false, five[:], {}, stmt_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Expected 2 return values, got 1 (i32).")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
