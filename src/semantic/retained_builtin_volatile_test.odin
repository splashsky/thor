package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_volatile and m3builtin_volatile_nonpointer.
@(test)
retained_builtin_volatile_checks_pointer_and_effect :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, pointer, store: bool}{
		{.Intrinsic_Volatile_Load, true, false}, {.Intrinsic_Volatile_Load, false, false},
		{.Intrinsic_Volatile_Store, true, true}, {.Intrinsic_Volatile_Store, false, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1 if example.store else 0) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I64)
		pointer, _ := artifact_pointer(f.artifact, element)
		type := pointer if example.pointer else element
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		if example.store {
			integer, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("42"))
			_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = exact})
		}

		// Reference: m3builtin_volatile_conversion.
		@(test)
		retained_builtin_volatile_store_reports_constant_conversion :: proc(t: ^testing.T) {
			for example in ([?]struct {source: Retained_Untyped_Kind, destination: target.Basic_Kind, value: Exact_Value, message: string}{
				{.String, .I64, exact_string("wrong"), "Cannot convert 'y' to 'i64' from 'untyped string', got \"wrong\""},
				{.Integer, .Bool, exact_test_int("0"), "Cannot convert 'y' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
				{.Bool, .F32, exact_bool(true), "Cannot convert 'y' to 'f32' from 'untyped bool', got true"},
				{.Bool, .I64, exact_bool(false), "Cannot convert untyped value 'y' to 'i64' from 'untyped bool' - Did you want '{}'?" },
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				destination, _ := retained_typed_basic(f.artifact, example.destination)
				pointer, _ := artifact_pointer(f.artifact, destination)
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
				untyped, _ := retained_untyped_basic(f.artifact, example.source)
				exact, _ := retained_store_exact(data, 0, example.value)
				_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
				input := retained_builtin_test_input(&f)
				messages: [1]diagnostic.Message
				text: [256]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input.diagnostics = &sink
				report: Uncovered_Report
				result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store), &report)
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
					testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
						testing.expect_value(t, messages[0].message, example.message)
					}

					// Reference: m3builtin_volatile_conversion_numeric and its wrapped form.
					@(test)
					retained_builtin_volatile_store_reports_numeric_conversion :: proc(t: ^testing.T) {
						for example in ([?]struct {source: Retained_Untyped_Kind, destination: target.Basic_Kind, value: Exact_Value, message, note: string}{
							{.Integer, .U8, exact_test_int("300"), "Cannot convert numeric value '300' from 'y' to 'u8' from 'untyped integer'", "\tThe maximum value that can be represented by 'u8' is '255'"},
							{.Float, .I32, {kind = .Rational, components = {{kind = .Rational, text = "3/2"}, {}, {}, {}}}, "'y' truncated to 'i32', got 3.0/2", ""},
						}) {
							f: Retained_Builtin_Test
							if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
							data := (^Retained_Checker_Data)(f.checker)
							destination, _ := retained_typed_basic(f.artifact, example.destination)
							pointer, _ := artifact_pointer(f.artifact, destination)
							_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
							untyped, _ := retained_untyped_basic(f.artifact, example.source)
							exact, _ := retained_store_exact(data, 0, example.value)
							_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
							input := retained_builtin_test_input(&f)
							messages: [1]diagnostic.Message
							notes: [2]string
							text: [512]u8
							sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
							input.diagnostics = &sink
							report: Uncovered_Report
							result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store), &report)
							if testing.expect_value(t, error, Error.None) {
								testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
								testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
								if testing.expect_value(t, sink.message_count, 1) {
									testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
									testing.expect_value(t, messages[0].message, example.message)
									if example.note != "" && testing.expect_value(t, len(messages[0].notes), 1) {
										testing.expect_value(t, messages[0].notes[0], example.note)
									}

									// Reference: m3builtin_volatile_conversion_float_overflow.
									@(test)
									retained_builtin_volatile_store_reports_float_overflow :: proc(t: ^testing.T) {
										magnitude := "10000000000000000000000000000000000000000"
										for example in ([?]struct {source: Retained_Untyped_Kind, value: Exact_Value, name: string}{
											{.Integer, exact_test_int(magnitude), "untyped integer"},
											{.Float, {kind = .Rational, components = {{kind = .Rational, text = "10000000000000000000000000000000000000000/1"}, {}, {}, {}}}, "untyped float"},
										}) {
											f: Retained_Builtin_Test
											if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
											data := (^Retained_Checker_Data)(f.checker)
											destination, _ := retained_typed_basic(f.artifact, .F32)
											pointer, _ := artifact_pointer(f.artifact, destination)
											_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
											untyped, _ := retained_untyped_basic(f.artifact, example.source)
											exact, _ := retained_store_exact(data, 0, example.value)
											_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
											input := retained_builtin_test_input(&f)
											messages: [1]diagnostic.Message
											text: [512]u8
											sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
											input.diagnostics = &sink
											report: Uncovered_Report
											result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store), &report)
											if testing.expect_value(t, error, Error.None) {
												testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
												if testing.expect_value(t, sink.message_count, 1) {
													expected := "Cannot convert numeric value '10000000000000000000000000000000000000000' from 'y' to 'f32' from 'untyped integer'"
													if example.name == "untyped float" {
														expected = "Cannot convert numeric value '10000000000000000000000000000000000000000' from 'y' to 'f32' from 'untyped float'"
													}

													// Reference: m3builtin_volatile_conversion_nil and m3builtin_volatile_conversion_nil_pointer.
													@(test)
													retained_builtin_volatile_store_checks_nil_and_type_values :: proc(t: ^testing.T) {
														for example in ([?]struct {type_operand, nilable: bool, message: string}{
															{false, false, "Cannot convert untyped value 'y' to 'i64' from 'untyped nil'"},
															{true, false, "'y' is not an expression but a type, in this context it is ambiguous"},
															{false, true, ""},
														}) {
															f: Retained_Builtin_Test
															if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
															data := (^Retained_Checker_Data)(f.checker)
															integer, _ := retained_typed_basic(f.artifact, .I64)
															destination := integer
															if example.nilable {destination, _ = artifact_pointer(f.artifact, integer)}
															pointer, _ := artifact_pointer(f.artifact, destination)
															_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
															if example.type_operand {
																_, _ = retained_universe_add(data, "y", .Type_Name, {mode = .Type, type = integer})
															} else {
																nil_type, _ := retained_untyped_basic(f.artifact, .Nil)
																_, _ = retained_universe_add(data, "y", .Nil, {mode = .Value, type = nil_type})
															}
															input := retained_builtin_test_input(&f)
															messages: [1]diagnostic.Message
															text: [256]u8
															sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
															input.diagnostics = &sink
															report: Uncovered_Report
															result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store), &report)
															if testing.expect_value(t, error, Error.None) {
																if example.message == "" {
																	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
																	testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Volatile_Store)
																	testing.expect_value(t, sink.message_count, 0)
																} else {
																	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
																	if testing.expect_value(t, sink.message_count, 1) {
																		testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
																		testing.expect_value(t, messages[0].message, example.message)
																	}
																}
															}
															retained_builtin_test_destroy(&f)
														}
													}
													testing.expect_value(t, messages[0].message, expected)
													testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
												}
											}
											retained_builtin_test_destroy(&f)
										}
									}
								}
							}
							retained_builtin_test_destroy(&f)
						}
					}
				}
				retained_builtin_test_destroy(&f)
			}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.pointer {
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value if example.store else Addressing_Mode.Value)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Volatile_Store if example.store else Retained_Intrinsic_Effect.Volatile_Load)
				if !example.store {testing.expect_value(t, result.type, element)}
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unknown)
				if testing.expect_value(t, sink.message_count, 1) {
					message := "Expected a pointer for 'volatile_store'" if example.store else "Expected a pointer for 'volatile_load'"
					testing.expect_value(t, messages[0].message, message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
