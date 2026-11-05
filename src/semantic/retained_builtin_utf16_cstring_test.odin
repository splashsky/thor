package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_constant_utf16_cstring.
@(test)
retained_builtin_utf16_cstring_retains_source_and_hint :: proc(t: ^testing.T) {
	for hint in ([3]int{0, 1, 2}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		string_type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string("A\U0001f600\x00B"))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = string_type, exact = exact})
		input := retained_builtin_test_input(&f)
		if hint == 1 {
			base, _ := retained_typed_basic(f.artifact, .CString16)
			input.expected_type, _ = artifact_distinct(f.artifact, base)
		} else if hint == 2 {
			input.expected_type, _ = retained_typed_basic(f.artifact, .I32)
		}

		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Constant_UTF16_CString), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			if hint == 1 {
				testing.expect_value(t, result.type, input.expected_type)
			} else {
				info, _ := type_info(f.artifact, result.type)
				testing.expect_value(t, info.kind, Type_Kind.Multi_Pointer)
				basic, _ := retained_basic_info(f.artifact, info.elem_a)
				testing.expect_value(t, basic.typed, target.Basic_Kind.U16)
			}
			output: [16]u8
			count, copy_error := retained_utf16_cstring_source(f.checker, result, output[:])
			if testing.expect_value(t, copy_error, Error.None) {
				testing.expect_value(t, string(output[:count]), "A\U0001f600\x00B")
			}
			count, copy_error = retained_utf16_cstring_source(f.checker, result, output[:1])
			testing.expect_value(t, count, 0)
			testing.expect_value(t, copy_error, Error.Too_Small)
		}
		retained_builtin_test_destroy(&f)
	}
}
