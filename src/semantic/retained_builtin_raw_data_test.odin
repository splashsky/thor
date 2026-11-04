package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_raw_data and m3builtin_raw_data_composites.
@(test)
retained_builtin_raw_data_preserves_element_identity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	element, _ := retained_typed_basic(f.artifact, .U16)
	named, _ := artifact_distinct(f.artifact, element)
	array, _ := artifact_array(f.artifact, named, 3)
	pointer, _ := artifact_pointer(f.artifact, array)
	multi_pointer, _ := artifact_multi_pointer(f.artifact, array)
	matrix_type, _ := artifact_matrix(f.artifact, named, 2, 2)
	matrix_pointer, _ := artifact_pointer(f.artifact, matrix_type)
	slice, _ := artifact_slice(f.artifact, named)
	dynamic_array, _ := retained_dynamic_array(f.artifact, named)
	index_base, _ := retained_typed_basic(f.artifact, .U8)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	index, _ := retained_enum_type(f.artifact, members, index_base, input.description)
	_, _ = retained_enum_add(f.artifact, index, 0, "A", exact_test_int("0"), false, {}, input.description, context.allocator)
	_ = retained_enum_finish(f.artifact, index)
	indexed_array, _ := retained_enumerated_array(f.artifact, named, index, context.allocator)
	indexed_pointer, _ := artifact_pointer(f.artifact, indexed_array)
	vector, _ := retained_simd_type(f.artifact, named, 4)
	vector_pointer, _ := artifact_multi_pointer(f.artifact, vector)
	fixed, _ := retained_fixed_dynamic_array(f.artifact, named, 5)
	fixed_pointer, _ := artifact_pointer(f.artifact, fixed)
	for domain in ([8]Type_ID{pointer, multi_pointer, matrix_pointer, slice, dynamic_array, indexed_pointer, vector_pointer, fixed_pointer}) {
		report: Uncovered_Report
		result, error := retained_builtin_raw_data(input, Builtin_ID(Builtin_Kind.Raw_Data), &report, node, {mode = .Variable, type = domain})
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		info, info_error := type_info(f.artifact, result.type)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.Multi_Pointer)
		testing.expect_value(t, info.elem_a, named)
	}
	for item in ([2]struct {string_type, element_type: target.Basic_Kind}{{.String, .U8}, {.String16, .U16}}) {
		domain, _ := retained_typed_basic(f.artifact, item.string_type)
		report: Uncovered_Report
		result, error := retained_builtin_raw_data(input, Builtin_ID(Builtin_Kind.Raw_Data), &report, node, {mode = .Value, type = domain})
		if !testing.expect_value(t, error, Error.None) {return}
		info, _ := type_info(f.artifact, result.type)
		basic, basic_error := retained_basic_info(f.artifact, info.elem_a)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.typed, item.element_type)
	}
}

// Reference: m3builtin_raw_data_invalid and m3builtin_raw_data_literal.
@(test)
retained_builtin_raw_data_rejects_noncontainer_basic :: proc(t: ^testing.T) {
	for item in ([2]struct {spelling: string, token: type_of((syntax.Token{}).kind), message: string}{
		{"L(3)", .Integer, "'raw_data' expects a string, slice, dynamic array, or pointer to array type, got untyped integer"},
		{"L(\"a\")", .String, "'raw_data' expects a string, slice, dynamic array, or pointer to array type, got untyped string"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, item.spelling, item.token) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		spelling := item.spelling
		input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
		input.text_reader = {decode = retained_literal_test_text}
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Raw_Data), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, item.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, u64(len(item.spelling))})
		}
		retained_builtin_test_destroy(&f)
	}
}
