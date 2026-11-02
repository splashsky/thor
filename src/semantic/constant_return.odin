package semantic

import "../source"

Constant_Return :: struct {
	procedure: Symbol_ID,
	result_type: Type_ID,
	constant: Constant_ID,
	span: source.Span,
}

@(private="package", require_results)
valid_constant_return :: proc(data: ^Artifact_Data, value: Constant_Return) -> Error {
	if value.procedure == 0 || u64(value.procedure) > u64(len(data.symbols)) {return .Invalid_Symbol}
	symbol := data.symbols[int(value.procedure) - 1]
	if symbol.kind != .Procedure || symbol.type == 0 {return .Invalid_Kind}
	if value.result_type == 0 || u64(value.result_type) > u64(len(data.types)) {return .Invalid_Type}
	if value.constant == 0 || u64(value.constant) > u64(len(data.constants)) {return .Invalid_Constant}
	if data.constants[int(value.constant) - 1].kind != .Integer {return .Invalid_Kind}
	if value.span.file == 0 || value.span.start > value.span.end {return .Invalid_Value}
	results: [1]Type_ID
	count, error := proc_result_types(Artifact(data), symbol.type, results[:])
	if error != .None {return error}
	if count != 1 {return .Invalid_Kind}
	equal, equal_error := types_equal(Artifact(data), results[0], value.result_type)
	if equal_error != .None {return equal_error}
	if !equal {return .Invalid_Type}
	base, base_error := type_identity(Artifact(data), value.result_type)
	if base_error != .None {return base_error}
	if data.types[int(base) - 1].kind != .Integer {return .Invalid_Type}
	return .None
}

@(require_results)
artifact_record_constant_return :: proc(artifact: Artifact, value: Constant_Return) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if error = valid_constant_return(data, value); error != .None {return error}
	for prior in data.call_returns {if prior.procedure == value.procedure {return .Invalid_Value}}
	for prior in data.constant_returns {
		if prior.procedure == value.procedure {
			equal, type_error := types_equal(artifact, prior.result_type, value.result_type)
			old_text, old_error := constant_text(artifact, prior.constant)
			new_text, new_error := constant_text(artifact, value.constant)
			if type_error != .None || old_error != .None || new_error != .None {return .Dangling_Reference}
			return .None if equal && prior.span == value.span && old_text == new_text else .Invalid_Value
		}
	}
	if u64(len(data.constant_returns)) >= u64(max(u32)) {return .Too_Large}
	if data.constant_returns == nil {
		items, allocation_error := make([dynamic]Constant_Return, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.constant_returns = items
	}
	if reserve(&data.constant_returns, len(data.constant_returns) + 1) != nil {return .Allocation_Failed}
	append(&data.constant_returns, value)
	return .None
}

@(require_results)
constant_return_info :: proc(artifact: Artifact, procedure: Symbol_ID) -> (Constant_Return, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if !data.published {return {}, .Unresolved}
	if procedure == 0 || u64(procedure) > u64(len(data.symbols)) {return {}, .Invalid_Symbol}
	for item in data.constant_returns {
		if item.procedure == procedure {return item, .None}
	}
	return {}, .Unresolved
}

@(require_results)
published_proc_is_cdecl :: proc(artifact: Artifact, procedure: Symbol_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	if !data.published {return false, .Unresolved}
	if procedure == 0 || u64(procedure) > u64(len(data.symbols)) {return false, .Invalid_Symbol}
	symbol := data.symbols[int(procedure) - 1]
	if symbol.kind != .Procedure || symbol.type == 0 {return false, .Invalid_Kind}
	canonical, type_error := type_identity(artifact, symbol.type)
	if type_error != .None {return false, type_error}
	info := data.types[int(canonical) - 1]
	if info.kind != .Proc {return false, .Invalid_Kind}
	convention, ok := conv_canonical(data, info.conv_off, info.conv_len)
	if !ok {return false, .Dangling_Reference}
	return convention == "cdecl", .None
}

@(private="package", require_results)
validate_constant_returns :: proc(data: ^Artifact_Data) -> Error {
	for value, i in data.constant_returns {
		if error := valid_constant_return(data, value); error != .None {return error}
		for previous in data.constant_returns[:i] {
			if previous.procedure == value.procedure {return .Invalid_Value}
		}
	}
	return .None
}
