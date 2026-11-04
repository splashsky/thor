package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_type_proc_members and m3builtin_type_proc_member_oob.
@(test)
retained_builtin_type_proc_member_selects_ordered_types :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Type_Proc_Parameter_Type, .Intrinsic_Type_Proc_Return_Type}) {
		for index in ([?]string{"0", "1", "-1", "2"}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			integer, _ := retained_typed_basic(f.artifact, .I32)
			boolean, _ := retained_typed_basic(f.artifact, .Bool)
			params, _ := artifact_scope(f.artifact, 0, .Block)
			results, _ := artifact_scope(f.artifact, 0, .Block)
			_ = retained_proc_add(f.artifact, params, results, false, "x", integer, {})
			_ = retained_proc_add(f.artifact, params, results, false, "y", boolean, {})
			_ = retained_proc_add(f.artifact, params, results, true, "r", boolean, {})
			signature, _ := retained_proc_type(f.artifact, params, results, "contextless")
			_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = signature})
			untyped, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int(index))
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			valid := index == "0" || index == "1" && kind == .Intrinsic_Type_Proc_Parameter_Type
			if valid {
				if testing.expect_value(t, error, Error.None) {
					expected := integer if kind == .Intrinsic_Type_Proc_Parameter_Type && index == "0" else boolean
					testing.expect_value(t, result.mode, Addressing_Mode.Type)
					testing.expect_value(t, result.type, expected)
				}
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_type_proc_counts and m3builtin_type_proc_count_bad.
@(test)
retained_builtin_type_proc_counts_check_complete_signatures :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Intrinsic_Type_Proc_Parameter_Count, .Intrinsic_Type_Proc_Return_Count}) {
		for valid in ([2]bool{true, false}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			integer, _ := retained_typed_basic(f.artifact, .I32)
			params, _ := artifact_scope(f.artifact, 0, .Block)
			results, _ := artifact_scope(f.artifact, 0, .Block)
			_ = retained_proc_add(f.artifact, params, results, false, "x", integer, {})
			_ = retained_proc_add(f.artifact, params, results, false, "_", integer, {})
			_ = retained_proc_add(f.artifact, params, results, true, "r", integer, {})
			signature, _ := retained_proc_type(f.artifact, params, results, "contextless")
			type := signature if valid else integer
			_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
			input := retained_builtin_test_input(&f)
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
			if testing.expect_value(t, error, Error.None) {
				expected := "2" if valid && kind == .Intrinsic_Type_Proc_Parameter_Count else "1" if valid else "0"
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, expected)
				if valid {
					testing.expect_value(t, sink.message_count, 0)
				} else if testing.expect_value(t, sink.message_count, 1) {
					expected_message := "Expected a procedure type for 'type_proc_parameter_count'" if kind == .Intrinsic_Type_Proc_Parameter_Count else "Expected a procedure type for 'type_proc_return_count'"
					testing.expect_value(t, messages[0].message, expected_message)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_intrinsic_type_predicates.
@(test)
retained_builtin_type_queries_fold_represented_types :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, domain: string, value: bool}{
		{.Intrinsic_Type_Is_Array, "array", true},
		{.Intrinsic_Type_Is_Array, "slice", false},
		{.Intrinsic_Type_Is_Array, "enum_array", false},
		{.Intrinsic_Type_Is_Enumerated_Array, "enum_array", true},
		{.Intrinsic_Type_Is_Enumerated_Array, "array", false},
		{.Intrinsic_Type_Is_Union, "union", true},
		{.Intrinsic_Type_Is_Union, "integer", false},
		{.Intrinsic_Type_Is_Integer, "integer", true},
		{.Intrinsic_Type_Is_Integer, "unsigned_enum", false},
		{.Intrinsic_Type_Is_Unsigned, "unsigned_enum", true},
		{.Intrinsic_Type_Is_Unsigned, "signed_enum", false},
		{.Intrinsic_Type_Is_Unsigned, "integer", false},
		{.Intrinsic_Type_Is_Proc, "procedure", true},
		{.Intrinsic_Type_Is_Proc, "pointer", false},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "pointer", true},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "multi_pointer", true},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "procedure", true},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "rawptr", true},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "cstring", true},
		{.Intrinsic_Type_Is_Internally_Pointer_Like, "slice", false},
		{.Intrinsic_Type_Is_Comparable, "integer", true},
		{.Intrinsic_Type_Is_Comparable, "array", true},
		{.Intrinsic_Type_Is_Comparable, "slice", false},
		{.Intrinsic_Type_Is_Comparable, "record_integer", true},
		{.Intrinsic_Type_Is_Comparable, "record_slice", false},
		{.Intrinsic_Type_Is_Float, "float", true},
		{.Intrinsic_Type_Is_Float, "signed_enum", false},
		{.Intrinsic_Type_Is_Numeric, "signed_enum", true},
		{.Intrinsic_Type_Is_Numeric, "complex_array", true},
		{.Intrinsic_Type_Is_Numeric, "slice", false},
		{.Intrinsic_Type_Is_Ordered, "signed_enum", true},
		{.Intrinsic_Type_Is_Ordered, "rawptr", true},
		{.Intrinsic_Type_Is_Ordered, "pointer", true},
		{.Intrinsic_Type_Is_Ordered, "array", false},
		{.Intrinsic_Type_Is_Ordered_Numeric, "signed_enum", true},
		{.Intrinsic_Type_Is_Ordered_Numeric, "string", false},
		{.Intrinsic_Type_Is_Enum, "signed_enum", true},
		{.Intrinsic_Type_Is_Enum, "integer", false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		type := integer
		switch example.domain {
		case "array":
			base, _ := artifact_array(f.artifact, integer, 3)
			type, _ = artifact_distinct(f.artifact, base)
		case "slice": type, _ = artifact_slice(f.artifact, integer)
		case "pointer": type, _ = artifact_pointer(f.artifact, integer)
		case "multi_pointer": type, _ = artifact_multi_pointer(f.artifact, integer)
		case "rawptr": type, _ = retained_typed_basic(f.artifact, .Rawptr)
		case "cstring": type, _ = retained_typed_basic(f.artifact, .CString)
		case "string": type, _ = retained_typed_basic(f.artifact, .String)
		case "float":
			base, _ := retained_typed_basic(f.artifact, .F32)
			type, _ = artifact_distinct(f.artifact, base)
		case "complex_array":
			base, _ := retained_typed_basic(f.artifact, .Complex64)
			type, _ = artifact_array(f.artifact, base, 2)
		case "record_integer", "record_slice":
			members, _ := artifact_scope(f.artifact, 0, .Block)
			field_type := integer
			if example.domain == "record_slice" {field_type, _ = artifact_slice(f.artifact, integer)}
			_, _ = artifact_symbol(f.artifact, "field", members, .Variable, field_type, false, {})
			type, _ = retained_struct_type(f.artifact, members)
		case "union":
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "", members, .Variable, integer, false, {})
			base, _ := retained_union_type(f.artifact, members)
			type, _ = artifact_distinct(f.artifact, base)
		case "procedure":
			params, _ := artifact_scope(f.artifact, 0, .Block)
			results, _ := artifact_scope(f.artifact, 0, .Block)
			type, _ = retained_proc_type(f.artifact, params, results, "contextless")
		case "unsigned_enum", "signed_enum", "enum_array":
			base, _ := retained_typed_basic(f.artifact, .U8 if example.domain == "unsigned_enum" else .I8)
			members, _ := artifact_scope(f.artifact, 0, .Block)
			type, _ = retained_enum_type(f.artifact, members, base, retained_builtin_test_input(&f).description)
			_, _ = retained_enum_add(f.artifact, type, 0, "One", exact_test_int("1"), false, {}, retained_builtin_test_input(&f).description, context.allocator)
			_ = retained_enum_finish(f.artifact, type)
			if example.domain == "enum_array" {
				type, _ = retained_enumerated_array(f.artifact, integer, type, context.allocator)
			}
		}
		_, add_error := retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			basic, basic_error := retained_basic_info(f.artifact, result.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.value)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_comparable_defers_unproved_struct :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	type, _ := artifact_struct(f.artifact, members)
	_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Comparable), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

// Reference: m3builtin_intrinsic_type_predicates and m3builtin_intrinsic_type_struct_non_struct.
@(test)
retained_builtin_type_struct_field_count_checks_domain :: proc(t: ^testing.T) {
	for count in ([3]int{0, 3, -1}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		type := integer
		if count >= 0 {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			names := [3]string{"a", "b", "_"}
			for i in 0..<count {
				_, _ = artifact_symbol(f.artifact, names[i], members, .Variable, integer, false, {})
			}
			type, _ = retained_struct_type(f.artifact, members)
		}
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Struct_Field_Count), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			want := "3" if count == 3 else "0"
			testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, want)
			if count < 0 && testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a struct type for 'type_struct_field_count'")
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
			} else if count >= 0 {
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_type_non_type.
@(test)
retained_builtin_type_predicate_rejects_value_with_false_recovery :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [96]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Array), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect(t, !data.values[int(result.exact) - 1].value.boolean)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expected a type for 'type_is_array', got 'x'")
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
		}
	}
}

@(test)
retained_builtin_type_query_defers_tuple_argument :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = integer}, {type = integer}})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = tuple})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Array), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
