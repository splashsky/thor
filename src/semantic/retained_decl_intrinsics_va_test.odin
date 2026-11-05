package semantic

import "../target"
import "core:testing"

// Reference: m3fmt_va_list, m3fmt_va_list_wasm, m3fmt_va_list_arm64 and wrapped forms.
@(test)
retained_intrinsics_va_list_uses_injected_fields :: proc(t: ^testing.T) {
	single := [?]Retained_Intrinsics_Field{{"_", .Rawptr}}
	arm := [?]Retained_Intrinsics_Field{
		{"__stack", .Rawptr}, {"__gr_top", .Rawptr}, {"__vr_top", .Rawptr},
		{"__gr_offs", .I32}, {"__vr_offs", .I32},
	}
	x64 := [?]Retained_Intrinsics_Field{
		{"gp_offset", .U32}, {"fp_offset", .U32},
		{"overflow_arg_area", .Rawptr}, {"reg_save_area", .Rawptr},
	}
	for example in ([?]struct {
		description: target.Description,
		fields: []Retained_Intrinsics_Field,
		size, alignment: u64,
		member: string,
		offset: u64,
	}{
		{target.windows_amd64(), single[:], 8, 8, "", 0},
		{target.js_wasm32(), single[:], 4, 4, "", 0},
		{target.linux_arm64(), arm[:], 32, 8, "__gr_offs", 24},
		{target.freestanding_amd64_win64(), x64[:], 24, 8, "reg_save_area", 16},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		intrinsics, _ := artifact_scope(artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(checker, universe, example.description, {}), Error.None)
		testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
			c_va_list_fields = example.fields,
		}), Error.Invalid_Value)
		if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
			target_known = true, description = example.description, c_va_list_fields = example.fields,
		}), Error.None) {return}
		symbol, exported, lookup_error := lookup_package_member(artifact, intrinsics, "c_va_list")
		if !testing.expect(t, lookup_error == .None && exported) {return}
		operand, operand_error := retained_intrinsics_operand(checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Type) {return}
		size, alignment, extent_error := retained_type_extent(artifact, operand.type, example.description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, example.size)
		testing.expect_value(t, alignment, example.alignment)
		base, base_error := retained_underlying_type(artifact, operand.type)
		if !testing.expect_value(t, base_error, Error.None) {return}
		equal, equal_error := types_equal(artifact, operand.type, base)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, !equal)
		if example.member != "" {
			selected, select_error := retained_lookup_field(artifact, operand.type, example.member, example.description, context.allocator)
			if testing.expect_value(t, select_error, Error.None) {
				testing.expect_value(t, selected.offset, example.offset)
				delete(selected.path, context.allocator)
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
	}
}

@(test)
retained_intrinsics_va_list_requires_profile_evidence :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	intrinsics, _ := artifact_scope(artifact, universe, .Package)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	duplicates := [?]Retained_Intrinsics_Field{{"field", .U32}, {"field", .Rawptr}}
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
		target_known = true, description = description, c_va_list_fields = duplicates[:],
	}), Error.Invalid_Value)
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
		target_known = true, description = description,
	}), Error.None)
	symbol, _, lookup_error := lookup_package_member(artifact, intrinsics, "c_va_list")
	testing.expect_value(t, lookup_error, Error.None)
	_, operand_error := retained_intrinsics_operand(checker, symbol)
	testing.expect_value(t, operand_error, Error.Unresolved)
}
