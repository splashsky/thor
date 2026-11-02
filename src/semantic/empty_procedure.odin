package semantic

import "../source"

Empty_Procedure :: struct {
	procedure: Symbol_ID,
	span: source.Span,
}

@(private="package", require_results)
valid_empty_procedure :: proc(data: ^Artifact_Data, value: Empty_Procedure) -> Error {
	if value.procedure == 0 || u64(value.procedure) > u64(len(data.symbols)) {return .Invalid_Symbol}
	symbol := data.symbols[int(value.procedure) - 1]
	if symbol.kind != .Procedure || symbol.type == 0 {return .Invalid_Kind}
	if symbol.scope == 0 || u64(symbol.scope) > u64(len(data.scopes)) || data.scopes[int(symbol.scope) - 1].kind != .Package {return .Invalid_Scope}
	if value.span.file == 0 || value.span.start > value.span.end {return .Invalid_Value}
	count, error := proc_result_count(Artifact(data), symbol.type)
	if error != .None {return error}
	if count != 0 {return .Invalid_Kind}
	return .None
}

@(require_results)
artifact_record_empty_procedure :: proc(artifact: Artifact, value: Empty_Procedure) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if error = valid_empty_procedure(data, value); error != .None {return error}
	for prior in data.call_returns {if prior.procedure == value.procedure {return .Invalid_Value}}
	for prior in data.empty_procedures {
		if prior.procedure == value.procedure {return .None if prior == value else .Invalid_Value}
	}
	if u64(len(data.empty_procedures)) >= u64(max(u32)) {return .Too_Large}
	if data.empty_procedures == nil {
		items, allocation_error := make([dynamic]Empty_Procedure, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.empty_procedures = items
	}
	if reserve(&data.empty_procedures, len(data.empty_procedures) + 1) != nil {return .Allocation_Failed}
	append(&data.empty_procedures, value)
	return .None
}

@(require_results)
empty_procedure_info :: proc(artifact: Artifact, procedure: Symbol_ID) -> (Empty_Procedure, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if !data.published {return {}, .Unresolved}
	if procedure == 0 || u64(procedure) > u64(len(data.symbols)) {return {}, .Invalid_Symbol}
	for item in data.empty_procedures {if item.procedure == procedure {return item, .None}}
	return {}, .Unresolved
}

@(private="package", require_results)
validate_empty_procedures :: proc(data: ^Artifact_Data) -> Error {
	for value, i in data.empty_procedures {
		if error := valid_empty_procedure(data, value); error != .None {return error}
		for previous in data.empty_procedures[:i] {if previous.procedure == value.procedure {return .Invalid_Value}}
	}
	return .None
}
