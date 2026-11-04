package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_is_type_query :: proc "contextless" (id: Builtin_ID) -> bool {
	return id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Array) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Enumerated_Array) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Union) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Count) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Count) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Struct_Field_Count) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Internally_Pointer_Like) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Unsigned) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Integer) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Comparable) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Float) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Numeric) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Ordered) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Ordered_Numeric) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Enum) ||
	       id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Proc)
}

@(private="package")
retained_builtin_type_query_name :: proc "contextless" (id: Builtin_ID) -> string {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Type_Is_Array: return "type_is_array"
	case .Intrinsic_Type_Is_Enumerated_Array: return "type_is_enumerated_array"
	case .Intrinsic_Type_Is_Union: return "type_is_union"
	case .Intrinsic_Type_Proc_Parameter_Count: return "type_proc_parameter_count"
	case .Intrinsic_Type_Proc_Return_Count: return "type_proc_return_count"
	case .Intrinsic_Type_Struct_Field_Count: return "type_struct_field_count"
	case .Intrinsic_Type_Is_Internally_Pointer_Like: return "type_is_internally_pointer_like"
	case .Intrinsic_Type_Is_Unsigned: return "type_is_unsigned"
	case .Intrinsic_Type_Is_Integer: return "type_is_integer"
	case .Intrinsic_Type_Is_Comparable: return "type_is_comparable"
	case .Intrinsic_Type_Is_Float: return "type_is_float"
	case .Intrinsic_Type_Is_Numeric: return "type_is_numeric"
	case .Intrinsic_Type_Is_Ordered: return "type_is_ordered"
	case .Intrinsic_Type_Is_Ordered_Numeric: return "type_is_ordered_numeric"
	case .Intrinsic_Type_Is_Enum: return "type_is_enum"
	case .Intrinsic_Type_Is_Proc: return "type_is_proc"
	case: return ""
	}
}

@(private="package")
retained_builtin_type_query :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, argument: syntax.Node_ID, operand: Retained_Operand) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	name := retained_builtin_type_query_name(id)
	if name == "" {return {}, .Invalid_Value}
	struct_count := id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Struct_Field_Count)
	proc_count := id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Count) ||
	              id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Count)
	if operand.mode == .Invalid || operand.mode == .No_Value || operand.mode == .Builtin ||
	   operand.mode == .Procedure_Group || operand.mode == .Generic_Record || operand.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	direct, direct_error := type_info(data.artifact, operand.type)
	if direct_error != .None {return {}, direct_error}
	if direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	info: Type_Info
	if operand.mode == .Type {
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info_error: Error
		info, info_error = type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind == .Invalid || info.kind == .Void || info.kind == .Poly || info.kind == .Tuple {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	if operand.mode != .Type || struct_count && info.kind != .Struct || proc_count && info.kind != .Proc {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		argument_node, node_error := syntax.node(input.tree, argument)
		if node_error != .None || argument_node.span.end < argument_node.span.start ||
		   argument_node.span.end - argument_node.span.start > u64(max(int) - 128) {
			return {}, .Invalid_Value
		}
		spelling := ""
		buffer: []u8
		defer if buffer != nil {delete(buffer, input.scratch)}
		if !struct_count && !proc_count {
			buffer = make([]u8, max(1, int(argument_node.span.end - argument_node.span.start)), input.scratch)
			if buffer == nil {return {}, .Allocation_Failed}
			spelling_error: Error
			spelling, spelling_error = retained_simple_expression_text(input, argument, buffer)
			if spelling_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
			if spelling_error != .None {return {}, spelling_error}
		}
		text := make([]u8, 128 + len(spelling), input.scratch)
		if text == nil {return {}, .Allocation_Failed}
		defer delete(text, input.scratch)
		prefix := "Expected a struct type for '" if struct_count else "Expected a procedure type for '" if proc_count else "Expected a type for '"
		at := copy(text, prefix)
		at += copy(text[at:], name)
		at += copy(text[at:], "'")
		if !struct_count && !proc_count {
			at += copy(text[at:], ", got '")
			at += copy(text[at:], spelling)
			at += copy(text[at:], "'")
		}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = operand.provenance.span, message = string(text[:at])}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		if struct_count || proc_count {return retained_builtin_integer(input, node, 0)}
		return retained_builtin_boolean(input, node, false)
	}
	if proc_count {
		if !info.retained_proc || info.retained_proc_invalid {return {}, retained_uncovered_builtin(input, id, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		scope := info.params if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Count) else info.results
		count: u64
		for symbol in artifact.symbols {
			if symbol.scope != scope {continue}
			if symbol.kind != .Variable || symbol.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
			count += 1
		}
		return retained_builtin_integer(input, node, count)
	}
	if struct_count {
		if !info.retained_struct || info.retained_soa {return {}, retained_uncovered_builtin(input, id, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		count: u64
		for symbol in artifact.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable {return {}, retained_uncovered_builtin(input, id, report)}
			count += 1
		}
		return retained_builtin_integer(input, node, count)
	}
	value := false
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Type_Is_Array:
		value = info.kind == .Array
	case .Intrinsic_Type_Is_Enumerated_Array:
		value = info.kind == .Enumerated_Array
	case .Intrinsic_Type_Is_Union:
		value = info.kind == .Union
	case .Intrinsic_Type_Is_Proc:
		value = info.kind == .Proc
	case .Intrinsic_Type_Is_Comparable:
		comparable, comparable_error := retained_type_comparable(data.artifact, operand.type)
		if comparable_error == .Uncovered_Construct {return {}, retained_uncovered_builtin(input, id, report)}
		if comparable_error != .None {return {}, comparable_error}
		value = comparable
	case .Intrinsic_Type_Is_Enum:
		if info.kind == .Enum && (!info.retained_enum || !info.enum_complete) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		value = info.kind == .Enum
	case .Intrinsic_Type_Is_Float, .Intrinsic_Type_Is_Numeric,
	     .Intrinsic_Type_Is_Ordered, .Intrinsic_Type_Is_Ordered_Numeric:
		value_error: Error
		value, value_error = retained_builtin_numeric_type_query(data.artifact, operand.type, Builtin_Kind(id))
		if value_error == .Uncovered_Construct {return {}, retained_uncovered_builtin(input, id, report)}
		if value_error != .None {return {}, value_error}
	case .Intrinsic_Type_Is_Internally_Pointer_Like:
		value = info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Proc ||
		        info.kind == .Raw_Pointer || info.kind == .CString
		if info.kind == .Basic {
			value = info.basic.typed == .Rawptr || info.basic.typed == .CString || info.basic.typed == .CString16
		}
	case .Intrinsic_Type_Is_Integer:
		if info.kind == .Integer {
			value = true
		} else if info.kind == .Basic {
			class, class_error := retained_value_class(data.artifact, operand.type)
			if class_error != .None && class_error != .Invalid_Kind {return {}, class_error}
			value = class_error == .None && class == .Integer
		}
	case .Intrinsic_Type_Is_Unsigned:
		if info.kind == .Enum {
			base, base_error := retained_underlying_type(data.artifact, info.elem_a)
			if base_error != .None {return {}, base_error}
			base_error_2: Error
			info, base_error_2 = type_info(data.artifact, base)
			if base_error_2 != .None {return {}, base_error_2}
		}
		if info.kind == .Integer {
			value = !info.signed
		} else if info.kind == .Basic {
			#partial switch info.basic.typed {
			case .U8, .Byte, .U16, .U32, .U64, .U128, .Uint, .Uintptr,
			     .U16le, .U32le, .U64le, .U128le, .U16be, .U32be, .U64be, .U128be:
				value = true
			}
		}
	}
	return retained_builtin_boolean(input, node, value)
}

