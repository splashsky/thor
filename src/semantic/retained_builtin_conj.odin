package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_conj :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	current := operand.type
	array := false
	depth := 0
	for {
		if depth > len(artifact.types) {return {}, retained_uncovered_builtin(input, id, report)}
		depth += 1
		underlying, error := retained_underlying_type(data.artifact, current)
		if error != .None {return {}, error}
		info, info_error := type_info(data.artifact, underlying)
		if info_error != .None {return {}, info_error}
		if info.kind != .Array && info.kind != .Matrix {break}
		array = true
		current = info.elem_a
	}
	class, class_error := retained_value_class(data.artifact, current)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class != .Complex && class != .Quaternion {
		if array {return {}, retained_uncovered_builtin(input, id, report)}
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		spelling := retained_basic_spelling(basic)
		if spelling == "" {return {}, retained_uncovered_builtin(input, id, report)}
		buffer: [192]u8
		at := copy(buffer[:], "Expected a complex or quaternion, got '")
		if len(spelling) > len(buffer) - at - 1 {return {}, retained_uncovered_builtin(input, id, report)}
		at += copy(buffer[at:], spelling)
		at += copy(buffer[at:], "'")
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
		error := retained_record_diagnostic(input.diagnostics, finding)
		if error != .None {return {}, error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	result := Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}
	if array || operand.mode != .Constant {return result, .None}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if class == .Complex && value.kind == .Quaternion {return {}, retained_uncovered_builtin(input, id, report)}
	parts, parts_error := exact_components(value)
	if parts_error == .Invalid_Value {return {}, retained_uncovered_builtin(input, id, report)}
	if parts_error != .None {return {}, parts_error}
	work := Exact_Work{allocator = input.scratch}
	defer exact_work_destroy(&work)
	kind, count := Exact_Kind.Complex, 2
	if class == .Quaternion {kind, count = .Quaternion, 4}
	for i in 1..<count {
		if parts[i].kind == .Invalid {return {}, .Invalid_Constant}
		parts[i], parts_error = exact_work_negate(&work, parts[i])
		if parts_error != .None {return {}, parts_error}
	}
	result.exact, parts_error = retained_store_exact(data, 0, {kind = kind, components = parts})
	if parts_error != .None {return {}, parts_error}
	result.mode = .Constant
	return result, .None
}
