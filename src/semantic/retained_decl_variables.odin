package semantic

@(private="package")
Retained_Lexical_Operand :: struct {
	symbol: Symbol_ID,
	type: Type_ID,
	mode: Addressing_Mode,
}

@(require_results)
retained_register_lexical_operand :: proc(checker: Retained_Checker, symbol: Symbol_ID, mode: Addressing_Mode) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Variable {return .Invalid_Kind}
	if info.type == 0 || u64(info.type) > u64(len(artifact.types)) {return .Invalid_Type}
	if mode != .Variable && mode != .Value {return .Invalid_Kind}
	if info.scope == 0 || u64(info.scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
	scope := artifact.scopes[int(info.scope) - 1]
	if scope.kind != .Procedure && scope.kind != .Block && scope.kind != .Nested {return .Invalid_Scope}
	name := member_name(artifact, info)
	if name == "" || name == "_" {return .Invalid_Value}
	for prior in data.lexical_operands {
		if prior.symbol != symbol {continue}
		if prior.type == info.type && prior.mode == mode {return .None}
		return .Invalid_Value
	}
	if len(data.lexical_operands) == max(int) {return .Too_Large}
	if data.lexical_operands == nil {
		items, allocation_error := make([dynamic]Retained_Lexical_Operand, 0, 4, data.allocator)
		if allocation_error != nil {delete(items); return .Allocation_Failed}
		data.lexical_operands = items
	}
	if reserve(&data.lexical_operands, len(data.lexical_operands) + 1) != nil {return .Allocation_Failed}
	append(&data.lexical_operands, Retained_Lexical_Operand{symbol, info.type, mode})
	return .None
}

@(require_results)
retained_lexical_operand :: proc(checker: Retained_Checker, scope: Scope_ID, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return {}, .Invalid_Scope}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Variable {return {}, .Invalid_Kind}
	lookup_input := Retained_Check_Input{checker = checker, scope = scope}
	found, lookup_error := retained_lookup_checked(lookup_input, member_name(artifact, info), nil)
	if lookup_error != .None {return {}, lookup_error}
	if found != symbol {return {}, .Unresolved}
	for binding in data.lexical_operands {
		if binding.symbol != symbol {continue}
		if binding.type != info.type {return {}, .Invalid_Value}
		return Retained_Operand{mode = binding.mode, type = binding.type, symbol = symbol}, .None
	}
	return {}, .Unresolved
}
