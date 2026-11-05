package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_bit_set_type :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	if operand.mode == .Invalid || operand.mode == .No_Value || operand.mode == .Builtin ||
	   operand.mode == .Procedure_Group || operand.mode == .Generic_Record || operand.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	direct, direct_error := type_info(data.artifact, operand.type)
	if direct_error != .None {return {}, direct_error}
	if direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind == .Invalid || info.kind == .Poly {return {}, retained_uncovered_builtin(input, id, report)}
	if operand.mode != .Type || info.kind != .Bit_Set {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		message := "Expected a type for 'type_bit_set_underlying_type'"
		if operand.mode == .Type {message = "Expected a bit_set type for 'type_bit_set_underlying_type'"}
		if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Elem_Type) {
			message = "Expected a type for 'type_bit_set_elem_type'"
			if operand.mode == .Type {message = "Expected a bit_set type for 'type_bit_set_elem_type'"}
		}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = operand.provenance.span, message = message}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if !info.retained_bit_set {return {}, retained_uncovered_builtin(input, id, report)}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Elem_Type) {
		if info.elem_a == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		return Retained_Operand{mode = .Type, type = info.elem_a, provenance = {input.node, node.span}}, .None
	}
	backing := info.elem_b
	if backing == 0 {
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		size, _, size_error := retained_type_extent(data.artifact, base, input.description)
		if size_error != .None {return {}, size_error}
		kind: target.Basic_Kind
		switch size {
		case 0, 1: kind = .U8
		case 2: kind = .U16
		case 4: kind = .U32
		case 8: kind = .U64
		case 16: kind = .U128
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		backing, size_error = retained_typed_basic(data.artifact, kind)
		if size_error != .None {return {}, size_error}
	}
	return Retained_Operand{mode = .Type, type = backing, provenance = {input.node, node.span}}, .None
}
