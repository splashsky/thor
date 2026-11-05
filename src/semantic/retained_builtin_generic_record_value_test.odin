package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_generic_record_value.
@(test)
retained_builtin_generic_record_value_copies_selected_argument :: proc(t: ^testing.T) {
	for index in ([3]int{0, 1, 2}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
		exact, _ := retained_store_exact(data, 0, exact_test_int("3"))
		args := [?]Retained_Operand{{mode = .Type, type = integer}, {mode = .Constant, type = integer, exact = exact}}
		instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		base, _ := retained_struct_type(f.artifact, members)
		_ = retained_generic_instance_complete(f.artifact, instance, base)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		digits: [32]u8
		index_exact, _ := retained_store_exact(data, 0, exact_test_int(render_u64(u64(index), digits[:])))
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = index_exact})
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), &report)
		if index == 2 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, integer)
			if index == 0 {
				testing.expect_value(t, result.mode, Addressing_Mode.Type)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				testing.expect(t, result.exact != exact)
				testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "3")
			}

			// Reference: m3builtin_generic_record_index_negative and m3builtin_generic_record_index_oob.
			@(test)
			retained_builtin_generic_record_value_reports_invalid_indices :: proc(t: ^testing.T) {
				for example in ([?]struct {index, message: string}{
					{"-1", "Expected a non-negative integer for the index of record parameter value, got -1"},
					{"2", "Index of record parameter value out of bounds, expected 0..<1, got 2"},
				}) {
					f: Retained_Builtin_Test
					if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
					data := (^Retained_Checker_Data)(f.checker)
					integer, _ := retained_typed_basic(f.artifact, .I32)
					owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
					args := [1]Retained_Operand{{mode = .Type, type = integer}}
					instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
					members, _ := artifact_scope(f.artifact, 0, .Block)
					base, _ := retained_struct_type(f.artifact, members)
					_ = retained_generic_instance_complete(f.artifact, instance, base)
					_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
					untyped, _ := retained_untyped_basic(f.artifact, .Integer)
					exact, _ := retained_store_exact(data, 0, exact_test_int(example.index))
					_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = exact})
					messages: [1]diagnostic.Message
					text: [192]u8
					sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
					input := retained_builtin_test_input(&f)
					input.diagnostics = &sink
					entries: [1]Builtin_Uncovered
					report := Uncovered_Report{builtins = entries[:]}
					result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), &report)
					if testing.expect_value(t, error, Error.None) {
						testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
						if testing.expect_value(t, sink.message_count, 1) {
							testing.expect_value(t, messages[0].message, example.message)
							testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
						}

						// Reference: m3builtin_generic_record_index_variable and m3builtin_generic_record_index_boolean.
						@(test)
						retained_builtin_generic_record_value_requires_constant_integer :: proc(t: ^testing.T) {
							for variable in ([2]bool{true, false}) {
								f: Retained_Builtin_Test
								if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
								data := (^Retained_Checker_Data)(f.checker)
								integer, _ := retained_typed_basic(f.artifact, .I32)
								owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
								args := [1]Retained_Operand{{mode = .Type, type = integer}}
								instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
								members, _ := artifact_scope(f.artifact, 0, .Block)
								base, _ := retained_struct_type(f.artifact, members)
								_ = retained_generic_instance_complete(f.artifact, instance, base)
								_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
								operand := Retained_Operand{mode = .Variable, type = integer}
								kind := Symbol_Kind.Variable
								if !variable {
									operand.mode = .Constant
									operand.type, _ = retained_untyped_basic(f.artifact, .Bool)
									operand.exact, _ = retained_store_exact(data, 0, exact_bool(true))
									kind = .Constant
								}
								_, _ = retained_universe_add(data, "y", kind, operand)
								messages: [1]diagnostic.Message
								text: [192]u8
								sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
								input := retained_builtin_test_input(&f)
								input.diagnostics = &sink
								entries: [1]Builtin_Uncovered
								report := Uncovered_Report{builtins = entries[:]}
								result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), &report)
								if testing.expect_value(t, error, Error.None) {
									testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
									if testing.expect_value(t, sink.message_count, 1) {
										testing.expect_value(t, messages[0].message, "Expected a constant integer for the index of record parameter value")
										testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
									}
								}
								retained_builtin_test_destroy(&f)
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
