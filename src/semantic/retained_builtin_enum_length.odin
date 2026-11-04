package semantic

import "../syntax"

@(private="package")
retained_builtin_enum_length :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, type: Type_ID, info: Type_Info) -> (Retained_Operand, Error) {
	if !info.retained_enum || !info.enum_complete || info.enum_min == 0 || info.enum_max == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if id == Builtin_ID(Builtin_Kind.Len) {
		count: u64
		for value in artifact.enum_values {
			if value.owner == type {count += 1}
		}
		return retained_builtin_integer(input, node, count)
	}
	minimum, min_error := constant_text(data.artifact, info.enum_min)
	maximum, max_error := constant_text(data.artifact, info.enum_max)
	if min_error != .None {return {}, min_error}
	if max_error != .None {return {}, max_error}
	low := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = minimum}, {}, {}, {}}}
	high := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = maximum}, {}, {}, {}}}
	one := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
	difference_buffer, result_buffer: [64]u8
	difference, difference_error := exact_binary(.Sub, high, low, {}, difference_buffer[:], input.scratch)
	if difference_error != .None {return {}, difference_error}
	value, value_error := exact_binary(.Add, difference, one, {}, result_buffer[:], input.scratch)
	if value_error != .None {return {}, value_error}
	result_type, type_error := retained_untyped_basic(data.artifact, .Integer)
	if type_error != .None {return {}, type_error}
	exact, exact_error := retained_store_exact(data, 0, value)
	if exact_error != .None {return {}, exact_error}
	return Retained_Operand{mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, .None
}
