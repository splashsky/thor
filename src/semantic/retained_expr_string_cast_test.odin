package semantic

import "../target"
import "core:testing"

// Reference: m3fmt_string_cast, m3fmt_string_cast_wasm and their wrapped forms.
@(test)
retained_constant_string_casts_preserve_encoding :: proc(t: ^testing.T) {
	fixture: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
		retained_builtin_test_destroy(&fixture)
		return
	}
	defer retained_builtin_test_destroy(&fixture)
	data := (^Retained_Checker_Data)(fixture.checker)
	untyped, _ := retained_untyped_basic(fixture.artifact, .String)
	for description in ([?]target.Description{target.windows_amd64(), target.js_wasm32()}) {
		for kind in ([?]target.Basic_Kind{.String, .CString, .String16, .CString16}) {
			destination, _ := retained_typed_basic(fixture.artifact, kind)
			for named in ([?]bool{false, true}) {
				if named {destination, _ = artifact_distinct(fixture.artifact, destination)}
				exact, exact_error := retained_store_exact(data, 0, exact_string("A\u03a9\U0001f642"))
				if !testing.expect_value(t, exact_error, Error.None) {return}
				input := retained_builtin_test_input(&fixture)
				input.description = description
				report: Uncovered_Report
				value, error := retained_cast_value(input, &report, {
					mode = .Constant, type = untyped, exact = exact,
				}, destination, false)
				if !testing.expect_value(t, error, Error.None) {continue}
				testing.expect_value(t, value.mode, Addressing_Mode.Constant)
				testing.expect_value(t, value.type, destination)
				if !testing.expect(t, value.exact != 0) {continue}
				stored := data.values[int(value.exact) - 1].value
				if kind == .String16 || kind == .CString16 {
					testing.expect_value(t, stored.kind, Exact_Kind.String16)
					length, length_error := exact_string16_len(stored)
					testing.expect_value(t, length_error, Error.None)
					testing.expect_value(t, length, 4)
				} else {
					testing.expect_value(t, stored.kind, Exact_Kind.String)
					testing.expect_value(t, stored.string_value, "A\u03a9\U0001f642")
				}
			}
		}
	}
}
