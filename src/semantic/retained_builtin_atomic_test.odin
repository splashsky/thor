package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_atomic_load and m3builtin_atomic_load_invalid.
@(test)
retained_builtin_atomic_load_checks_pointee :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, invalid_struct, nonpointer, pointer_element: bool}{
		{.I32, false, false, false}, {.Bool, false, false, false}, {.F32, false, false, false},
		{.Rawptr, false, false, false}, {.CString, false, false, false},
		{.I32, false, false, true}, {.I32, true, false, false}, {.I32, false, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, example.kind)
		if example.invalid_struct {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			element, _ = retained_struct_type(f.artifact, members)
		} else if example.kind == .I32 && !example.nonpointer {
			element, _ = artifact_distinct(f.artifact, element)
		}

		// Reference: m3builtin_atomic_exchange_explicit and m3builtin_atomic_exchange_order.
		@(test)
		retained_builtin_atomic_exchange_checks_nominal_constant_order :: proc(t: ^testing.T) {
			for example in ([?]struct {number: string, known, other_type, variable, valid: bool}{
				{"0", true, false, false, true},
				{"5", true, false, false, true},
				{"-1", true, false, false, false},
				{"6", true, false, false, false},
				{"0", false, false, false, false},
				{"0", true, true, false, false},
				{"0", true, false, true, false},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
				metadata := Retained_Intrinsics_Metadata{
					target_known = true, description = target.windows_amd64(), atomic_memory_order_known = example.known,
				}
				if !testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None) {
					retained_builtin_test_destroy(&f); return
				}
				element, _ := retained_typed_basic(f.artifact, .I32)
				pointer, _ := artifact_pointer(f.artifact, element)
				integer, _ := retained_untyped_basic(f.artifact, .Integer)
				replacement, _ := retained_store_exact(data, 0, exact_test_int("7"))
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
				_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = replacement})
				order_type := element
				if example.known {
					_, order_type, _ = retained_intrinsics_atomic_memory_order(f.checker)
					if example.other_type {order_type = element}
				}
				order, _ := retained_store_exact(data, 0, exact_test_int(example.number))
				mode := Addressing_Mode.Variable if example.variable else Addressing_Mode.Constant
				kind := Symbol_Kind.Variable if example.variable else Symbol_Kind.Constant
				_, _ = retained_universe_add(data, "z", kind, {mode = mode, type = order_type, exact = order})
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), &report)
				if example.valid {
					if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.mode, Addressing_Mode.Value)
						testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Read_Modify_Write)
						testing.expect_value(t, result.type, element)
					}
				} else {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				}
				if example.known && !example.other_type && !example.variable && !example.valid {
					input := retained_builtin_test_input(&f)
					messages: [1]diagnostic.Message
					text: [96]u8
					sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
					input.diagnostics = &sink
					result, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), &report)
					testing.expect_value(t, error, Error.None)
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						expected := "Illegal Atomic_Memory_Order value, got -1" if example.number == "-1" else
						            "Illegal Atomic_Memory_Order value, got 6"
						testing.expect_value(t, messages[0].message, expected)
						testing.expect_value(t, messages[0].primary, source.Span{1, 6, 7})
					}
				}

				// Reference: m3builtin_atomic_order_type_expression.
				@(test)
				retained_builtin_atomic_order_defers_non_values :: proc(t: ^testing.T) {
					for mode in ([2]Addressing_Mode{.Type, .Invalid}) {
						f: Retained_Builtin_Test
						if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
						intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
						metadata := Retained_Intrinsics_Metadata{
							target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true,
						}
						testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics, metadata), Error.None)
						data := (^Retained_Checker_Data)(f.checker)
						type, _ := retained_typed_basic(f.artifact, .Bool)
						_, _ = retained_universe_add(data, "x", .Variable, {mode = mode, type = type})
						messages: [1]diagnostic.Message
						text: [192]u8
						sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
						input := retained_builtin_test_input(&f)
						input.diagnostics = &sink
						entries: [1]Builtin_Uncovered
						report := Uncovered_Report{builtins = entries[:]}
						_, error := retained_builtin_atomic_order(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), &report, 5, "")
						testing.expect_value(t, error, Error.Uncovered_Construct)
						testing.expect_value(t, sink.message_count, 0)
						retained_builtin_test_destroy(&f)
					}
				}
				if example.known && (example.other_type || example.variable) {
					input := retained_builtin_test_input(&f)
					messages: [1]diagnostic.Message
					text: [192]u8
					sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
					input.diagnostics = &sink
					result, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), &report)
					testing.expect_value(t, error, Error.None)
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						expected := "Expected a constant Atomic_Memory_Order value for 'atomic_exchange_explicit', got i32" if example.other_type else
						            "Expected a constant Atomic_Memory_Order value for 'atomic_exchange_explicit', got Atomic_Memory_Order"
						testing.expect_value(t, messages[0].message, expected)
						testing.expect_value(t, messages[0].primary, source.Span{1, 6, 7})
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}

		// Reference: m3builtin_atomic_exchange_pointer and m3builtin_atomic_compare_pointer.
		@(test)
		retained_builtin_atomic_reports_nonpointer_before_order_lookup :: proc(t: ^testing.T) {
			for example in ([2]struct {kind: Builtin_Kind, count: int, message: string}{
				{.Intrinsic_Atomic_Exchange_Explicit, 2, "Expected a pointer for 'atomic_exchange_explicit'"},
				{.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit, 4, "Expected a pointer for 'atomic_compare_exchange_weak_explicit'"},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, example.count) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				element, _ := retained_typed_basic(f.artifact, .I32)
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = element})
				input := retained_builtin_test_input(&f)
				messages: [1]diagnostic.Message
				text: [128]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input.diagnostics = &sink
				report: Uncovered_Report
				result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].message, example.message)
						testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}

		// Reference: m3builtin_atomic_explicit_arity.
		@(test)
		retained_builtin_atomic_explicit_checks_arity_before_arguments :: proc(t: ^testing.T) {
			for example in ([2]struct {kind: Builtin_Kind, message: string}{
				{.Intrinsic_Atomic_Exchange_Explicit, "Too few arguments for 'L', expected 3, got 0"},
				{.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit, "Too few arguments for 'L', expected 5, got 0"},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_test_make(t, &f, "L()", .Identifier) {retained_builtin_test_destroy(&f); return}
				input := retained_builtin_test_input(&f)
				messages: [1]diagnostic.Message
				text: [128]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input.diagnostics = &sink
				report: Uncovered_Report
				result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].message, example.message)
						testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		if example.pointer_element {element, _ = artifact_pointer(f.artifact, element)}
		pointer, _ := artifact_pointer(f.artifact, element)
		type := element if example.nonpointer else pointer
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.invalid_struct || example.nonpointer {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Expected a pointer for 'atomic_load'" if example.nonpointer else "Only an integer, floating-point, boolean, or pointer can be used as an atomic for 'atomic_load'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
					testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				}
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Atomic_Load)
				testing.expect_value(t, result.type, element)
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
