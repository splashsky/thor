package semantic

import "../source"

@(private="package")
Retained_Generic_Parameter_Binding :: struct {
	symbol: Symbol_ID,
	operand: Retained_Operand,
}

@(private="package", require_results)
retained_generic_bind :: proc(checker: Retained_Checker, scope: Scope_ID, name: string, value: Retained_Operand, span: source.Span) -> Error {
	if checker == nil {return .Invalid_Value}
	if value.mode != .Type && value.mode != .Constant {return .Invalid_Kind}
	if value.type == 0 || value.mode == .Type && value.exact != 0 ||
	   value.mode == .Constant && value.exact == 0 {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	if value.mode == .Constant && u64(value.exact) > u64(len(data.values)) {return .Invalid_Constant}
	if data.generic_parameters == nil {
		items, allocation_error := make([dynamic]Retained_Generic_Parameter_Binding, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.generic_parameters = items
	}
	if len(data.generic_parameters) == max(int) {return .Too_Large}
	if reserve(&data.generic_parameters, len(data.generic_parameters) + 1) != nil {return .Allocation_Failed}
	kind := Symbol_Kind.Type_Name if value.mode == .Type else Symbol_Kind.Constant
	symbol, error := artifact_symbol(data.artifact, name, scope, kind, value.type, false, span)
	if error != .None {return error}
	operand := value
	operand.symbol = symbol
	operand.provenance = {}
	append(&data.generic_parameters, Retained_Generic_Parameter_Binding{symbol, operand})
	return .None
}

@(private="package")
retained_generic_is_parameter :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID) -> bool {
	for parameter in data.generic_parameters {
		if parameter.symbol == symbol {return true}
	}
	return false
}

@(private="package", require_results)
retained_generic_parameter_operand :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	for parameter in data.generic_parameters {
		if parameter.symbol == symbol {return parameter.operand, .None}
	}
	return {}, .Unresolved
}
