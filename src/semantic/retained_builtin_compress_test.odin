package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_compress.
@(test)
retained_builtin_compress_preserves_single_operand :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(7)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(7)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	hint, _ := retained_typed_basic(f.artifact, .I32)
	input.expected_type = hint
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	untyped, _ := retained_untyped_basic(f.artifact, .Integer)
	equal, equal_error := types_equal(f.artifact, result.type, untyped)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
	if testing.expect(t, result.exact != 0) {
		value := (^Retained_Checker_Data)(f.checker).values[int(result.exact) - 1].value
		testing.expect_value(t, value.components[0].text, "7")
	}
}

// Reference: m3builtin_compress.
@(test)
retained_builtin_compress_checks_array_values_and_hint :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	untyped, _ := retained_untyped_basic(f.artifact, .Integer)
	one, _ := retained_store_exact(data, 0, exact_test_int("1"))
	for name in ([?]string{"x", "y", "z"}) {
		_, error := retained_universe_add(data, name, .Constant, {mode = .Constant, type = untyped, exact = one})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	integer, _ := retained_typed_basic(f.artifact, .Int)
	array, _ := artifact_array(f.artifact, integer, 3)
	equal, equal_error := types_equal(f.artifact, result.type, array)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)

	i32_type, _ := retained_typed_basic(f.artifact, .I32)
	i32_array, _ := artifact_array(f.artifact, i32_type, 3)
	hint, _ := artifact_distinct(f.artifact, i32_array)
	input.expected_type = hint
	result, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.type, hint)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
}

// Reference: m3builtin_compress_arity.
@(test)
retained_builtin_compress_rejects_empty_call :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L()", .Identifier) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 1, got 0")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
	}
}

// Reference: m3builtin_compress_tuple.
@(test)
retained_builtin_compress_infers_mixed_struct :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	boolean, _ := retained_typed_basic(f.artifact, .Bool)
	for example in ([?]struct {name: string, type: Type_ID}{{"x", integer}, {"y", boolean}, {"z", integer}}) {
		_, error := retained_universe_add(data, example.name, .Variable, {mode = .Variable, type = example.type})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	input := retained_builtin_test_input(&f)
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if testing.expect_value(t, error, Error.None) {
		members, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "v0", members, .Variable, integer, false, {})
		_, _ = artifact_symbol(f.artifact, "v1", members, .Variable, boolean, false, {})
		_, _ = artifact_symbol(f.artifact, "v2", members, .Variable, integer, false, {})
		expected, _ := retained_struct_type(f.artifact, members)
		same, same_error := types_equal(f.artifact, result.type, expected)
		testing.expect_value(t, same_error, Error.None)
		testing.expect(t, same)
	}
	array, _ := artifact_array(f.artifact, integer, 3)
	input.expected_type = array
	report = {builtins = entries[:]}
	_, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

// Reference: m3builtin_compress_tuple.
@(test)
retained_builtin_compress_unpacks_tuple_values :: proc(t: ^testing.T) {
	for example in 0..<6 {
		f: Retained_Builtin_Test
		one_arg := example == 0 || example == 3
		if !retained_builtin_simd_test_make(t, &f, 0 if one_arg else 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		second := boolean if example == 5 else integer
		tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = integer}, {type = second}})
		tuple_first := example == 0 || example == 3 || example == 4 || example == 5
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = tuple if tuple_first else integer})
		if !one_arg {
			_, _ = retained_universe_add(data, "y", .Variable, {mode = .Value, type = integer if tuple_first else tuple})
		}
		count := 2 if one_arg else 3
		expected, _ := artifact_array(f.artifact, integer, u64(count))
		input := retained_builtin_test_input(&f)
		if example != 2 && example != 3 {input.expected_type = expected}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
		if example == 5 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if example == 3 && testing.expect_value(t, error, Error.None) {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "v0", members, .Variable, integer, false, {})
			_, _ = artifact_symbol(f.artifact, "v1", members, .Variable, integer, false, {})
			struct_type, _ := retained_struct_type(f.artifact, members)
			same, same_error := types_equal(f.artifact, result.type, struct_type)
			testing.expect_value(t, same_error, Error.None)
			testing.expect(t, same)
		} else if testing.expect_value(t, error, Error.None) {
			same, same_error := types_equal(f.artifact, result.type, expected)
			testing.expect_value(t, same_error, Error.None)
			testing.expect(t, same)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_compress_tuple.
@(test)
retained_builtin_compress_names_all_tuple_fields :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 0) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	elements: [11]Tuple_Element
	for &element in elements {element.type = integer}
	tuple, _ := artifact_tuple(f.artifact, elements[:])
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = tuple})
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Compress_Values), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	selected, selection_error := retained_lookup_field(f.artifact, result.type, "v10", input.description, input.scratch)
	if !testing.expect_value(t, selection_error, Error.None) {return}
	defer delete(selected.path, input.scratch)
	type, type_error := symbol_type(f.artifact, selected.field)
	testing.expect_value(t, type_error, Error.None)
	testing.expect_value(t, type, integer)
}

@(test)
retained_builtin_compress_defers_degenerate_tuples :: proc(t: ^testing.T) {
	for count in 0..<2 {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		elements := [1]Tuple_Element{{type = integer}}
		tuple, _ := artifact_tuple(f.artifact, elements[:count])
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = tuple})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Compress_Values), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		retained_builtin_test_destroy(&f)
	}
}
