package semantic

@(private="package")
Retained_Procedure_Deprecation :: struct {
	symbol: Symbol_ID,
	message: Exact_ID,
}

@(private="package", require_results)
retained_record_procedure_deprecation :: proc(checker: Retained_Checker, symbol: Symbol_ID, message: Exact_ID) -> Error {
	data := (^Retained_Checker_Data)(checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return kind_error}
	if kind != .Procedure || message == 0 || u64(message) > u64(len(data.values)) {return .Invalid_Value}
	value := data.values[int(message) - 1].value
	if value.kind != .String || len(value.string_value) == 0 {return .Invalid_Value}
	for previous in data.procedure_deprecations {
		if previous.symbol != symbol {continue}
		if previous.message == 0 || u64(previous.message) > u64(len(data.values)) {return .Invalid_Value}
		prior := data.values[int(previous.message) - 1].value
		return .None if prior.kind == .String && prior.string_value == value.string_value else .Invalid_Value
	}
	if data.procedure_deprecations == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Deprecation, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.procedure_deprecations = entries
	}
	if len(data.procedure_deprecations) == max(int) {return .Too_Large}
	if reserve(&data.procedure_deprecations, len(data.procedure_deprecations) + 1) != nil {return .Allocation_Failed}
	append(&data.procedure_deprecations, Retained_Procedure_Deprecation{symbol, message})
	return .None
}

@(private="package", require_results)
retained_deprecated_use :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> Error {
	if symbol == 0 {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	for entry in data.procedure_deprecations {
		if entry.symbol == symbol {return retained_uncovered_node(input, report)}
	}
	return .None
}
