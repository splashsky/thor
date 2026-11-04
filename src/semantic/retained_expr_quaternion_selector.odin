package semantic

import "../syntax"
import "../target"

@(private="package")
retained_quaternion_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base: Retained_Operand, quaternion: target.Basic_Kind, indirect: bool, member: string) -> (Retained_Operand, Error) {
	if member != "w" && member != "x" && member != "y" && member != "z" {
		return retained_expr_uncovered(input, report)
	}
	kind: target.Basic_Kind
	#partial switch quaternion {
	case .Quaternion64:  kind = .F16
	case .Quaternion128: kind = .F32
	case .Quaternion256: kind = .F64
	case: return {}, .Invalid_Kind
	}
	checker := (^Retained_Checker_Data)(input.checker)
	type, error := retained_typed_basic(checker.artifact, kind)
	if error != .None {return {}, error}
	mode := base.mode
	if indirect {mode = .Variable}
	return {mode = mode, type = type, provenance = {input.node, node.span}}, .None
}
