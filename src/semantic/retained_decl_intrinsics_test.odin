package semantic

import "../target"
import "core:testing"

@(test)
retained_intrinsics_bind_in_their_package :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	intrinsics, _ := artifact_scope(artifact, universe, .Package)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.Invalid_Scope)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	testing.expect_value(t, retained_initialize_intrinsics(checker, universe), Error.Invalid_Scope)
	_, _ = artifact_symbol(artifact, "occupied", pkg, .Variable, 0, false, {})
	testing.expect_value(t, retained_initialize_intrinsics(checker, pkg), Error.Invalid_Value)
	if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.None) {return}
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.Invalid_Value)

	data, data_error := artifact_data(artifact)
	if !testing.expect_value(t, data_error, Error.None) {return}
	for entry in ([?]struct{name: string, builtin: Builtin_Kind}{
		{"mem_copy", .Intrinsic_Mem_Copy},
		{"unaligned_store", .Intrinsic_Unaligned_Store},
		{"simd_lanes_ne", .Intrinsic_SIMD_Lanes_Ne},
		{"simd_reduce_or", .Intrinsic_SIMD_Reduce_Or},
		{"simd_bit_xor", .Intrinsic_SIMD_Bit_Xor},
		{"simd_shl", .Intrinsic_SIMD_Shl},
		{"simd_shr", .Intrinsic_SIMD_Shr},
		{"overflow_add", .Intrinsic_Overflow_Add},
		{"overflow_sub", .Intrinsic_Overflow_Sub},
		{"overflow_mul", .Intrinsic_Overflow_Mul},
		{"type_is_array", .Intrinsic_Type_Is_Array},
		{"atomic_exchange_explicit", .Intrinsic_Atomic_Exchange_Explicit},
		{"atomic_compare_exchange_weak_explicit", .Intrinsic_Atomic_Compare_Exchange_Weak_Explicit},
	}) {
		symbol := scope_member(data, intrinsics, entry.name, false)
		if !testing.expect(t, symbol != 0) {return}
		kind, kind_error := symbol_kind(artifact, symbol)
		testing.expect_value(t, kind_error, Error.None)
		testing.expect_value(t, kind, Symbol_Kind.Builtin)
		operand, operand_error := retained_intrinsics_operand(checker, symbol)
		testing.expect_value(t, operand_error, Error.None)
		testing.expect_value(t, operand.mode, Addressing_Mode.Builtin)
		testing.expect_value(t, operand.symbol, symbol)
		testing.expect_value(t, operand.builtin, Builtin_ID(entry.builtin))
		_, non_universe := retained_universe_operand(checker, symbol)
		testing.expect_value(t, non_universe, Error.Unresolved)
	}

	_, unqualified := lookup_name(artifact, file, "mem_copy")
	testing.expect_value(t, unqualified, Error.Unresolved)
	universe_symbol, _ := lookup_name(artifact, universe, "len")
	testing.expect_value(t, scope_member(data, intrinsics, "len", false), Symbol_ID(0))
	_, non_intrinsic := retained_intrinsics_operand(checker, universe_symbol)
	testing.expect_value(t, non_intrinsic, Error.Unresolved)
}
