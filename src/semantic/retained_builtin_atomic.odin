package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_atomic_load :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.node(input.tree, first)
	if argument_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	pointer, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch pointer.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	direct, direct_error := type_info(data.artifact, pointer.type)
	if direct_error != .None {return {}, direct_error}
	if direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, pointer.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	message := ""
	if info.kind != .Pointer {
		message = "Expected a pointer for 'atomic_load'"
	} else {
		element, element_error := retained_underlying_type(data.artifact, info.elem_a)
		if element_error != .None {return {}, element_error}
		element_info, element_info_error := type_info(data.artifact, element)
		if element_info_error != .None {return {}, element_info_error}
		valid := false
		invalid := false
		#partial switch element_info.kind {
		case .Pointer, .Multi_Pointer, .Proc, .Raw_Pointer, .CString:
			valid = true
		case .Struct:
			invalid = true
		case .Basic:
			basic, basic_error := retained_basic_info(data.artifact, element)
			if basic_error != .None {return {}, basic_error}
			if basic.untyped != .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
			class, class_error := retained_value_class(data.artifact, element)
			if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
			if class_error != .None {return {}, class_error}
			valid = class == .Integer || class == .Float || class == .Bool || class == .Pointer ||
			        basic.typed == .CString || basic.typed == .CString16
			invalid = !valid
		}
		if !valid && !invalid {return {}, retained_uncovered_builtin(input, id, report)}
		if valid {return Retained_Operand{mode = .Value, type = info.elem_a, provenance = {input.node, node.span}}, .None}
		message = "Only an integer, floating-point, boolean, or pointer can be used as an atomic for 'atomic_load'"
	}
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = pointer.provenance.span, message = message}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
