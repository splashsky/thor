package semantic

import big "core:math/big"

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_constant_log2 :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	integer := class_error == .None && class == .Integer
	if class_error == .Invalid_Kind {
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind != .Enum && info.kind != .Bit_Set {return {}, retained_uncovered_builtin(input, id, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
	} else if class_error != .None {
		return {}, class_error
	}
	if operand.mode != .Constant || !integer {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = operand.provenance.span,
			message = "Expected a constant integer for 'constant_log2'",
		}); record_error != .None {return {}, record_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Integer || value.components[0].kind != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	context.allocator = input.scratch
	number, parse_error := parse_int(value.components[0].text, input.scratch)
	if parse_error != .None {return {}, parse_error}
	defer big.int_destroy(&number)
	bits, bits_error := big.count_bits(&number, input.scratch)
	if bits_error != nil {return {}, map_big_error(bits_error)}
	digits: [32]u8
	text := render_i64(i64(bits) - 1, digits[:])
	exact := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
	exact_id, exact_error := retained_store_exact(data, 0, exact)
	if exact_error != .None {return {}, exact_error}
	type, type_error := retained_untyped_basic(data.artifact, .Integer)
	if type_error != .None {return {}, type_error}
	return Retained_Operand{mode = .Constant, type = type, exact = exact_id, provenance = {input.node, node.span}}, .None
}
