package semantic

import "../syntax"

@(private="package")
Retained_Procedure_Optimization_Mode :: enum {
	Default,
	None,
	Favor_Size,
}

@(private="package")
Retained_Procedure_Optimization :: struct {
	symbol: Symbol_ID,
	mode: Retained_Procedure_Optimization_Mode,
}

@(private="package")
Retained_Cold_Policy :: enum {
	Unknown,
	Enabled,
	Disabled,
}

@(private="package")
Retained_Procedure_Cold :: struct {
	symbol: Symbol_ID,
	policy: Retained_Cold_Policy,
}

@(private="package", require_results)
retained_record_cold :: proc(checker: Retained_Checker, symbol: Symbol_ID, policy: Retained_Cold_Policy) -> Error {
	if checker == nil || symbol == 0 || policy == .Unknown {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return kind_error}
	if kind != .Procedure && kind != .Constant {return .Invalid_Kind}
	for previous in data.procedure_cold {
		if previous.symbol != symbol {continue}
		return .None if previous.policy == policy else .Invalid_Value
	}
	if data.procedure_cold == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Cold, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.procedure_cold = entries
	}
	if len(data.procedure_cold) == max(int) {return .Too_Large}
	if reserve(&data.procedure_cold, len(data.procedure_cold) + 1) != nil {return .Allocation_Failed}
	append(&data.procedure_cold, {symbol, policy})
	return .None
}

@(private="package", require_results)
retained_optimization_attribute :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, mode: ^Retained_Procedure_Optimization_Mode, report: ^Uncovered_Report) -> Error {
	if mode == nil || mode^ != .Default {return retained_uncovered_node(input, report)}
	exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
	if value_error != .None {return value_error}
	if !present {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	value := data.values[int(exact) - 1].value
	if value.kind != .String {return retained_uncovered_node(input, report)}
	switch value.string_value {
	case "none": mode^ = .None
	case "favor_size": mode^ = .Favor_Size
	case: return retained_uncovered_node(input, report)
	}
	return .None
}

@(private="package", require_results)
retained_record_optimization :: proc(checker: Retained_Checker, symbol: Symbol_ID, mode: Retained_Procedure_Optimization_Mode) -> Error {
	if checker == nil || symbol == 0 || mode == .Default {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return kind_error}
	if kind != .Procedure {return .Invalid_Kind}
	for previous in data.procedure_optimizations {
		if previous.symbol != symbol {continue}
		return .None if previous.mode == mode else .Invalid_Value
	}
	if data.procedure_optimizations == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Optimization, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.procedure_optimizations = entries
	}
	if len(data.procedure_optimizations) == max(int) {return .Too_Large}
	if reserve(&data.procedure_optimizations, len(data.procedure_optimizations) + 1) != nil {return .Allocation_Failed}
	append(&data.procedure_optimizations, {symbol, mode})
	return .None
}
