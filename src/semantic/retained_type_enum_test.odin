package semantic

import "../target"
import "core:mem"
import "core:testing"

@(private="package")
retained_poison_free :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	backing := (^mem.Allocator)(data)
	if mode == .Free && old_memory != nil {
		bytes := ([^]byte)(old_memory)
		for i in 0..<old_size {bytes[i] = 0xff}
	}
	return backing.procedure(backing.data, mode, size, alignment, old_memory, old_size, loc)
}

@(test)
retained_enum_copies_name_before_releasing_scratch :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	base, _ := retained_typed_basic(artifact, .U8)
	scope, _ := artifact_scope(artifact, 0, .Block)
	description := target.windows_amd64()
	enum_type, _ := retained_enum_type(artifact, scope, base, description)
	backing := context.allocator
	scratch := mem.Allocator{retained_poison_free, &backing}
	symbol, add_error := retained_enum_add(artifact, enum_type, 0, "Alpha", exact_test_int("1"), false, {}, description, scratch)
	if !testing.expect_value(t, add_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	found, lookup_error := retained_enum_member(artifact, enum_type, "Alpha")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, symbol)
}

// Reference: m3_retained_builtin_enum_blank and m3_retained_enum_blank_iota.
@(test)
retained_enum_source_and_synthetic_blank_members :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	base, _ := retained_typed_basic(artifact, .U8)
	description := target.windows_amd64()
	data := (^Artifact_Data)(artifact)
	for synthetic in ([?]bool{false, true}) {
		scope, _ := artifact_scope(artifact, 0, .Block)
		enum_type, enum_error := retained_enum_type(artifact, scope, base, description)
		if !testing.expect_value(t, enum_error, Error.None) {return}
		named, named_error := artifact_distinct(artifact, enum_type)
		if !testing.expect_value(t, named_error, Error.None) {return}
		_, first_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("0"), false, {}, description, context.allocator)
		testing.expect_value(t, first_error, Error.None)
		blank: Symbol_ID
		if synthetic {
			blank, error = retained_enum_add_synthetic(artifact, enum_type, named, "_", exact_test_int("5"), {}, description, context.allocator)
		} else {
			blank, error = retained_enum_add(artifact, enum_type, named, "_", exact_test_int("5"), false, {}, description, context.allocator)
		}
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, blank != 0, synthetic)
		info := data.types[int(enum_type) - 1]
		testing.expect_value(t, pool_text(data, data.constants[int(info.enum_last) - 1].text_off, data.constants[int(info.enum_last) - 1].text_len), "5")
		_, last_error := retained_enum_add(artifact, enum_type, named, "B", exact_test_int("6"), true, {}, description, context.allocator)
		testing.expect_value(t, last_error, Error.None)
		testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
		info = data.types[int(enum_type) - 1]
		testing.expect_value(t, info.enum_next_index, u32(3))
		testing.expect_value(t, info.enum_max_index, u32(2))
		count := 0
		for row in data.enum_values {
			if row.owner == enum_type {count += 1}
		}
		testing.expect_value(t, count, 3 if synthetic else 2)
		_, lookup_error := retained_enum_member(artifact, enum_type, "_")
		testing.expect_value(t, lookup_error, Error.Unresolved)
		testing.expect_value(t, scope_member(data, scope, "_", false), Symbol_ID(0))
		if synthetic {
			symbol := data.symbols[int(blank) - 1]
			testing.expect_value(t, pool_text(data, symbol.name_off, symbol.name_len), "_")
			testing.expect_value(t, data.symbols[int(blank) - 1].scope, scope)
			spelling := make([dynamic]u8, context.allocator)
			defer delete(spelling)
			testing.expect_value(t, retained_typeid_write(data, enum_type, &spelling, 0), Error.None)
			testing.expect_value(t, string(spelling[:]), "enum u8 {A=0,_=5,B=6}")
		}
	}
}

