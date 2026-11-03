package semantic

import "../target"
import "core:testing"

// Reference: m3expr_default_types.
@(test)
retained_untyped_default_types :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	for example in ([?]struct {untyped: Retained_Untyped_Kind, typed: target.Basic_Kind}{
		{.Bool, .Bool}, {.Integer, .Int}, {.Float, .F64}, {.Complex, .Complex128},
		{.Quaternion, .Quaternion256}, {.String, .String}, {.Rune, .Rune},
	}) {
		untyped, untyped_error := retained_untyped_basic(artifact, example.untyped)
		if !testing.expect_value(t, untyped_error, Error.None) {return}
		actual, actual_error := retained_default_type(artifact, untyped)
		if !testing.expect_value(t, actual_error, Error.None) {return}
		info, info_error := retained_basic_info(artifact, actual)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.typed, example.typed)
	}
	for kind in ([?]Retained_Untyped_Kind{.Nil, .Uninit}) {
		untyped, error := retained_untyped_basic(artifact, kind)
		if !testing.expect_value(t, error, Error.None) {return}
		actual, actual_error := retained_default_type(artifact, untyped)
		testing.expect_value(t, actual_error, Error.None)
		testing.expect_value(t, actual, untyped)
	}
	typed, typed_error := retained_typed_basic(artifact, .I32)
	if !testing.expect_value(t, typed_error, Error.None) {return}
	named, distinct_error := artifact_distinct(artifact, typed)
	if !testing.expect_value(t, distinct_error, Error.None) {return}
	actual, actual_error := retained_default_type(artifact, named)
	testing.expect_value(t, actual_error, Error.None)
	testing.expect_value(t, actual, named)
	_, invalid_error := retained_default_type(artifact, 0)
	testing.expect_value(t, invalid_error, Error.Invalid_Type)
}