@(private="package")
retained_builtin_numeric_type_query :: proc(artifact: Artifact, type: Type_ID, kind: Builtin_Kind) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	current := type
	for _ in 0..=len(data.types) {
		base, base_error := retained_underlying_type(artifact, current)
		if base_error != .None {return false, base_error}
		info, info_error := type_info(artifact, base)
		if info_error != .None {return false, info_error}
		if info.kind == .Enum {
			if !info.retained_enum || !info.enum_complete || info.elem_a == 0 {return false, .Uncovered_Construct}
			if kind == .Intrinsic_Type_Is_Float {return false, .None}
			current = info.elem_a
			continue
		}
		if info.kind == .Array && kind == .Intrinsic_Type_Is_Numeric {
			if info.elem_a == 0 || !retained_array_count_proven(info.count) {return false, .Uncovered_Construct}
			current = info.elem_a
			continue
		}
		if info.kind == .Integer || info.kind == .Float {
			if kind == .Intrinsic_Type_Is_Float {return info.kind == .Float, .None}
			return true, .None
		}
		if kind == .Intrinsic_Type_Is_Ordered &&
		   (info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Raw_Pointer ||
		    info.kind == .String || info.kind == .CString) {
			return true, .None
		}
		if info.kind != .Basic {return false, .None}
		class, class_error := retained_value_class(artifact, base)
		if class_error == .Invalid_Kind {return false, .None}
		if class_error != .None {return false, class_error}
		#partial switch kind {
		case .Intrinsic_Type_Is_Float:
			return class == .Float, .None
		case .Intrinsic_Type_Is_Numeric:
			return class == .Integer || class == .Float || class == .Complex || class == .Quaternion, .None
		case .Intrinsic_Type_Is_Ordered:
			return class == .Integer || class == .Float || class == .String || class == .Pointer, .None
		case .Intrinsic_Type_Is_Ordered_Numeric:
			return class == .Integer || class == .Float, .None
		case:
			return false, .Invalid_Value
		}
	}
	return false, .Uncovered_Construct
}

@(private="package")
retained_builtin_boolean :: proc(input: Retained_Check_Input, node: syntax.Node, value: bool) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_untyped_basic(data.artifact, .Bool)
	if type_error != .None {return {}, type_error}
	exact, exact_error := retained_store_exact(data, 0, exact_bool(value))
	if exact_error != .None {return {}, exact_error}
	return Retained_Operand{mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}
