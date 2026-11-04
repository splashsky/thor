package semantic

@(private="package")
Retained_Resolved_Entity :: struct {
	symbol: Symbol_ID,
	kind: Symbol_Kind,
	type: Type_ID,
	mode: Addressing_Mode,
	is_foreign: bool,
	foreign_attributes: Retained_Foreign_Entity_Attributes,
}

Retained_Foreign_Entity_Attributes :: struct {
	link_name: Exact_ID,
	library: Symbol_ID,
	require_results: bool,
	thread_local: Retained_Foreign_Thread_Local,
	deferred_kind: Retained_Foreign_Deferred_Kind,
	deferred_procedure: Symbol_ID,
}

Retained_Foreign_Deferred_Kind :: enum {
	None,
	No_Arguments,
	Inputs,
	Outputs,
	Inputs_And_Outputs,
	Inputs_By_Pointer,
	Outputs_By_Pointer,
	Inputs_And_Outputs_By_Pointer,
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
	append(&data.resolved_entities, Retained_Resolved_Entity{
		symbol = symbol, kind = info.kind, type = info.type, mode = mode,
	})
	return .None
}

@(private="package", require_results)
retained_register_foreign_entity :: proc(checker: Retained_Checker, symbol: Symbol_ID, type: Type_ID, attributes: Retained_Foreign_Entity_Attributes) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	info := artifact.symbols[int(symbol) - 1]
	mode := Addressing_Mode.Value if info.kind == .Procedure else Addressing_Mode.Variable
	if info.kind != .Procedure && info.kind != .Variable {return .Invalid_Kind}
	resolved_type := type
	if info.type != 0 {
		equal, equal_error := types_equal(data.artifact, info.type, type)
		if equal_error != .None {return equal_error}
		if !equal {return .Invalid_Type}
		resolved_type = info.type
	}
	if attributes.link_name == 0 || u64(attributes.link_name) > u64(len(data.values)) ||
	   data.values[int(attributes.link_name) - 1].value.kind != .String {
		return .Invalid_Value
	}
	if info.kind == .Variable && attributes.require_results {return .Invalid_Kind}
	if attributes.library != 0 &&
	   (u64(attributes.library) > u64(len(artifact.symbols)) ||
	    artifact.symbols[int(attributes.library) - 1].kind != .Library_Name) {
		return .Invalid_Symbol
	}
	if (attributes.deferred_kind == .None) != (attributes.deferred_procedure == 0) ||
	   info.kind == .Variable && attributes.deferred_kind != .None {
		return .Invalid_Value
	}
	for previous in data.resolved_entities {
		if previous.symbol != symbol {continue}
		old := previous.foreign_attributes
		old_name, old_error := retained_foreign_link_string(data, old.link_name)
		new_name, new_error := retained_foreign_link_string(data, attributes.link_name)
		if old_error != .None || new_error != .None {return .Invalid_Value}
		if previous.kind == info.kind && previous.type == resolved_type && previous.mode == mode &&
		   previous.is_foreign && old_name == new_name && old.library == attributes.library &&
		   old.require_results == attributes.require_results &&
		   old.thread_local == attributes.thread_local && old.deferred_kind == attributes.deferred_kind &&
		   old.deferred_procedure == attributes.deferred_procedure {return .None}
		return .Invalid_Value
	}
	if assign_error := artifact_assign_symbol_type(data.artifact, symbol, resolved_type); assign_error != .None {return assign_error}
	if registration_error := retained_register_resolved_entity(checker, symbol, mode); registration_error != .None {
		return registration_error
	}
	for &entry in data.resolved_entities {
		if entry.symbol == symbol {
			entry.is_foreign = true
			entry.foreign_attributes = attributes
			return .None
		}
	}
	return .Invalid_Value
}

@(require_results)
retained_foreign_entity_attributes :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Foreign_Entity_Attributes, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	for entry in data.resolved_entities {
		if entry.symbol != symbol {continue}
		if !entry.is_foreign {return {}, .Invalid_Kind}
		_, error := retained_resolved_entity(checker, symbol)
		if error != .None {return {}, error}
		return entry.foreign_attributes, .None
	}
	return {}, .Unresolved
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
