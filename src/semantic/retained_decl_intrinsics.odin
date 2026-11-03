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
	{"has_target_feature", .Intrinsic_Has_Target_Feature},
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
