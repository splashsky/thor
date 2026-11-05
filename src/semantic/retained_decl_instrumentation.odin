package semantic

import "../syntax"

@(private="package")
Retained_Instrumentation_Policy :: enum {
	Default,
	Enabled,
	Disabled,
}

@(private="package")
Retained_Procedure_Instrumentation :: struct {
	symbol: Symbol_ID,
	policy: Retained_Instrumentation_Policy,
	no_sanitize: u8,
}

@(private="package", require_results)
retained_instrumentation_attribute :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, policy: ^Retained_Instrumentation_Policy, report: ^Uncovered_Report) -> Error {
	if policy == nil || policy^ != .Default {return retained_uncovered_node(input, report)}
	exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
	if value_error != .None {return value_error}
	disabled := true
	if present {
		data := (^Retained_Checker_Data)(input.checker)
		value := data.values[int(exact) - 1].value
		if value.kind != .Bool {return retained_uncovered_node(input, report)}
		disabled = value.boolean
	}
	policy^ = .Disabled if disabled else .Enabled
	return .None
}

@(private="package", require_results)
retained_record_instrumentation :: proc(checker: Retained_Checker, symbol: Symbol_ID, policy: Retained_Instrumentation_Policy, no_sanitize := u8(0)) -> Error {
	if checker == nil || symbol == 0 || policy == .Default && no_sanitize == 0 || no_sanitize > 7 {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return kind_error}
	if kind != .Procedure && kind != .Constant {return .Invalid_Kind}
	for previous in data.procedure_instrumentation {
		if previous.symbol != symbol {continue}
		return .None if previous.policy == policy && previous.no_sanitize == no_sanitize else .Invalid_Value
	}
	if data.procedure_instrumentation == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Instrumentation, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.procedure_instrumentation = entries
	}
	if len(data.procedure_instrumentation) == max(int) {return .Too_Large}
	if reserve(&data.procedure_instrumentation, len(data.procedure_instrumentation) + 1) != nil {return .Allocation_Failed}
	append(&data.procedure_instrumentation, {symbol, policy, no_sanitize})
	return .None
}

@(private="package", require_results)
retained_sanitizer_effect_unproven :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> bool {
	if checker == nil || symbol == 0 {return false}
	for entry in (^Retained_Checker_Data)(checker).procedure_instrumentation {
		if entry.symbol == symbol {return entry.no_sanitize != 0}
	}
	return false
}

@(private="package", require_results)
retained_instrumentation_enabled :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> bool {
	if checker == nil || symbol == 0 {return false}
	for entry in (^Retained_Checker_Data)(checker).procedure_instrumentation {
		if entry.symbol == symbol {return entry.policy == .Enabled}
	}
	return false
}
