package semantic

import "../source"

@(private="package", require_results)
retained_generic_bind_type :: proc(checker: Retained_Checker, scope: Scope_ID, name: string, type: Type_ID, span: source.Span) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	if data.generic_parameters == nil {
		items, allocation_error := make([dynamic]Symbol_ID, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.generic_parameters = items
	}
	if len(data.generic_parameters) == max(int) {return .Too_Large}
	if reserve(&data.generic_parameters, len(data.generic_parameters) + 1) != nil {return .Allocation_Failed}
	symbol, error := artifact_symbol(data.artifact, name, scope, .Type_Name, type, false, span)
	if error != .None {return error}
	append(&data.generic_parameters, symbol)
	return .None
}

@(private="package")
retained_generic_is_parameter :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID) -> bool {
	for parameter in data.generic_parameters {
		if parameter == symbol {return true}
	}
	return false
}
