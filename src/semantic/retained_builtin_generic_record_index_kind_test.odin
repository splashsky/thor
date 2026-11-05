package semantic

import "../diagnostic"
import "../source"
import "core:testing"

// Reference: m3builtin_generic_record_index_integer_like and its wrapped form.
@(test)
retained_builtin_generic_record_index_rejects_integer_like_types :: proc(t: ^testing.T) {
	for is_enum in ([2]bool{true, false}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		input := retained_builtin_test_input(&f)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		owner, _ := artifact_symbol(f.artifact, "Box", f.scope, .Constant, 0, false, {})
		args := [1]Retained_Operand{{mode = .Type, type = integer}}
		instance, _, _ := retained_generic_instance_reserve(f.checker, owner, args[:], context.allocator)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		base, _ := retained_struct_type(f.artifact, members)
		_ = retained_generic_instance_complete(f.artifact, instance, base)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = instance})
		backing, _ := retained_typed_basic(f.artifact, .U8)
		index_type: Type_ID
		if is_enum {
			enum_members, _ := artifact_scope(f.artifact, 0, .Block)
			index_type, _ = retained_enum_type(f.artifact, enum_members, backing, input.description)
			_, _ = retained_enum_add(f.artifact, index_type, 0, "One", exact_test_int("1"), false, {}, input.description, context.allocator)
			_ = retained_enum_finish(f.artifact, index_type)
		} else {
			index_type, _ = retained_range_bit_set(f.artifact, backing, backing, 0, 6, input.description)
		}
		exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = index_type, exact = exact})
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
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
