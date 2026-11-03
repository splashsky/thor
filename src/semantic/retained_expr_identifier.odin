package semantic

import "../diagnostic"
import "../source"

@(private="package")
retained_reference_dependency :: proc(input: Retained_Check_Input, symbol: Symbol_ID, span: source.Span) -> Error {
	if input.retention_owner == 0 {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	return artifact_record_retention_dependency(data.artifact, {
		owner = input.retention_owner, symbol = symbol, reason = .Reference, span = span,
	})
}

@(private="package")
retained_expr_identifier :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	name := view.text[int(node.span.start):int(node.span.end)]
	if name == "_" {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		message := diagnostic.Message{"SEM025", .Error, node.span, "'_' cannot be used as a value", nil, nil, ""}
		if record_error := retained_record_diagnostic(input.diagnostics, message); record_error != .None {
			return {}, record_error
		}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	symbol, lookup_error := lookup_name(data.artifact, input.scope, name)
	if lookup_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if lookup_error != .None {return {}, lookup_error}
	value, universe_error := retained_universe_operand(input.checker, symbol)
	if universe_error == .None {
		value.provenance = {input.node, node.span}
		return value, .None
	}
	if universe_error != .Unresolved {return {}, universe_error}
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return {}, kind_error}
	if kind == .Type_Name {
		type, type_error := retained_resolve_type(input, report)
		if type_error != .None {return {}, type_error}
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
		return Retained_Operand{mode = .Type, type = type, symbol = symbol, provenance = {input.node, node.span}}, .None
	}
	resolved, resolve_error := retained_resolve_declaration(input, symbol, report)
	if resolve_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if resolve_error != .None {return {}, resolve_error}
	if resolved.mode != .Invalid {
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
	}
	resolved.symbol = symbol
	resolved.provenance = {input.node, node.span}
	return resolved, .None
}
