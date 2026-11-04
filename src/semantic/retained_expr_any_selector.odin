package semantic

import "../syntax"
import "../target"

@(private="package")
retained_any_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, indirect: bool, member: string) -> (Retained_Operand, Error) {
	kind: target.Basic_Kind
	switch member {
	case "data": kind = .Rawptr
	case "id":   kind = .Typeid
	case: return retained_expr_uncovered(input, report)
	}
	checker := (^Retained_Checker_Data)(input.checker)
	type, error := retained_typed_basic(checker.artifact, kind)
	if error != .None {return {}, error}
	mode := base.mode
	if indirect {mode = .Variable}
	return {mode = mode, type = type, provenance = {input.node, node.span}}, .None
}
