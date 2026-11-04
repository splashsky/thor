package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_proven_outside_procedure :: proc(input: Retained_Check_Input, node: syntax.Node) -> (bool, Error) {
	if input.enclosing_procedure != 0 {return false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	scope := artifact.scopes[int(input.scope) - 1]
	if scope.kind != .File && scope.kind != .Package {return false, .None}
	parent := node.parent
	for parent != 0 {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return false, .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {return false, .None}
		parent = ancestor.parent
	}
	return true, .None
}

@(private="package")
retained_procedure_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, hash: source.Span) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if input.enclosing_procedure == 0 {
		outside, outside_error := retained_proven_outside_procedure(input, node)
		if outside_error != .None {return {}, outside_error}
		if !outside {return retained_expr_uncovered(input, report)}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		finding := diagnostic.Message{
			code = "SEM010", severity = .Error, primary = hash,
			message = "#procedure may only be used within procedures",
		}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if input.source_location_policy != .Normal && input.source_location_policy != .Filename &&
	   input.source_location_policy != .None {return retained_expr_uncovered(input, report)}
	for body in data.procedure_bodies {
		if body.scope != input.scope || body.owner != input.retention_owner ||
		   body.tree != input.tree || body.snapshot != input.snapshot ||
		   body.signature != input.enclosing_procedure {continue}
		parent := node.parent
		for parent != 0 && parent != body.body {
			ancestor, ancestor_error := syntax.node(input.tree, parent)
			if ancestor_error != .None {return {}, .Invalid_Value}
			if ancestor.kind == .Procedure_Expression {return retained_expr_uncovered(input, report)}
			parent = ancestor.parent
		}
		if parent != body.body {return retained_expr_uncovered(input, report)}
		name, name_error := symbol_name(data.artifact, body.owner)
		if name_error != .None {return {}, name_error}
		if input.source_location_policy == .None {name = ""}
		type, type_error := retained_untyped_basic(data.artifact, .String)
		if type_error != .None {return {}, type_error}
		exact, exact_error := retained_store_exact(data, 0, exact_string(name))
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	return retained_expr_uncovered(input, report)
}

@(private="package")
retained_source_location_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, hash: source.Span, spelling: string) -> (Retained_Operand, Error) {
	policy := input.source_location_policy
	if policy != .Normal && policy != .Filename && policy != .None {
		return retained_expr_uncovered(input, report)
	}
	if spelling == "line" {
		line: u64
		if policy != .None {
			position, position_error := source.locate(input.snapshot, hash.start)
			if position_error != .None {return {}, .Invalid_Value}
			line = position.line
			if line > u64(max(i32)) {return retained_expr_uncovered(input, report)}
		}
		return retained_builtin_integer(input, node, line)
	}
	if spelling != "file" && spelling != "directory" {return {}, .Invalid_Value}
	path := ""
	if policy != .None {
		found := false
		for file in input.source_location_files {
			if file.file != hash.file {continue}
			if found || file.path == "" {return {}, .Invalid_Value}
			path, found = file.path, true
		}
		if !found {return retained_expr_uncovered(input, report)}
		if spelling == "directory" {
			end := 0
			for char, index in path {
				if char == '/' || char == '\\' {end = index + 1}
			}
			path = path[:end]
		}
		if policy == .Filename {
			start := 0
			for char, index in path {
				if char == '/' {start = index + 1}
			}
			path = path[start:]
		}
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_untyped_basic(data.artifact, .String)
	if type_error != .None {return {}, type_error}
	value, value_error := retained_store_exact(data, 0, exact_string(path))
	if value_error != .None {return {}, value_error}
	return {mode = .Constant, type = type, exact = value, provenance = {input.node, node.span}}, .None
}
