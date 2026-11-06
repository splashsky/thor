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
	writable_indirect := mode == .Variable && (indirect || base.writable_indirect)
	if mode == .Variable && !writable_indirect && base.symbol != 0 {
		registered, registered_error := retained_lexical_operand(input.checker, input.scope, base.symbol)
		if registered_error != .None && registered_error != .Unresolved {return {}, registered_error}
		if registered_error == .None && registered.mode == .Variable && registered.type == base.type {
			writable_indirect = true
		}
	}
	return {
		mode = mode, type = type, provenance = {input.node, node.span}, writable_indirect = writable_indirect,
	}, .None
}
