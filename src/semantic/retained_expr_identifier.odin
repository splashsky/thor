package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_reference_dependency :: proc(input: Retained_Check_Input, symbol: Symbol_ID, span: source.Span) -> Error {
	if input.retention_owner == 0 {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	if retained_generic_is_parameter(data, symbol) {return .None}
	referenced := symbol
	if input.lexical_body != nil {
		body := (^Retained_Lexical_Body_Data)(input.lexical_body)
		for body != nil {
			for field in body.using_fields {
				if field.symbol == referenced {
					if carrier_error := artifact_record_retention_dependency(data.artifact, {
						owner = input.retention_owner, symbol = field.carrier, reason = .Reference, span = span,
					}); carrier_error != .None {return carrier_error}
					referenced = field.field
					break
				}
			}
			body = (^Retained_Lexical_Body_Data)(body.parent)
		}
	}
	return artifact_record_retention_dependency(data.artifact, {
		owner = input.retention_owner, symbol = referenced, reason = .Reference, span = span,
	})
}

@(private="package", require_results)
retained_undeclared_name :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, name: string) -> Error {
	if input.lexical_body == nil || input.diagnostics == nil {return retained_uncovered_node(input, report)}
	prefix := "Undeclared name: "
	if len(name) > max(int) - len(prefix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = span, message = string(message[:at]),
	})
}

@(private="package")
retained_expr_identifier :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_expr_identifier_internal(input, report, false)
}

@(private="package")
retained_expr_identifier_internal :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, allow_import: bool, allow_generic_procedure := false) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	if u64(node.tokens.end) == u64(node.tokens.start) + 1 {
		token, token_error := syntax.token(input.tree, node.tokens.start)
		if token_error != .None {return {}, .Invalid_Value}
		if token.kind == .Kw_Context {
			if token.span != node.span {return {}, .Invalid_Value}
			return retained_expr_context(input, report, node)
		}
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
	symbol, lookup_error := retained_lookup_checked(input, name, report)
	if lookup_error == .Unresolved {
		if name_error := retained_undeclared_name(input, report, node.span, name); name_error != .None {return {}, name_error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if lookup_error != .None {return {}, lookup_error}
	parameter, parameter_error := retained_generic_parameter_operand(data, symbol)
	if parameter_error == .None {
		parameter.provenance = {input.node, node.span}
		return parameter, .None
	}
	if parameter_error != .Unresolved {return {}, parameter_error}
	value, universe_error := retained_universe_operand(input.checker, symbol)
	if universe_error == .None {
		value.provenance = {input.node, node.span}
		return value, .None
	}
	if universe_error != .Unresolved {return {}, universe_error}
	entity, entity_error := retained_resolved_entity(input.checker, symbol)
	if entity_error == .None {
		if deprecated_error := retained_deprecated_use(input, entity.symbol, report); deprecated_error != .None {return {}, deprecated_error}
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
		entity.provenance = {input.node, node.span}
		return entity, .None
	}
	if entity_error != .Unresolved {return {}, entity_error}
	if validation_error := retained_validate_entity_kind(input.checker, symbol); validation_error != .None {
		return {}, validation_error
	}
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return {}, kind_error}
	if allow_generic_procedure && kind == .Procedure {
		proven, proof_error := retained_prove_generic_procedure(input, symbol)
		if proof_error != .None {return {}, proof_error}
		if proven {
			if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
				return {}, dependency_error
			}
			return {mode = .Generic_Procedure, symbol = symbol, provenance = {input.node, node.span}}, .None
		}
	}
	if kind == .Label {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		prefix, suffix := "'", "' is a label and cannot be used as an expression"
		if len(name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
		message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
		if message == nil {return {}, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, prefix)
		at += copy(message[at:], name)
		at += copy(message[at:], suffix)
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(message[:at])}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {
			return {}, record_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if kind == .Import_Name {
		_, target_error := retained_import_target(input.checker, symbol)
		if target_error == .Unresolved {return retained_expr_uncovered(input, report)}
		if target_error != .None {return {}, target_error}
		if !allow_import {return retained_import_value_error(input, report, node, name)}
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
		return {mode = .Import_Name, symbol = symbol, provenance = {input.node, node.span}}, .None
	}
	if kind == .Variable {
		binding, binding_error := retained_lexical_operand(input.checker, input.scope, symbol)
		if binding_error == .None {
			if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
				return {}, dependency_error
			}
			binding.provenance = {input.node, node.span}
			binding.nonconstant_origin = input.node
			return binding, .None
		}
		if binding_error != .Unresolved {return {}, binding_error}
	}
	if kind == .Constant {
		member, pending, pending_error := retained_pending_enum_member(input.checker, symbol)
		if pending_error != .None {return {}, pending_error}
		if pending {
			if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
				return {}, dependency_error
			}
			member.provenance = {input.node, node.span}
			return member, .None
		}
	}
	if kind == .Type_Name {
		type, type_error := retained_resolve_type(input, report)
		if type_error != .None {return {}, type_error}
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
		return Retained_Operand{mode = .Type, type = type, symbol = symbol, provenance = {input.node, node.span}}, .None
	}
	resolved, resolve_error := retained_resolve_entity(input, symbol, report)
	if resolve_error == .Unresolved {return retained_expr_uncovered(input, report)}
	if resolve_error != .None {return {}, resolve_error}
	if deprecated_error := retained_deprecated_use(input, symbol, report); deprecated_error != .None {return {}, deprecated_error}
	if deprecated_error := retained_deprecated_use(input, resolved.symbol, report); deprecated_error != .None {return {}, deprecated_error}
	if resolved.mode == .Generic_Procedure && !allow_generic_procedure {
		return retained_expr_uncovered(input, report)
	}
	if resolved.mode == .Import_Name && !allow_import {
		return retained_import_value_error(input, report, node, name)
	}
	if resolved.mode != .Invalid {
		if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
			return {}, dependency_error
		}
	}
	if kind != .Constant || (resolved.mode != .Value && resolved.mode != .Import_Name &&
	   resolved.mode != .Generic_Procedure) || resolved.symbol == 0 {
		resolved.symbol = symbol
	}
	resolved.provenance = {input.node, node.span}
	return resolved, .None
}

@(private="package")
retained_import_value_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, name: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	prefix := "Use of import name '"
	suffix := "' not in the form of 'x.y'"
	if len(name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(message[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {
		return {}, record_error
	}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
