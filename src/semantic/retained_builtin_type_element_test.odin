package semantic

import "core:testing"

// Reference: m3builtin_type_elem and m3builtin_type_elem_wrapped.
@(test)
retained_builtin_type_element_extracts_one_level :: proc(t: ^testing.T) {
	for kind in 0..<6 {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I32)
		type: Type_ID
		switch kind {
		case 0: type, _ = artifact_pointer(f.artifact, element)
		case 1:
			type, _ = artifact_array(f.artifact, element, 4)
			type, _ = artifact_distinct(f.artifact, type)
		case 2: type, _ = retained_simd_type(f.artifact, element, 4)
		case 3:
			type, _ = retained_typed_basic(f.artifact, .Complex64)
			element, _ = retained_typed_basic(f.artifact, .F32)
		case 4:
			type, _ = retained_typed_basic(f.artifact, .String)
			element = type
		case 5:
			type, _ = artifact_multi_pointer(f.artifact, element)
			element = type
		}
		_, add_error := retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Elem_Type), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Type)
			same, same_error := types_equal(f.artifact, result.type, element)
			testing.expect_value(t, same_error, Error.None)
			testing.expect(t, same)
		}
		retained_builtin_test_destroy(&f)
	}
}
