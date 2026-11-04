package semantic

import "../syntax"
import "../target"

@(private="package")
retained_builtin_type_element :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	type, type_error := retained_builtin_type_argument(input, id, report, first)
	if type_error != .None {return {}, type_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	result := type
	#partial switch info.kind {
	case .Pointer, .Array, .Enumerated_Array, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .SIMD:
		result = info.elem_a
		if result == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	case .Basic:
		kind := target.Basic_Kind.Invalid
		#partial switch info.basic.typed {
		case .Complex32, .Quaternion64: kind = .F16
		case .Complex64, .Quaternion128: kind = .F32
		case .Complex128, .Quaternion256: kind = .F64
		}
		if kind != .Invalid {
			result, type_error = retained_typed_basic(data.artifact, kind)
			if type_error != .None {return {}, type_error}
		}
	}
	return Retained_Operand{mode = .Type, type = result, provenance = {input.node, node.span}}, .None
}
