package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_call_signature_supported :: proc(input: Retained_Check_Input, params, results: Scope_ID, allow_any_int := false, allow_defaults := false) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	for parameter, index in artifact.symbols {
		if parameter.scope != params && parameter.scope != results {continue}
		if parameter.kind != .Variable || parameter.type == 0 ||
		   parameter.any_int && (!allow_any_int || parameter.scope != params) ||
		   parameter.by_ptr || parameter.no_alias || parameter.no_capture {
			return false, .None
		}
		path: [65]Type_ID
		if !retained_type_proven(artifact, parameter.type, &path, 0) {return false, .None}
		if parameter.scope != params {continue}
		id := Symbol_ID(index + 1)
		found, proven, default_error := retained_proven_parameter_default(input, id)
		if default_error != .None {return false, default_error}
		if found && !allow_defaults {return false, .None}
		if found && !proven {
			_, supported, proof_error := retained_caller_expression_default_proof(input, id)
			if proof_error != .None {return false, proof_error}
			if !supported {return false, .None}
		}
	}
	return true, .None
}

@(private="package")
retained_call_missing :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, params, results: Scope_ID, missing: Symbol_ID, node: syntax.Node, allow_any_int := false, allow_defaults := false) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	supported, signature_error := retained_call_signature_supported(input, params, results, allow_any_int, allow_defaults)
	if signature_error != .None {return {}, signature_error}
	if !supported {return retained_expr_uncovered(input, report)}
	if missing == 0 || u64(missing) > u64(len(artifact.symbols)) ||
	   artifact.symbols[int(missing) - 1].scope != params {return {}, .Invalid_Value}
	parameter := artifact.symbols[int(missing) - 1]
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	type_name, rendered := render_deref_type(checker.artifact, parameter.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !rendered {return retained_expr_uncovered(input, report)}
	name := member_name(artifact, parameter)
	if len(name) == 0 {name = "_"}
	prefix := "Parameter '"
	middle := "' of type '"
	suffix := "' is missing in procedure call"
	base_length := len(prefix) + len(middle) + len(suffix)
	if len(name) > max(int) - base_length || len(type_name) > max(int) - base_length - len(name) {return {}, .Too_Large}
	message := make([]u8, base_length + len(name) + len(type_name), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], middle)
	at += copy(message[at:], type_name)
	at += copy(message[at:], suffix)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span, message = string(message[:at]),
	}); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
