package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package")
retained_call_missing :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, params, results: Scope_ID, missing: Symbol_ID, node: syntax.Node) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	found_missing := false
	for parameter, index in artifact.symbols {
		if parameter.scope != params && parameter.scope != results {continue}
		if parameter.kind != .Variable || parameter.type == 0 || parameter.any_int ||
		   parameter.by_ptr || parameter.no_alias || parameter.no_capture {
			return retained_expr_uncovered(input, report)
		}
		path: [65]Type_ID
		if !retained_type_proven(artifact, parameter.type, &path, 0) {return retained_expr_uncovered(input, report)}
		if parameter.scope != params {continue}
		id := Symbol_ID(index + 1)
		_, _, found, default_error := parameter_default_value(checker.artifact, id)
		if default_error != .None {return {}, default_error}
		if found {return retained_expr_uncovered(input, report)}
		if id == missing {found_missing = true}
	}
	if !found_missing {return {}, .Invalid_Value}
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
