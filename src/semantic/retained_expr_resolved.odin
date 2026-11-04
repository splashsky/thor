package semantic

@(private="package")
Retained_Resolved_Entity :: struct {
	symbol: Symbol_ID,
	kind: Symbol_Kind,
	type: Type_ID,
	mode: Addressing_Mode,
}

@(require_results)
retained_register_resolved_entity :: proc(checker: Retained_Checker, symbol: Symbol_ID, mode: Addressing_Mode) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Variable && info.kind != .Procedure {return .Invalid_Kind}
	if info.kind == .Procedure && mode != .Value {return .Invalid_Kind}
	if info.kind == .Variable && mode != .Value && mode != .Variable {return .Invalid_Kind}
	if info.type == 0 || u64(info.type) > u64(len(artifact.types)) {return .Invalid_Type}
	if info.scope == 0 || u64(info.scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
	scope := artifact.scopes[int(info.scope) - 1]
	if scope.kind != .File && scope.kind != .Package {return .Invalid_Scope}
	name := member_name(artifact, info)
	if name == "" || name == "_" {return .Invalid_Value}
	if info.kind == .Procedure {
		base, base_error := retained_underlying_type(data.artifact, info.type)
		if base_error != .None {return base_error}
		procedure, procedure_error := type_info(data.artifact, base)
		if procedure_error != .None {return procedure_error}
		if procedure.kind != .Proc || !procedure.retained_proc {return .Invalid_Kind}
	}
	for previous in data.resolved_entities {
		if previous.symbol != symbol {continue}
		if previous.kind == info.kind && previous.type == info.type && previous.mode == mode {return .None}
		return .Invalid_Value
	}
	if len(data.resolved_entities) == max(int) {return .Too_Large}
	if data.resolved_entities == nil {
		items, allocation_error := make([dynamic]Retained_Resolved_Entity, 0, 4, data.allocator)
		if allocation_error != nil {delete(items); return .Allocation_Failed}
		data.resolved_entities = items
	}
	if reserve(&data.resolved_entities, len(data.resolved_entities) + 1) != nil {return .Allocation_Failed}
	append(&data.resolved_entities, Retained_Resolved_Entity{symbol, info.kind, info.type, mode})
	return .None
}

@(private="package", require_results)
retained_resolved_entity :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	for binding in data.resolved_entities {
		if binding.symbol != symbol {continue}
		info := artifact.symbols[int(symbol) - 1]
		if info.kind != binding.kind || info.type != binding.type {return {}, .Invalid_Value}
		return {mode = binding.mode, type = binding.type, symbol = symbol}, .None
	}
	return {}, .Unresolved
}
