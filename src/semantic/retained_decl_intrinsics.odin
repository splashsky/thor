package semantic

@(private="package")
Retained_Intrinsic_Binding :: struct {
	symbol: Symbol_ID,
	builtin: Builtin_ID,
}

@(private="package")
RETAINED_INTRINSICS :: [?]Retained_Universe_Builtin{
	{"mem_copy", .Intrinsic_Mem_Copy},
	{"mem_copy_non_overlapping", .Intrinsic_Mem_Copy_Non_Overlapping},
	{"mem_zero", .Intrinsic_Mem_Zero},
	{"trap", .Intrinsic_Trap},
	{"byte_swap", .Intrinsic_Byte_Swap},
	{"unaligned_load", .Intrinsic_Unaligned_Load},
	{"unaligned_store", .Intrinsic_Unaligned_Store},
	{"simd_add", .Intrinsic_SIMD_Add},
	{"simd_lanes_ne", .Intrinsic_SIMD_Lanes_Ne},
	{"simd_reduce_or", .Intrinsic_SIMD_Reduce_Or},
	{"simd_bit_xor", .Intrinsic_SIMD_Bit_Xor},
	{"simd_shl", .Intrinsic_SIMD_Shl},
	{"simd_shr", .Intrinsic_SIMD_Shr},
	{"has_target_feature", .Intrinsic_Has_Target_Feature},
	{"overflow_add", .Intrinsic_Overflow_Add},
	{"overflow_sub", .Intrinsic_Overflow_Sub},
	{"overflow_mul", .Intrinsic_Overflow_Mul},
	{"type_is_array", .Intrinsic_Type_Is_Array},
	{"type_struct_field_count", .Intrinsic_Type_Struct_Field_Count},
	{"type_map_cell_info", .Intrinsic_Type_Map_Cell_Info},
	{"type_map_info", .Intrinsic_Type_Map_Info},
	{"type_is_internally_pointer_like", .Intrinsic_Type_Is_Internally_Pointer_Like},
	{"type_is_unsigned", .Intrinsic_Type_Is_Unsigned},
	{"type_bit_set_underlying_type", .Intrinsic_Type_Bit_Set_Underlying_Type},
	{"type_field_type", .Intrinsic_Type_Field_Type},
	{"type_has_field", .Intrinsic_Type_Has_Field},
	{"type_is_integer", .Intrinsic_Type_Is_Integer},
	{"type_is_proc", .Intrinsic_Type_Is_Proc},
	{"atomic_exchange_explicit", .Intrinsic_Atomic_Exchange_Explicit},
	{"atomic_compare_exchange_weak_explicit", .Intrinsic_Atomic_Compare_Exchange_Weak_Explicit},
	{"atomic_load", .Intrinsic_Atomic_Load},
}

@(require_results)
retained_initialize_intrinsics :: proc(checker: Retained_Checker, scope: Scope_ID) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(scope) - 1].kind != .Package ||
	   data.universe_scope == 0 || artifact.scopes[int(scope) - 1].parent != data.universe_scope {
		return .Invalid_Scope
	}
	if data.intrinsics_scope != 0 {return .Invalid_Value}
	for symbol in artifact.symbols {
		if symbol.scope == scope {return .Invalid_Value}
	}
	data.intrinsics_scope = scope
	for entry in RETAINED_INTRINSICS {
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		symbol, symbol_error := artifact_symbol(data.artifact, entry.name, scope, .Builtin, 0, false, {})
		if symbol_error != .None {return symbol_error}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, Builtin_ID(entry.kind)})
	}
	return .None
}

@(private="package", require_results)
retained_intrinsics_operand :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	for binding in data.intrinsics {
		if binding.symbol == symbol {
			return {mode = .Builtin, symbol = symbol, builtin = binding.builtin}, .None
		}
	}
	return {}, .Unresolved
}
