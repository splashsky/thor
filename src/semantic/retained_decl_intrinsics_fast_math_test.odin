package semantic

import "../target"
import "core:testing"

// Reference: m3decl_intrinsics_fast_math and m3decl_intrinsics_fast_math_identity.
@(test)
retained_intrinsics_fast_math_types :: proc(t: ^testing.T) {
	for known in ([?]bool{false, true}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		intrinsics, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {fast_math_known = true}), Error.Invalid_Value)
		if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
			target_known = true, description = description, fast_math_known = known,
		}), Error.None) {return}
		flag_symbol, exported, lookup_error := lookup_package_member(artifact, intrinsics, "Fast_Math_Flag")
		if !known {
			if testing.expect(t, lookup_error == .None && exported) {
				_, value_error := retained_intrinsics_operand(checker, flag_symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
				kind, kind_error := symbol_kind(artifact, flag_symbol)
				testing.expect(t, kind_error == .None && kind == .Type_Name)
				type, type_error := symbol_type(artifact, flag_symbol)
				testing.expect(t, type_error == .None && type == 0)
			}
			continue
		}
		if !testing.expect(t, lookup_error == .None && exported) {return}
		flag, flag_error := retained_intrinsics_operand(checker, flag_symbol)
		if !testing.expect(t, flag_error == .None && flag.mode == .Type) {return}
		flag_size, _, size_error := type_extent(artifact, flag.type, description)
		testing.expect(t, size_error == .None && flag_size == 1)
		for example in ([?]struct {name, number: string}{
			{"Allow_Reassoc", "0"}, {"No_NaNs", "1"}, {"No_Infs", "2"},
			{"No_Signed_Zeros", "3"}, {"Allow_Reciprocal", "4"},
			{"Allow_Contract", "5"}, {"Approx_Func", "6"},
		}) {
			member, member_error := retained_enum_member(artifact, flag.type, example.name)
			if !testing.expect_value(t, member_error, Error.None) {return}
			exact, exact_error := retained_enum_member_exact(checker, flag.type, member)
			if !testing.expect_value(t, exact_error, Error.None) {return}
			value := (^Retained_Checker_Data)(checker).values[int(exact) - 1].value
			testing.expect(t, value.kind == .Integer && value.components[0].text == example.number)
		}
		set_symbol, set_exported, set_lookup_error := lookup_package_member(artifact, intrinsics, "Fast_Math_Flags")
		if !testing.expect(t, set_lookup_error == .None && set_exported) {return}
		set, set_error := retained_intrinsics_operand(checker, set_symbol)
		if !testing.expect(t, set_error == .None && set.mode == .Type) {return}
		set_size, _, set_size_error := type_extent(artifact, set.type, description)
		testing.expect(t, set_size_error == .None && set_size == 4)
		base, base_error := retained_underlying_type(artifact, set.type)
		info, info_error := type_info(artifact, base)
		testing.expect(t, base_error == .None && info_error == .None && info.kind == .Bit_Set && info.elem_a == flag.type)
		equal, equal_error := types_equal(artifact, set.type, base)
		testing.expect(t, equal_error == .None && !equal)
		if !testing.expect_value(t, artifact_assign_symbol_type(artifact, set_symbol, flag.type), Error.None) {return}
		_, mutated_error := retained_intrinsics_operand(checker, set_symbol)
		testing.expect_value(t, mutated_error, Error.Invalid_Value)
	}
}