@(test)
retained_enum_identity_and_exact_members :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	base, _ := retained_typed_basic(artifact, .U8)
	description := target.windows_amd64()
	ids: [4]Type_ID
	first_symbol: Symbol_ID
	for &id, i in ids {
		scope, _ := artifact_scope(artifact, 0, .Block)
		id, error = retained_enum_type(artifact, scope, base, description)
		if !testing.expect_value(t, error, Error.None) {return}
		if i == 2 {
			_, error = retained_enum_add(artifact, id, 0, "_", exact_test_int("99"), false, {}, description, context.allocator)
			if !testing.expect_value(t, error, Error.None) {return}
		}
		symbol, first_error := retained_enum_add(artifact, id, 0, "Zero", exact_test_int("0"), false, {}, description, context.allocator)
		if !testing.expect_value(t, first_error, Error.None) {return}
		if i == 0 {first_symbol = symbol}
		value := "3" if i == 3 else "2"
		_, second_error := retained_enum_add(artifact, id, 0, "Two", exact_test_int(value), false, {}, description, context.allocator)
		if !testing.expect_value(t, second_error, Error.None) {return}
		if !testing.expect_value(t, retained_enum_finish(artifact, id), Error.None) {return}
	}
	equal, equal_error := types_equal(artifact, ids[0], ids[1])
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, ids[0], ids[2])
	testing.expect(t, !equal)
	equal, _ = types_equal(artifact, ids[0], ids[3])
	testing.expect(t, !equal)
	left, _ := artifact_reserve_named(artifact)
	right, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, left, ids[0]), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, right, ids[1]), Error.None)
	equal, _ = types_equal(artifact, left, right)
	testing.expect(t, !equal)
	exact, exact_error := retained_enum_member_exact(checker, ids[0], first_symbol)
	testing.expect_value(t, exact_error, Error.None)
	value := (^Retained_Checker_Data)(checker).values[int(exact) - 1].value
	testing.expect_value(t, value.components[0].text, "0")
	again, again_error := retained_enum_member_exact(checker, ids[0], first_symbol)
	testing.expect_value(t, again_error, Error.None)
	testing.expect_value(t, again, exact)
	named_symbol, named_symbol_error := retained_enum_member(artifact, left, "Zero")
	testing.expect_value(t, named_symbol_error, Error.None)
	testing.expect_value(t, named_symbol, first_symbol)
	named_exact, named_exact_error := retained_enum_member_exact(checker, left, first_symbol)
	testing.expect_value(t, named_exact_error, Error.None)
	testing.expect_value(t, named_exact, exact)
	_, missing_error := retained_enum_member(artifact, left, "Missing")
	testing.expect_value(t, missing_error, Error.Unresolved)
	_, wrong_error := retained_enum_member_exact(checker, ids[1], first_symbol)
	testing.expect_value(t, wrong_error, Error.Invalid_Symbol)
}

