package semantic

import "../source"

Call_Return :: struct {
	procedure: Symbol_ID,
	callee: Symbol_ID,
	result_type: Type_ID,
	span: source.Span,
}

@(private="package", require_results)
valid_call_return :: proc(data: ^Artifact_Data, value: Call_Return) -> Error {
	if value.procedure == 0 || value.callee == 0 || u64(value.procedure) > u64(len(data.symbols)) || u64(value.callee) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if value.procedure == value.callee {return .Invalid_Value}
	caller := data.symbols[int(value.procedure) - 1]
	callee := data.symbols[int(value.callee) - 1]
	if caller.kind != .Procedure || callee.kind != .Procedure || caller.type == 0 || callee.type == 0 {return .Invalid_Kind}
	if caller.scope == 0 || caller.scope != callee.scope || u64(caller.scope) > u64(len(data.scopes)) || data.scopes[int(caller.scope) - 1].kind != .Package {return .Invalid_Scope}
	if value.result_type != 0 && u64(value.result_type) > u64(len(data.types)) {return .Invalid_Type}
	if value.span.file == 0 || value.span.start > value.span.end {return .Invalid_Value}
	artifact := Artifact(data)
	count, param_error := proc_param_types(artifact, callee.type, nil)
	if param_error != .None || count != 0 {return .Invalid_Kind}
	if value.result_type == 0 {
		caller_count, caller_error := proc_result_count(artifact, caller.type)
		callee_count, callee_error := proc_result_count(artifact, callee.type)
		if caller_error != .None || callee_error != .None || caller_count != 0 || callee_count != 0 {return .Invalid_Kind}
		return .None
	}
	caller_results, callee_results: [1]Type_ID
	caller_count, caller_error := proc_result_types(artifact, caller.type, caller_results[:])
	callee_count, callee_error := proc_result_types(artifact, callee.type, callee_results[:])
	if caller_error != .None || callee_error != .None || caller_count != 1 || callee_count != 1 {return .Invalid_Kind}
	caller_equal, caller_equal_error := types_equal(artifact, caller_results[0], value.result_type)
	callee_equal, callee_equal_error := types_equal(artifact, callee_results[0], value.result_type)
	if caller_equal_error != .None || callee_equal_error != .None {return .Invalid_Type}
	if !caller_equal || !callee_equal {return .Invalid_Type}
	base, base_error := type_identity(artifact, value.result_type)
	if base_error != .None || base == 0 || u64(base) > u64(len(data.types)) || data.types[int(base) - 1].kind != .Integer {return .Invalid_Type}
	return .None
}

@(require_results)
artifact_record_call_return :: proc(artifact: Artifact, value: Call_Return) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if error = valid_call_return(data, value); error != .None {return error}
	for prior in data.constant_returns {if prior.procedure == value.procedure {return .Invalid_Value}}
	for prior in data.empty_procedures {if prior.procedure == value.procedure {return .Invalid_Value}}
	for prior in data.call_returns {
		if prior.procedure == value.procedure {return .None if prior == value else .Invalid_Value}
	}
	if u64(len(data.call_returns)) >= u64(max(u32)) {return .Too_Large}
	if data.call_returns == nil {
		items, allocation_error := make([dynamic]Call_Return, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.call_returns = items
	}
	if reserve(&data.call_returns, len(data.call_returns) + 1) != nil {return .Allocation_Failed}
	append(&data.call_returns, value)
	return .None
}

@(require_results)
call_return_info :: proc(artifact: Artifact, procedure: Symbol_ID) -> (Call_Return, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if !data.published {return {}, .Unresolved}
	if procedure == 0 || u64(procedure) > u64(len(data.symbols)) {return {}, .Invalid_Symbol}
	for item in data.call_returns {if item.procedure == procedure {return item, .None}}
	return {}, .Unresolved
}

@(private="package", require_results)
validate_call_returns :: proc(data: ^Artifact_Data) -> Error {
	for value, i in data.call_returns {
		if error := valid_call_return(data, value); error != .None {return error}
		for previous in data.call_returns[:i] {if previous.procedure == value.procedure {return .Invalid_Value}}
		for previous in data.constant_returns {if previous.procedure == value.procedure {return .Invalid_Value}}
		for previous in data.empty_procedures {if previous.procedure == value.procedure {return .Invalid_Value}}
	}
	return .None
}
