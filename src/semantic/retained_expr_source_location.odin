package semantic

import "../source"
import "../syntax"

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
