package semantic

import "../target"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_dispatched_builtins_have_scope_bindings :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	intrinsics, _ := artifact_scope(artifact, universe, .Package)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.None) {return}
	data := (^Retained_Checker_Data)(checker)
	for entry in RETAINED_BUILTINS {
		bound := false
		for binding in data.universe {
			if binding.operand.mode == .Builtin && binding.operand.builtin == entry.id {bound = true; break}
		}
		for binding in data.intrinsics {
			if binding.builtin == entry.id {bound = true; break}
		}
		testing.expectf(t, bound, "builtin dispatch %v has no scope binding", Builtin_Kind(entry.id))
	}
}

// Reference: m3decl_intrinsics_known_names.
@(test)
retained_intrinsics_distinct_reserved_ids :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_simd_test_make(t, &f, 0) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	intrinsics, _ := artifact_scope(f.artifact, f.scope, .Package)
	if !testing.expect_value(t, retained_initialize_intrinsics(f.checker, intrinsics), Error.None) {return}
	for example in ([?]struct{name: string, id: Builtin_ID}{
		{"__entry_point", 0x8000_0000},
		{"debug_trap", 0x8000_002e},
		{"objc_ivar_get", 0x8000_0043},
		{"simd_shuffle", 0x8000_0097},
		{"x86_xgetbv", 0x8000_010d},
	}) {
		symbol, exported, lookup_error := lookup_package_member(f.artifact, intrinsics, example.name)
		if !testing.expect(t, lookup_error == .None && exported) {return}
		operand, operand_error := retained_intrinsics_operand(f.checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Builtin) {return}
		testing.expect_value(t, operand.builtin, example.id)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, check_error := check_retained_builtin(retained_builtin_test_input(&f), operand.builtin, &report)
		testing.expect_value(t, check_error, Error.Uncovered_Construct)
	}
}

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
	_, _, missing_order := retained_intrinsics_atomic_memory_order(checker)
	testing.expect_value(t, missing_order, Error.Unresolved)
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.Invalid_Value)

	data, data_error := artifact_data(artifact)
	if !testing.expect_value(t, data_error, Error.None) {return}
	for entry in ([?]struct{name: string, builtin: Builtin_Kind}{
		{"mem_copy", .Intrinsic_Mem_Copy},
		{"unaligned_store", .Intrinsic_Unaligned_Store},
		{"simd_lanes_ne", .Intrinsic_SIMD_Lanes_Ne},
		{"simd_reduce_or", .Intrinsic_SIMD_Reduce_Or},
		{"simd_reduce_min", .Intrinsic_SIMD_Reduce_Min},
		{"simd_reduce_max", .Intrinsic_SIMD_Reduce_Max},
		{"simd_bit_xor", .Intrinsic_SIMD_Bit_Xor},
		{"simd_shl", .Intrinsic_SIMD_Shl},
		{"simd_shr", .Intrinsic_SIMD_Shr},
		{"overflow_add", .Intrinsic_Overflow_Add},
		{"overflow_sub", .Intrinsic_Overflow_Sub},
		{"overflow_mul", .Intrinsic_Overflow_Mul},
		{"type_is_array", .Intrinsic_Type_Is_Array},
		{"type_is_comparable", .Intrinsic_Type_Is_Comparable},
		{"type_is_enum", .Intrinsic_Type_Is_Enum},
		{"type_is_float", .Intrinsic_Type_Is_Float},
		{"type_is_numeric", .Intrinsic_Type_Is_Numeric},
		{"type_is_ordered", .Intrinsic_Type_Is_Ordered},
		{"type_is_ordered_numeric", .Intrinsic_Type_Is_Ordered_Numeric},
		{"sqrt", .Intrinsic_Sqrt},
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

	// Reference: m3decl_intrinsics_atomic_order.
	@(test)
	retained_intrinsics_atomic_order_uses_authoritative_package_identity :: proc(t: ^testing.T) {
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
		testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {atomic_memory_order_known = true}), Error.Invalid_Value)
		testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {target_known = true}), Error.Invalid_Value)
		if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics, {
			target_known = true, description = description, atomic_memory_order_known = true,
		}), Error.None) {return}
		symbol, type, order_error := retained_intrinsics_atomic_memory_order(checker)
		if !testing.expect(t, order_error == .None && symbol != 0 && type != 0) {return}
		found, exported, lookup_error := lookup_package_member(artifact, intrinsics, "Atomic_Memory_Order")
		testing.expect(t, lookup_error == .None && exported && found == symbol)
		operand, operand_error := retained_intrinsics_operand(checker, symbol)
		testing.expect(t, operand_error == .None && operand.mode == .Type && operand.symbol == symbol && operand.type == type)
		snapshot, snapshot_error := source.create_snapshot(1, "test", "", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [1]syntax.Token{{kind = .EOF, span = {1, 0, 0}}}
		nodes := [1]syntax.Node{{kind = .File, span = {1, 0, 0}, tokens = {0, 1}}}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{checker = checker, scope = intrinsics, node = 1, tree = tree, snapshot = snapshot, scratch = context.allocator}
		report: Uncovered_Report
		resolved, resolve_error := retained_resolve_entity(input, symbol, &report)
		testing.expect(t, resolve_error == .None && resolved.mode == .Type && resolved.symbol == symbol && resolved.type == type)
		for example in ([?]struct {name, number: string}{
			{"Relaxed", "0"}, {"Consume", "1"}, {"Acquire", "2"},
			{"Release", "3"}, {"Acq_Rel", "4"}, {"Seq_Cst", "5"},
		}) {
			member, member_error := retained_enum_member(artifact, type, example.name)
			if !testing.expect_value(t, member_error, Error.None) {return}
			exact, exact_error := retained_enum_member_exact(checker, type, member)
			if !testing.expect_value(t, exact_error, Error.None) {return}
			value := (^Retained_Checker_Data)(checker).values[int(exact) - 1].value
			testing.expect(t, value.kind == .Integer && value.components[0].text == example.number)
		}
		other, other_error := retained_typed_basic(artifact, .U8)
		if !testing.expect_value(t, other_error, Error.None) {return}
		if !testing.expect_value(t, artifact_assign_symbol_type(artifact, symbol, other), Error.None) {return}
		_, _, mutated_error := retained_intrinsics_atomic_memory_order(checker)
		testing.expect_value(t, mutated_error, Error.Invalid_Value)
	}

	_, unqualified := lookup_name(artifact, file, "mem_copy")
	testing.expect_value(t, unqualified, Error.Unresolved)
	universe_symbol, _ := lookup_name(artifact, universe, "len")
	testing.expect_value(t, scope_member(data, intrinsics, "len", false), Symbol_ID(0))
	_, non_intrinsic := retained_intrinsics_operand(checker, universe_symbol)
	testing.expect_value(t, non_intrinsic, Error.Unresolved)
}
