package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_memory_zero_volatile and m3builtin_memory_zero_volatile_bad_pointer.
@(test)
retained_builtin_memory_zero_volatile_preserves_effect_and_diagnostic :: proc(t: ^testing.T) {
	for valid in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
		x := rawptr if valid else integer
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = x})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = integer})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile), &report)
		if testing.expect_value(t, error, Error.None) {
			if valid {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Memory_Zero_Volatile)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Expected a pointer value for 'mem_zero_volatile', got int")
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_memory_copy and the pointer, count and negative cases.
@(test)
retained_builtin_memory_copy_checks_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, domain, message: string, span: source.Span}{
		{.Intrinsic_Mem_Copy_Non_Overlapping, "raw", "", {}},
		{.Intrinsic_Mem_Copy, "typed", "", {}},
		{.Intrinsic_Mem_Copy_Non_Overlapping, "destination", "Expected a pointer value for 'mem_copy_non_overlapping', got int", {1, 2, 3}},
		{.Intrinsic_Mem_Copy, "source", "Expected a pointer value for 'mem_copy', got int", {1, 4, 5}},
		{.Intrinsic_Mem_Copy, "boolean", "Expected an integer value for the number of bytes for 'mem_copy', got untyped bool", {1, 6, 7}},
		{.Intrinsic_Mem_Copy_Non_Overlapping, "negative", "Expected a non-negative integer value for the number of bytes for 'mem_copy_non_overlapping', got z", {1, 6, 7}},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
		pointer, _ := artifact_pointer(f.artifact, integer)
		multi, _ := artifact_multi_pointer(f.artifact, integer)
		x, y := rawptr, rawptr
		if example.domain == "typed" {x, y = pointer, multi}
		if example.domain == "destination" {x = integer}
		if example.domain == "source" {y = integer}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = x})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = y})
		length := Retained_Operand{mode = .Variable, type = integer}
		if example.domain == "typed" || example.domain == "negative" {
			length.type, _ = retained_untyped_basic(f.artifact, .Integer)
			text := "-1" if example.domain == "negative" else "4"
			length.exact, _ = retained_store_exact(data, 0, exact_test_int(text))
			length.mode = .Constant
		}
		if example.domain == "boolean" {
			length.type, _ = retained_untyped_basic(f.artifact, .Bool)
			length.exact, _ = retained_store_exact(data, 0, exact_bool(true))
			length.mode = .Constant
		}
		_, _ = retained_universe_add(data, "z", .Variable, length)
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			want := Addressing_Mode.Invalid if example.message != "" && example.domain != "negative" else Addressing_Mode.No_Value
			testing.expect_value(t, result.mode, want)
			if example.message == "" {
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Memory_Copy)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, example.span)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_memory_copy_defers_tuple_and_large_constant :: proc(t: ^testing.T) {
	for domain in ([2]string{"tuple", "large"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = rawptr})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = rawptr})
		length: Retained_Operand
		if domain == "tuple" {
			tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = integer}, {type = integer}})
			length = {mode = .Value, type = tuple}
		} else {
			unsigned, _ := retained_typed_basic(f.artifact, .U64)
			exact, _ := retained_store_exact(data, 0, exact_test_int("18446744073709551615"))
			length = {mode = .Constant, type = unsigned, exact = exact}
		}
		_, _ = retained_universe_add(data, "z", .Variable, length)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_memory_zero and the pointer, count and negative cases.
@(test)
retained_builtin_memory_zero_checks_operands :: proc(t: ^testing.T) {
	for example in ([?]struct {domain, message: string, span: source.Span}{
		{"raw", "", {}},
		{"typed", "", {}},
		{"pointer", "Expected a pointer value for 'mem_zero', got int", {1, 2, 3}},
		{"boolean", "Expected an integer value for the number of bytes for 'mem_zero', got untyped bool", {1, 4, 5}},
		{"negative", "Expected a non-negative integer value for the number of bytes for 'mem_zero', got y", {1, 4, 5}},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
		pointer, _ := artifact_pointer(f.artifact, integer)
		x := rawptr
		if example.domain == "typed" {x = pointer}
		if example.domain == "pointer" {x = integer}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = x})
		length := Retained_Operand{mode = .Variable, type = integer}
		if example.domain == "typed" || example.domain == "negative" {
			length.type, _ = retained_untyped_basic(f.artifact, .Integer)
			text := "-1" if example.domain == "negative" else "4"
			length.exact, _ = retained_store_exact(data, 0, exact_test_int(text))
			length.mode = .Constant
		}
		if example.domain == "boolean" {
			length.type, _ = retained_untyped_basic(f.artifact, .Bool)
			length.exact, _ = retained_store_exact(data, 0, exact_bool(true))
			length.mode = .Constant
		}
		_, _ = retained_universe_add(data, "y", .Variable, length)
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero), &report)
		if testing.expect_value(t, error, Error.None) {
			want := Addressing_Mode.Invalid if example.message != "" && example.domain != "negative" else Addressing_Mode.No_Value
			testing.expect_value(t, result.mode, want)
			if example.message == "" {
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Memory_Zero)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, example.span)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
