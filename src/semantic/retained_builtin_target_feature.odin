package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_target_feature :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	if !input.target_features_proven {return {}, retained_uncovered_builtin(input, id, report)}
	operand, error := retained_builtin_expression_or_type(input, report, first)
	if error != .None {return {}, error}
	#partial switch operand.mode {
	case .Type, .Value, .Variable, .Context, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	if info.kind == .Proc {
		if !info.retained_proc {return {}, retained_uncovered_builtin(input, id, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		required, enabled, feature_error := retained_call_features_text(artifact, base)
		if feature_error != .None {return {}, feature_error}
		features := required if required != "" else enabled
		if features == "" {
			if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			argument, argument_error := syntax.node(input.tree, first)
			if argument_error != .None {return {}, .Invalid_Value}
			finding := diagnostic.Message{
				code = "SEM013", severity = .Error, primary = argument.span,
				message = "Expected the procedure type given to 'has_target_feature' to have @(require_target_feature=\"...\") or @(enable_target_feature=\"...\")",
			}
			if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		}
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		return retained_builtin_boolean(input, node, target.target_feature_enabled(input.description, features))
	}
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class == .String &&
	   !(info.kind == .Basic && info.basic.untyped == .String || retained_legacy_basic(info) == .String) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if class != .String || operand.mode != .Constant {
		if class != .String && class != .Bool && class != .Integer && class != .Float &&
		   class != .Complex && class != .Quaternion {return {}, retained_uncovered_builtin(input, id, report)}
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None {return {}, .Invalid_Value}
		finding := diagnostic.Message{
			code = "SEM013", severity = .Error, primary = argument.span,
			message = "Expected a constant string or procedure type for 'has_target_feature'",
		}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return retained_builtin_boolean(input, node, true)
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .String {return {}, retained_uncovered_builtin(input, id, report)}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	valid, invalid := target.target_feature_valid_globally(value.string_value)
	if !valid {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None {return {}, .Invalid_Value}
		parts := [?]string{"Target feature '", invalid, "' is not a valid target feature"}
		size := 0
		for part in parts {
			if len(part) > max(int) - size {return {}, .Too_Large}
			size += len(part)
		}
		message := make([]u8, size, input.scratch)
		if message == nil {return {}, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := 0
		for part in parts {at += copy(message[at:], part)}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument.span, message = string(message)}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	}
	return retained_builtin_boolean(input, node, target.target_feature_enabled(input.description, value.string_value))
}