@(test)
retained_enum_members_validate_bounds_and_preserve_state :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	base, _ := retained_typed_basic(artifact, .I8)
	scope, _ := artifact_scope(artifact, 0, .Block)
	id, enum_type_error := retained_enum_type(artifact, scope, base, description)
	if !testing.expect_value(t, enum_type_error, Error.None) {return}
	_, duplicate_scope := retained_enum_type(artifact, scope, base, description)
	testing.expect_value(t, duplicate_scope, Error.Invalid_Scope)
	named, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named, id), Error.None)
	symbol, first_error := retained_enum_add(artifact, id, named, "Top", exact_test_int("127"), false, {}, description, context.allocator)
	testing.expect_value(t, first_error, Error.None)
	data := (^Artifact_Data)(artifact)
	testing.expect_value(t, data.symbols[int(symbol) - 1].type, named)
	_, duplicate := retained_enum_add(artifact, id, named, "Top", exact_test_int("1"), false, {}, description, context.allocator)
	testing.expect_value(t, duplicate, Error.Invalid_Value)
	_, explicit_overflow := retained_enum_add(artifact, id, named, "Explicit", exact_test_int("128"), false, {}, description, context.allocator)
	testing.expect(t, explicit_overflow != .None)
	_, implicit_error := retained_enum_add(artifact, id, named, "Next", exact_test_int("128"), true, {}, description, context.allocator)
	testing.expect_value(t, implicit_error, Error.None)
	_, implicit_overflow := retained_enum_add(artifact, id, named, "Overflow", exact_test_int("256"), true, {}, description, context.allocator)
	testing.expect(t, implicit_overflow != .None)
	testing.expect_value(t, data.types[int(id) - 1].enum_next_index, u32(2))
	testing.expect_value(t, retained_enum_finish(artifact, id), Error.None)
	_, late := retained_enum_add(artifact, id, named, "Late", exact_test_int("0"), false, {}, description, context.allocator)
	testing.expect_value(t, late, Error.Invalid_Kind)
	size, alignment, extent_error := type_extent(artifact, named, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, alignment, u64(1))
	float_base, _ := retained_typed_basic(artifact, .F32)
	float_scope, _ := artifact_scope(artifact, 0, .Block)
	_, float_error := retained_enum_type(artifact, float_scope, float_base, description)
	testing.expect_value(t, float_error, Error.Invalid_Kind)
	enum_scope, _ := artifact_scope(artifact, 0, .Block)
	_, enum_error := retained_enum_type(artifact, enum_scope, named, description)
	testing.expect_value(t, enum_error, Error.Invalid_Kind)
	machine_int, _ := retained_typed_basic(artifact, .Int)
	machine_scope, _ := artifact_scope(artifact, 0, .Block)
	machine_enum, _ := retained_enum_type(artifact, machine_scope, machine_int, description)
	smaller := description
	smaller.layout.basic.machine_int = {4, 4}
	_, changed_target := retained_enum_add(artifact, machine_enum, 0, "A", exact_test_int("1"), false, {}, smaller, context.allocator)
	testing.expect_value(t, changed_target, Error.Invalid_Value)
	machine_size, machine_alignment, machine_error := type_extent(artifact, machine_enum, smaller)
	testing.expect_value(t, machine_error, Error.None)
	testing.expect_value(t, machine_size, u64(4))
	testing.expect_value(t, machine_alignment, u64(4))
}

@(test)
retained_enum_bit_sets_preserve_backing_and_bounds :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	base, _ := retained_typed_basic(artifact, .U8)
	scope, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, scope, base, description)
	named, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named, enum_type), Error.None)
	_, low_error := retained_enum_add(artifact, enum_type, named, "Low", exact_test_int("5"), false, {}, description, context.allocator)
	testing.expect_value(t, low_error, Error.None)
	_, high_error := retained_enum_add(artifact, enum_type, named, "High", exact_test_int("7"), false, {}, description, context.allocator)
	testing.expect_value(t, high_error, Error.None)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	scratch := context.allocator
	plain, plain_error := retained_enum_bit_set(artifact, named, 0, description, scratch)
	testing.expect_value(t, plain_error, Error.None)
	backed, backed_error := retained_enum_bit_set(artifact, named, base, description, scratch)
	testing.expect_value(t, backed_error, Error.None)
	same, same_error := retained_enum_bit_set(artifact, named, 0, description, scratch)
	testing.expect_value(t, same_error, Error.None)
	equal, _ := types_equal(artifact, plain, same)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, plain, backed)
	testing.expect(t, !equal)
	data := (^Artifact_Data)(artifact)
	testing.expect_value(t, data.types[int(plain) - 1].count, u64(3))
	testing.expect_value(t, data.types[int(backed) - 1].count, u64(8))
	size, alignment, extent_error := type_extent(artifact, backed, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, alignment, u64(1))
	float_type, _ := retained_typed_basic(artifact, .F32)
	_, invalid_backing := retained_enum_bit_set(artifact, named, float_type, description, scratch)
	testing.expect_value(t, invalid_backing, Error.Invalid_Type)
	small_array, _ := artifact_array(artifact, base, 0)
	_, too_small := retained_enum_bit_set(artifact, named, small_array, description, scratch)
	testing.expect_value(t, too_small, Error.Too_Small)

	signed, _ := retained_typed_basic(artifact, .I8)
	negative_scope, _ := artifact_scope(artifact, 0, .Block)
	negative, _ := retained_enum_type(artifact, negative_scope, signed, description)
	_, _ = retained_enum_add(artifact, negative, 0, "Negative", exact_test_int("-1"), false, {}, description, scratch)
	testing.expect_value(t, retained_enum_finish(artifact, negative), Error.None)
	_, negative_error := retained_enum_bit_set(artifact, negative, base, description, scratch)
	testing.expect_value(t, negative_error, Error.Invalid_Value)
}
