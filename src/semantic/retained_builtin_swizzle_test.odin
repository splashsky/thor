package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_swizzle.
@(test)
retained_builtin_swizzle_array_types_and_modes :: proc(t: ^testing.T) {
	for example in ([?]struct {count: u64, mode: Addressing_Mode, hint: bool}{
		{2, .Variable, false}, {3, .Value, false}, {3, .Variable, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		elem, _ := retained_typed_basic(f.artifact, .I32)
		array, _ := artifact_array(f.artifact, elem, example.count)
		named, _ := artifact_distinct(f.artifact, array)
		hint_array, _ := artifact_array(f.artifact, elem, 2)
		hint, _ := artifact_distinct(f.artifact, hint_array)
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = example.mode, type = named})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		for name, i in ([?]string{"y", "z"}) {
			value := exact_test_int("0")
			if i == 1 {value = exact_test_int("1")}
			exact, _ := retained_store_exact(data, 0, value)
			_, add_error = retained_universe_add(data, name, .Constant, {mode = .Constant, type = integer, exact = exact})
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}

		// Reference: m3builtin_swizzle_nonconstant and m3builtin_swizzle_indices.
		@(test)
		retained_builtin_swizzle_checks_index_kind_and_count :: proc(t: ^testing.T) {
			for no_indices in ([2]bool{false, true}) {
				f: Retained_Builtin_Test
				ok := retained_builtin_test_make(t, &f, "L(x)", .Identifier) if no_indices else retained_builtin_minmax_test_make(t, &f)
				if !ok {retained_builtin_test_destroy(&f); return}
				if no_indices {
					universe, _ := artifact_scope(f.artifact, 0, .Universe)
					if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {
						retained_builtin_test_destroy(&f)
						return
					}
					f.scope = universe
				}
				data := (^Retained_Checker_Data)(f.checker)
				elem, _ := retained_typed_basic(f.artifact, .I32)
				array, _ := artifact_array(f.artifact, elem, 3)
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = array})
				if !no_indices {
					_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = elem})
				}
				input := retained_builtin_test_input(&f)
				messages: [1]diagnostic.Message
				text: [192]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input.diagnostics = &sink
				report: Uncovered_Report
				result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Swizzle), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						message := "Not enough 'swizzle' indices, 0 < 2" if no_indices else "Indices to 'swizzle' must be constant integers"
						primary := source.Span{1, 0, 4} if no_indices else source.Span{1, 4, 5}
						testing.expect_value(t, messages[0].message, message)
						testing.expect_value(t, messages[0].primary, primary)
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		input := retained_builtin_test_input(&f)
		if example.hint {input.expected_type = hint}
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Swizzle), &report)
		if testing.expect_value(t, error, Error.None) {
			want_mode := Addressing_Mode.Swizzle_Value
			if example.mode == .Variable {want_mode = .Swizzle_Variable}
			testing.expect_value(t, result.mode, want_mode)
			if example.hint {
				testing.expect_value(t, result.type, hint)
			} else if example.count == 2 {
				testing.expect_value(t, result.type, named)
			} else {
				info, info_error := type_info(f.artifact, result.type)
				testing.expect_value(t, info_error, Error.None)
				testing.expect_value(t, info.kind, Type_Kind.Array)
				testing.expect_value(t, info.elem_a, elem)
				testing.expect_value(t, info.count, u64(2))
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_swizzle_negative and m3builtin_swizzle_bounds.
@(test)
retained_builtin_swizzle_checks_index_bounds :: proc(t: ^testing.T) {
	for example in ([?]struct {index, message: string}{
		{"-1", "Negative 'swizzle' index"},
		{"3", "'swizzle' index exceeds length"},
		{"9999999999999999999999999999999999999999", "'swizzle' index exceeds length"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		elem, _ := retained_typed_basic(f.artifact, .I32)
		array, _ := artifact_array(f.artifact, elem, 3)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = array})
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		for item in ([?]struct{name, value: string}{{"y", example.index}, {"z", "0"}}) {
			exact, _ := retained_store_exact(data, 0, exact_test_int(item.value))
			_, _ = retained_universe_add(data, item.name, .Constant, {mode = .Constant, type = integer, exact = exact})
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Swizzle), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