@(test)
retained_untyped_conversion_checks_exact_representability :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64(), scratch = context.allocator}
	fraction := Exact_Value{kind = .Rational, components = {{kind = .Rational, text = "3/2"}, {}, {}, {}}}
	whole := Exact_Value{kind = .Rational, components = {{kind = .Rational, text = "1"}, {}, {}, {}}}
	imaginary := exact_imaginary(.I, Exact_Scalar{kind = .Integer, text = "0"})
	for example in ([?]struct {
		source: Retained_Untyped_Kind,
		destination: target.Basic_Kind,
		value: Exact_Value,
		error: Error,
		output: string,
	}{
		{.Integer, .U8, exact_test_int("255"), .None, "255"},
		{.Integer, .U8, exact_test_int("256"), .Overflow, ""},
		{.Integer, .U8, exact_test_int("-1"), .Overflow, ""},
		{.Float, .I8, fraction, .Truncates, ""},
		{.Float, .I8, whole, .None, "1"},
		{.Bool, .Int, exact_bool(true), .Invalid_Value, ""},
		{.Complex, .I8, imaginary, .Truncates, ""},
		{.Complex, .F32, imaginary, .Invalid_Value, ""},
		{.String, .CString, exact_string("a\x00b"), .None, "a\x00b"},
		{.String, .CString16, exact_string("a\x00b"), .None, "a\x00\x00\x00b\x00"},
		{.String, .String16, exact_string("A\U0001f600B"), .None, "A\x00\x3d\xd8\x00\xdeB\x00"},
	}) {
		from, from_error := retained_untyped_basic(artifact, example.source)
		to, to_error := retained_typed_basic(artifact, example.destination)
		exact, exact_error := retained_store_exact(data, 0, example.value)
		if !testing.expect_value(t, from_error, Error.None) ||
		   !testing.expect_value(t, to_error, Error.None) ||
		   !testing.expect_value(t, exact_error, Error.None) {return}
		operand := Retained_Operand{mode = .Constant, type = from, exact = exact}
		prior_count := len(data.values)
		result, error := retained_convert_to_typed(input, operand, to)
		testing.expect_value(t, error, example.error)
		if error != .None {
			testing.expect_value(t, len(data.values), prior_count)
			continue
		}
		testing.expect_value(t, result.type, to)
		value := data.values[int(result.exact) - 1].value
		if value.kind == .String || value.kind == .String16 {
			testing.expect_value(t, value.string_value, example.output)
		} else {
			testing.expect_value(t, value.components[0].text, example.output)
		}
		testing.expect_value(t, data.values[int(exact) - 1].value, example.value)
	}
	from, _ := retained_untyped_basic(artifact, .Integer)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	named, _ := artifact_distinct(artifact, byte_type)
	exact, _ := retained_store_exact(data, 0, exact_test_int("5"))
	result, result_error := retained_convert_to_typed(input, {mode = .Constant, type = from, exact = exact}, named)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result.type, named)
	different, _ := retained_typed_basic(artifact, .I64)
	typed := Retained_Operand{mode = .Value, type = byte_type}
	result, result_error = retained_convert_to_typed(input, typed, different)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result, typed)

	long_text: [100]u8
	for &byte in long_text {byte = 'a'}
	string_type, _ := retained_untyped_basic(artifact, .String)
	string16_type, _ := retained_typed_basic(artifact, .String16)
	long_exact, _ := retained_store_exact(data, 0, exact_string(string(long_text[:])))
	long_operand := Retained_Operand{mode = .Constant, type = string_type, exact = long_exact}
	allowed, allowed_error := retained_is_assignable_to(input, long_operand, string16_type, false)
	testing.expect_value(t, allowed_error, Error.None)
	testing.expect(t, allowed)
	long_result, long_error := retained_convert_to_typed(input, long_operand, string16_type)
	testing.expect_value(t, long_error, Error.None)
	long_value := data.values[int(long_result.exact) - 1].value
	length, length_error := exact_string16_len(long_value)
	testing.expect_value(t, length_error, Error.None)
	testing.expect_value(t, length, 100)
	last, last_error := exact_string16_index(long_value, 99)
	testing.expect_value(t, last_error, Error.None)
	testing.expect_value(t, last, u16('a'))
	invalid_exact, _ := retained_store_exact(data, 0, exact_string("\xff"))
	invalid_operand := Retained_Operand{mode = .Constant, type = string_type, exact = invalid_exact}
	invalid_result, invalid_error := retained_convert_to_typed(input, invalid_operand, string16_type)
	testing.expect_value(t, invalid_error, Error.None)
	testing.expect(t, data.values[int(invalid_result.exact) - 1].value.string16_null)
	_, nonstring_error := retained_convert_to_typed(input, {mode = .Value, type = from}, string16_type)
	testing.expect_value(t, nonstring_error, Error.Invalid_Value)
}

@(test)
retained_assignability_basic_pointer_and_broadcast :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64(), scratch = context.allocator}
	integer, _ := retained_typed_basic(artifact, .Int)
	unsigned, _ := retained_typed_basic(artifact, .U8)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	float, _ := retained_typed_basic(artifact, .F32)
	wide_float, _ := retained_typed_basic(artifact, .F64)
	complex, _ := retained_typed_basic(artifact, .Complex64)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	nil_type, _ := retained_untyped_basic(artifact, .Nil)
	uninit_type, _ := retained_untyped_basic(artifact, .Uninit)
	untyped_int, _ := retained_untyped_basic(artifact, .Integer)
	untyped_bool, _ := retained_untyped_basic(artifact, .Bool)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	array, _ := artifact_array(artifact, unsigned, 3)
	square, _ := artifact_matrix(artifact, unsigned, 2, 2)
	rectangle, _ := artifact_matrix(artifact, unsigned, 2, 3)
	five, _ := retained_store_exact(data, 0, exact_test_int("5"))
	overflow, _ := retained_store_exact(data, 0, exact_test_int("256"))
	truth, _ := retained_store_exact(data, 0, exact_bool(true))
	for example in ([?]struct {value: Retained_Operand, goal: Type_ID, allowed: bool}{
		{{mode = .Value, type = nil_type}, boolean, false},
		{{mode = .Value, type = nil_type}, pointer, true},
		{{mode = .Value, type = uninit_type}, integer, true},
		{{mode = .Constant, type = untyped_int, exact = five}, unsigned, true},
		{{mode = .Constant, type = untyped_int, exact = overflow}, unsigned, false},
		{{mode = .Constant, type = untyped_bool, exact = truth}, integer, true},
		{{mode = .Value, type = untyped_int}, wide_float, false},
		{{mode = .Value, type = float}, complex, true},
		{{mode = .Value, type = wide_float}, complex, false},
		{{mode = .Value, type = unsigned}, integer, false},
		{{mode = .Value, type = pointer}, multi, true},
		{{mode = .Value, type = pointer}, raw, true},
		{{mode = .Constant, type = untyped_int, exact = five}, array, true},
		{{mode = .Constant, type = untyped_int, exact = five}, square, true},
		{{mode = .Constant, type = untyped_int, exact = five}, rectangle, false},
	}) {
		count := len(data.values)
		allowed, error := retained_is_assignable_to(input, example.value, example.goal, true)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
		testing.expect_value(t, len(data.values), count)
	}
}

@(test)
retained_operator_category_rules :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	for example in ([?]struct {kind: target.Basic_Kind, op: Exact_Binary, allowed: bool}{
		{.Bool, .And, true}, {.B32, .Logical_Or, true}, {.Bool, .Add, false},
		{.Int, .Shl, true}, {.F32, .Modulo, false},
		{.Complex64, .Mul, true}, {.Quaternion128, .Div, true},
		{.Bool, .And_Not, false}, {.I32, .And_Not, true},
		{.CString16, .Add, true}, {.String, .Sub, false},
	}) {
		type, error := retained_typed_basic(artifact, example.kind)
		if !testing.expect_value(t, error, Error.None) {return}
		allowed, allowed_error := retained_binary_allowed(artifact, type, example.op)
		testing.expect_value(t, allowed_error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
	}
	for example in ([?]struct {kind: target.Basic_Kind, op: Exact_Comparison, allowed: bool}{
		{.Bool, .Equal, true}, {.Bool, .Less, false},
		{.Complex64, .Equal, true}, {.Complex64, .Less, false},
		{.Rawptr, .Less, true}, {.String16, .Greater, true},
	}) {
		type, error := retained_typed_basic(artifact, example.kind)
		if !testing.expect_value(t, error, Error.None) {return}
		allowed, allowed_error := retained_comparison_allowed(artifact, type, example.op)
		testing.expect_value(t, allowed_error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
	}
	boolean, _ := retained_typed_basic(artifact, .Bool)
	named, _ := artifact_distinct(artifact, boolean)
	allowed, error := retained_unary_allowed(artifact, named, .Not)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, allowed)
	allowed, error = retained_unary_allowed(artifact, named, .Negate)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !allowed)
	nil_type, _ := retained_untyped_basic(artifact, .Nil)
	_, unsupported := retained_binary_allowed(artifact, nil_type, .Add)
	testing.expect_value(t, unsupported, Error.Invalid_Kind)
}

// Reference: m3expr_zero_division_policy.
@(test)
retained_integer_division_policy_controls_exact_folding :: proc(t: ^testing.T) {
	for example in ([?]struct {mode: Integer_Division_By_Zero, quotient, remainder: string}{
		{.Zero, "0", "5"},
		{.Self, "5", "0"},
		{.All_Bits, "-1", "5"},
	}) {
		policy, policy_error := retained_integer_zero_policy(Check_Options{integer_division_by_zero = example.mode})
		if !testing.expect_value(t, policy_error, Error.None) {return}
		buffer: [32]u8
		for operation in ([?]Exact_Binary{.Div, .Rem, .Modulo}) {
			value, error := exact_binary(operation, exact_test_int("5"), exact_test_int("0"), {zero_policy = policy}, buffer[:], context.allocator)
			if !testing.expect_value(t, error, Error.None) {return}
			expected := example.quotient if operation == .Div else example.remainder
			testing.expect_value(t, value.components[0].text, expected)
		}
	}
	for mode in ([?]Integer_Division_By_Zero{.Unspecified, .Trap}) {
		policy, policy_error := retained_integer_zero_policy(Check_Options{integer_division_by_zero = mode})
		if !testing.expect_value(t, policy_error, Error.None) {return}
		buffer: [32]u8
		_, error := exact_binary(.Div, exact_test_int("5"), exact_test_int("0"), {zero_policy = policy}, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.Division_By_Zero)
	}
}
