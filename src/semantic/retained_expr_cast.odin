package semantic

import "../diagnostic"
import "../syntax"
import "../target"
import "core:mem"

@(private="package")
retained_cast_scalar_mismatch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	expression, node_error := syntax.node(input.tree, operand.provenance.id)
	if node_error != .None || expression.span != operand.provenance.span ||
	   expression.span.end < expression.span.start || expression.span.end - expression.span.start > u64(max(int)) {
		return {}, .Invalid_Value
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	buffer := make([]u8, max(1, int(expression.span.end - expression.span.start)), scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	spelling, spelling_error := retained_simple_expression_text(input, operand.provenance.id, buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	data := (^Retained_Checker_Data)(input.checker)
	from, from_ok := render_deref_type(data.artifact, operand.type, input.description, scratch)
	to, to_ok := render_deref_type(data.artifact, destination, input.description, scratch)
	if !from_ok || !to_ok {return retained_expr_uncovered(input, report)}
	message, allocation_error := make([dynamic]u8, 0, 64, scratch)
	if allocation_error != nil {return {}, .Allocation_Failed}
	for part in ([?]string{"Cannot cast '", spelling, "' as '", to, "' from '", from, "'"}) {
		if error := retained_typeid_append(&message, part); error != .None {return {}, error}
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM_SCALAR_CAST", severity = .Error, primary = expression.span, message = string(message[:]),
	})
	if error != .None {return {}, error}
	return {mode = .Invalid, provenance = operand.provenance}, .None
}

@(private="package")
retained_transmute_untyped_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, value_id: syntax.Node_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	value_node, node_error := syntax.node(input.tree, value_id)
	if node_error != .None || value_node.span.end < value_node.span.start ||
	   value_node.span.end - value_node.span.start > u64(max(int) - 64) {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(value_node.span.end - value_node.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, value_id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	message := make([]u8, len(spelling) + 64, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Cannot transmute untyped expression: '")
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = value_node.span, message = string(message[:at]),
	})
	if error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_cast_untyped_constant :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode != .Constant || operand.type == 0 {return retained_expr_uncovered(input, report)}
	source, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if source_error != .None {return {}, source_error}
	if source.untyped == .String {
		target, target_error := retained_underlying_basic(data.artifact, destination)
		if target_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if target_error != .None {return {}, target_error}
		if target.typed != .String && target.typed != .CString &&
		   target.typed != .String16 && target.typed != .CString16 {
			return retained_expr_uncovered(input, report)
		}
		result, error := retained_convert_to_typed(input, operand, destination)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if error != .None {return {}, error}
		result.symbol, result.builtin = 0, 0
		return result, .None
	}
	target, target_error := retained_underlying_basic(data.artifact, destination)
	if target_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if target_error != .None {return {}, target_error}
	if source.untyped == .Invalid || target.typed == .Invalid {return retained_expr_uncovered(input, report)}
	source_class, source_class_error := retained_value_class(data.artifact, operand.type)
	target_class, target_class_error := retained_value_class(data.artifact, destination)
	if source_class_error == .Invalid_Kind || target_class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if source_class_error != .None {return {}, source_class_error}
	if target_class_error != .None {return {}, target_class_error}
	if source_class == .String || source_class == .Pointer || target_class == .String || target_class == .Pointer {
		return retained_expr_uncovered(input, report)
	}
	result, error := retained_convert_to_typed(input, operand, destination)
	if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
		return retained_expr_uncovered(input, report)
	}
	if error != .None {return {}, error}
	result.symbol, result.builtin = 0, 0
	return result, .None
}

@(private="package", require_results)
retained_cstring_pointer_castable :: proc(artifact: Artifact, string_info, pointer_info: Type_Info) -> (bool, Error) {
	string_kind := retained_legacy_basic(string_info)
	if string_kind != .CString && string_kind != .CString16 {return false, .None}
	if retained_legacy_basic(pointer_info) == .Rawptr {return true, .None}
	if pointer_info.kind != .Pointer && pointer_info.kind != .Multi_Pointer {return false, .None}
	element, element_error := type_identity(artifact, pointer_info.elem_a)
	if element_error != .None {return false, element_error}
	info, info_error := type_info(artifact, element)
	if info_error != .None {return false, info_error}
	kind := retained_legacy_basic(info)
	return kind == .U8 if string_kind == .CString else kind == .U16, .None
}

@(private="package")
retained_float_cast_helpers :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, from, to: target.Basic_Kind) -> Error {
	identities: [3]Retained_Runtime_Entity
	count := 0
	if from != to && from == .F16 {
		identities[0], identities[1], count = .Gnu_H2f_Ieee, .Extendhfsf2, 2
	} else if from != to && to == .F16 {
		identities[0], identities[1], identities[2], count = .Truncsfhf2, .Truncdfhf2, .Gnu_F2h_Ieee, 3
	}
	if count == 0 {return .None}
	return retained_expression_runtime_helpers(input, report, identities[:count], true)
}

@(private="package")
retained_expression_runtime_helpers :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, identities: []Retained_Runtime_Entity, required: bool) -> Error {
	if len(identities) > 3 {return .Invalid_Value}
	node, error := retained_check_node(input, report)
	if error != .None {return error}
	data := (^Retained_Checker_Data)(input.checker)
	helpers: [3]Symbol_ID
	for identity, index in identities {
		helper, helper_error := retained_runtime_entity(input, identity)
		if helper_error == .Unresolved || helper_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if helper_error != .None {return helper_error}
		info, info_error := symbol_info(data.artifact, helper)
		if info_error != .None {return info_error}
		if info.kind == .Constant || info.kind == .Procedure && info.type == 0 {
			runtime := input
			runtime.scope, runtime.lexical_body = input.runtime_scope, nil
			names := RETAINED_RUNTIME_NAMES
			selected, lookup_error := retained_lookup_checked(runtime, names[identity], report)
			if lookup_error != .None {return lookup_error}
			if selected != helper {return retained_uncovered_node(input, report)}
			_, resolve_error := retained_resolve_entity(runtime, helper, report)
			if resolve_error == .Unresolved {return retained_uncovered_node(input, report)}
			if resolve_error != .None {return resolve_error}
			info, info_error = symbol_info(data.artifact, helper)
			if info_error != .None {return info_error}
		}
		if info.kind != .Procedure || info.type == 0 {return retained_uncovered_node(input, report)}
		helper_type, type_error := type_info(data.artifact, info.type)
		if type_error != .None {return type_error}
		if helper_type.kind != .Proc {return retained_uncovered_node(input, report)}
		helpers[index] = helper
	}
	for helper in helpers[:len(identities)] {
		if required {
			if root_error := artifact_record_retention_root(data.artifact, {symbol = helper, reason = .Required, span = node.span}); root_error != .None {
				return root_error
			}
		}
		if input.retention_owner != 0 {
			if dependency_error := artifact_record_retention_dependency(data.artifact, {
				owner = input.retention_owner, symbol = helper, reason = .Runtime_Support, span = node.span,
			}); dependency_error != .None {return dependency_error}
		}
	}
	return .None
}

@(private="package")
retained_cast_value :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, destination: Type_ID, explicit: bool) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if operand.type != 0 && (operand.mode == .Value || operand.mode == .Variable || operand.mode == .Context) {
		from_base, from_error := retained_underlying_type(data.artifact, operand.type)
		to_base, to_error := retained_underlying_type(data.artifact, destination)
		if from_error != .None {return {}, from_error}
		if to_error != .None {return {}, to_error}
		from, from_info_error := type_info(data.artifact, from_base)
		to, to_info_error := type_info(data.artifact, to_base)
		if from_info_error != .None {return {}, from_info_error}
		if to_info_error != .None {return {}, to_info_error}
		from_kind, to_kind := retained_legacy_basic(from), retained_legacy_basic(to)
		if from_kind == .CString && to_kind == .String || from_kind == .CString16 && to_kind == .String16 {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, operand.type, &path, 0) ||
			   !retained_type_proven(artifact, destination, &path, 0) {
				return retained_expr_uncovered(input, report)
			}
			identity := Retained_Runtime_Entity.CString_To_String
			if from_kind == .CString16 {identity = .CString16_To_String16}
			if helper_error := retained_expression_runtime_helpers(input, report, {identity}, false); helper_error != .None {
				return {}, helper_error
			}
			result := operand
			result.mode, result.type, result.exact, result.symbol, result.builtin = .Value, destination, 0, 0, 0
			result.writable_indirect = false
			return result, .None
		}
		if from.kind == .Slice && from.elem_a != 0 {
			element, element_error := type_identity(data.artifact, from.elem_a)
			if element_error != .None {return {}, element_error}
			element_info, element_info_error := type_info(data.artifact, element)
			if element_info_error != .None {return {}, element_info_error}
			element_kind := retained_legacy_basic(element_info)
			target_kind := retained_legacy_basic(to)
			if element_kind == .U8 && (target_kind == .String || target_kind == .String16 || target_kind == .CString16) ||
			   element_kind == .U16 && target_kind == .String16 {
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return {}, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, operand.type, &path, 0) ||
				   !retained_type_proven(artifact, destination, &path, 0) {
					return retained_expr_uncovered(input, report)
				}
				result := operand
				result.mode, result.type, result.exact, result.symbol, result.builtin = .Value, destination, 0, 0, 0
				result.writable_indirect = false
				return result, .None
			}
		}
	}
	if operand.mode == .Constant && operand.type != 0 && operand.exact != 0 &&
	   u64(operand.exact) <= u64(len(data.values)) {
		from, from_error := retained_underlying_basic(data.artifact, operand.type)
		to, to_error := retained_underlying_basic(data.artifact, destination)
		if from_error != .None && from_error != .Invalid_Kind {return {}, from_error}
		if to_error != .None && to_error != .Invalid_Kind {return {}, to_error}
		if from_error == .None && to_error == .None && from.typed != .Invalid && to.typed != .Invalid {
			from_class, from_class_error := retained_value_class(data.artifact, operand.type)
			to_class, to_class_error := retained_value_class(data.artifact, destination)
			if from_class_error != .None && from_class_error != .Invalid_Kind {return {}, from_class_error}
			if to_class_error != .None && to_class_error != .Invalid_Kind {return {}, to_class_error}
			if from_class_error == .None && to_class_error == .None &&
			   from_class == .Integer && to_class == .Integer {
				equal, equal_error := types_equal(data.artifact, operand.type, destination)
				if equal_error != .None {return {}, equal_error}
				if !equal {
					exact_type, exact_type_error := retained_exact_destination(input.description, to.typed)
					if exact_type_error != .None {return {}, exact_type_error}
					exact, convert_error := retained_convert_exact(input, data.values[int(operand.exact) - 1].value, exact_type, true)
					if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
					   convert_error == .Overflow || convert_error == .Truncates {
						return retained_expr_uncovered(input, report)
					}
					if convert_error != .None {return {}, convert_error}
					result := operand
					result.type, result.exact, result.symbol, result.builtin = destination, exact, 0, 0
					return result, .None
				}
			}
		}
		from_base, from_base_error := retained_underlying_type(data.artifact, operand.type)
		to_base, to_base_error := retained_underlying_type(data.artifact, destination)
		if from_base_error == .Invalid_Kind || from_base_error == .Unresolved ||
		   to_base_error == .Invalid_Kind || to_base_error == .Unresolved {
			return retained_expr_uncovered(input, report)
		}
		if from_base_error != .None {return {}, from_base_error}
		if to_base_error != .None {return {}, to_base_error}
		from_info, from_info_error := type_info(data.artifact, from_base)
		to_info, to_info_error := type_info(data.artifact, to_base)
		if from_info_error != .None {return {}, from_info_error}
		if to_info_error != .None {return {}, to_info_error}
		from_pointer := from_info.kind == .Pointer || from_info.kind == .Multi_Pointer ||
		                retained_legacy_basic(from_info) == .Rawptr
		to_pointer := to_info.kind == .Pointer || to_info.kind == .Multi_Pointer ||
		              retained_legacy_basic(to_info) == .Rawptr
		from_uintptr := retained_legacy_basic(from_info) == .Uintptr
		to_uintptr := retained_legacy_basic(to_info) == .Uintptr
		if data.values[int(operand.exact) - 1].value.kind == .Integer &&
		   (from_uintptr && to_pointer || from_pointer && (to_pointer || to_uintptr)) {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, operand.type, &path, 0) ||
			   !retained_type_proven(artifact, destination, &path, 0) {
				return retained_expr_uncovered(input, report)
			}
			exact_type, exact_type_error := retained_exact_destination(input.description, .Uintptr)
			if exact_type_error != .None {return {}, exact_type_error}
			buffer: [32]u8
			_, exact_error := exact_convert(data.values[int(operand.exact) - 1].value, exact_type, buffer[:], input.scratch)
			if exact_error == .Invalid_Kind || exact_error == .Invalid_Value ||
			   exact_error == .Overflow || exact_error == .Truncates {
				return retained_expr_uncovered(input, report)
			}
			if exact_error != .None {return {}, exact_error}
			equal, equal_error := types_equal(data.artifact, operand.type, destination)
			if equal_error != .None {return {}, equal_error}
			if equal && explicit {
				if .Cast in input.options.vet {return retained_expr_uncovered(input, report)}
				_, supported_policy, policy_error := retained_body_using_policy(input)
				if policy_error != .None {return {}, policy_error}
				if !supported_policy {return retained_expr_uncovered(input, report)}
			}
			result := operand
			result.type, result.symbol, result.builtin = destination, 0, 0
			return result, .None
		}
	}
	if operand.type != 0 && (operand.mode == .Value || operand.mode == .Variable) {
		from_base, from_base_error := retained_underlying_type(data.artifact, operand.type)
		if from_base_error != .None {return {}, from_base_error}
		to_base, to_base_error := retained_underlying_type(data.artifact, destination)
		if to_base_error != .None {return {}, to_base_error}
		from_info, from_info_error := type_info(data.artifact, from_base)
		if from_info_error != .None {return {}, from_info_error}
		to_info, to_info_error := type_info(data.artifact, to_base)
		if to_info_error != .None {return {}, to_info_error}
		from_pointer := from_info.kind == .Pointer || from_info.kind == .Multi_Pointer ||
		                retained_legacy_basic(from_info) == .Rawptr
		to_pointer := to_info.kind == .Pointer || to_info.kind == .Multi_Pointer ||
		              retained_legacy_basic(to_info) == .Rawptr
		from_uintptr := retained_legacy_basic(from_info) == .Uintptr
		to_uintptr := retained_legacy_basic(to_info) == .Uintptr
		string_to_pointer, string_error := retained_cstring_pointer_castable(data.artifact, from_info, to_info)
		if string_error != .None {return {}, string_error}
		pointer_to_string, pointer_error := retained_cstring_pointer_castable(data.artifact, to_info, from_info)
		if pointer_error != .None {return {}, pointer_error}
		if from_pointer && (to_pointer || to_uintptr) || from_uintptr && to_pointer ||
		   string_to_pointer || pointer_to_string {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, operand.type, &path, 0) ||
			   !retained_type_proven(artifact, destination, &path, 0) {
				return retained_expr_uncovered(input, report)
			}
			equal, equal_error := types_equal(data.artifact, operand.type, destination)
			if equal_error != .None {return {}, equal_error}
			if equal && explicit {
				if .Cast in input.options.vet {return retained_expr_uncovered(input, report)}
				_, supported_policy, policy_error := retained_body_using_policy(input)
				if policy_error != .None {return {}, policy_error}
				if !supported_policy {return retained_expr_uncovered(input, report)}
			}
			result := operand
			result.mode, result.type, result.exact, result.symbol, result.builtin = .Value, destination, 0, 0, 0
			result.writable_indirect = false
			return result, .None
		}
		from_class, from_error := retained_value_class(data.artifact, operand.type)
		to_class, to_error := retained_value_class(data.artifact, destination)
		if from_error != .None && from_error != .Invalid_Kind {return {}, from_error}
		if to_error != .None && to_error != .Invalid_Kind {return {}, to_error}
		if from_error == .None && to_error == .None &&
		   ((from_class == .String && to_class != .String && to_class != .Pointer) ||
		    (to_class == .String && from_class != .String && from_class != .Pointer)) {
			return retained_cast_scalar_mismatch(input, report, operand, destination)
		}
		if from_error == .None && to_error == .None && from_class == .Float && to_class == .Float {
			from, from_basic_error := retained_underlying_basic(data.artifact, operand.type)
			to, to_basic_error := retained_underlying_basic(data.artifact, destination)
			if from_basic_error != .None {return {}, from_basic_error}
			if to_basic_error != .None {return {}, to_basic_error}
			supported_from := from.typed == .F16 || from.typed == .F32 || from.typed == .F64
			supported_to := to.typed == .F16 || to.typed == .F32 || to.typed == .F64
			equal, equal_error := types_equal(data.artifact, operand.type, destination)
			if equal_error != .None {return {}, equal_error}
			if supported_from && supported_to && !equal {
				helper_error := retained_float_cast_helpers(input, report, from.typed, to.typed)
				if helper_error != .None {return {}, helper_error}
				result := operand
				result.mode, result.type, result.exact, result.symbol, result.builtin = .Value, destination, 0, 0, 0
				result.writable_indirect = false
				return result, .None
			}
		}
		if from_error == .None && to_error == .None &&
		   (from_class == .Integer || from_class == .Bool) &&
		   (to_class == .Integer || to_class == .Bool) {
			from, from_basic_error := retained_underlying_basic(data.artifact, operand.type)
			to, to_basic_error := retained_underlying_basic(data.artifact, destination)
			if from_basic_error != .None {return {}, from_basic_error}
			if to_basic_error != .None {return {}, to_basic_error}
			equal, equal_error := types_equal(data.artifact, operand.type, destination)
			if equal_error != .None {return {}, equal_error}
			if (from.typed != .Invalid || from.untyped == .Bool) && to.typed != .Invalid && !equal {
				result := operand
				result.mode, result.type, result.exact, result.symbol, result.builtin = .Value, destination, 0, 0, 0
				result.writable_indirect = false
				return result, .None
			}
		}
	}
	if operand.type != 0 && (operand.mode == .Constant || operand.mode == .Value || operand.mode == .Variable) {
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.typed != .Invalid {
			class, class_error := retained_value_class(data.artifact, operand.type)
			if class_error != .None && class_error != .Invalid_Kind {return {}, class_error}
			if class_error == .None && (class == .Bool || class == .Integer || class == .Float) {
				equal, equal_error := types_equal(data.artifact, operand.type, destination)
				if equal_error != .None {return {}, equal_error}
				if equal {
					if explicit {
						if .Cast in input.options.vet {return retained_expr_uncovered(input, report)}
						child, child_error := syntax.first_child(input.tree, 1)
						if child_error != .None {return {}, .Invalid_Value}
						for child != 0 {
							node, node_error := syntax.node(input.tree, child)
							if node_error != .None {return {}, .Invalid_Value}
							if node.kind == .File_Tag {return retained_expr_uncovered(input, report)}
							child, child_error = syntax.next_sibling(input.tree, child)
							if child_error != .None {return {}, .Invalid_Value}
						}
					}
					result := operand
					result.type, result.symbol, result.builtin = destination, 0, 0
					if result.mode != .Constant {
						result.mode, result.exact = .Value, 0
					}
					return result, .None
				}
			}
		}
	}
	return retained_cast_untyped_constant(input, report, operand, destination)
}

@(private="package")
retained_expr_cast :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	operator_id, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator_id == 0 {return {}, .Invalid_Value}
	operator, node_error := syntax.node(input.tree, operator_id)
	if node_error != .None || operator.kind != .Operator || u64(operator.tokens.end) != u64(operator.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator.tokens.start)
	if token_error != .None || token.span != operator.span {return {}, .Invalid_Value}
	if token.kind != .Kw_Cast && token.kind != .Kw_Transmute {return retained_expr_uncovered(input, report)}
	argument_id, argument_error := syntax.next_sibling(input.tree, operator_id)
	if argument_error != .None || argument_id == 0 {return {}, .Invalid_Value}
	argument, argument_node_error := syntax.node(input.tree, argument_id)
	if argument_node_error != .None || argument.kind != .Type_Argument {return {}, .Invalid_Value}
	type_id, type_child_error := syntax.first_child(input.tree, argument_id)
	if type_child_error != .None || type_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, type_id)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	value_id, value_error := syntax.next_sibling(input.tree, argument_id)
	if value_error != .None || value_id == 0 {return {}, .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, value_id)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	type_input := input
	type_input.node = type_id
	type_input.expected_type = 0
	destination, resolve_error := retained_resolve_type(type_input, report)
	if resolve_error != .None {return {}, resolve_error}
	value_input := input
	value_input.node = value_id
	value_input.expected_type = destination
	operand, check_error := check_retained_expression(value_input, report)
	if check_error != .None {return {}, check_error}
	nonconstant, proof_error := retained_operand_nonconstant(input, operand, value_id)
	if proof_error != .None {return {}, proof_error}
	operand.optional_exit_statement, operand.call_falls_through = false, false
	if operand.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if token.kind == .Kw_Transmute {
		if (operand.mode == .Value || operand.mode == .Variable) && operand.type != 0 {
			data := (^Retained_Checker_Data)(input.checker)
			basic, basic_error := retained_basic_info(data.artifact, operand.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
			if basic_error == .None && basic.untyped != .Invalid {return retained_expr_uncovered(input, report)}
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, operand.type, &path, 0) ||
			   !retained_type_proven(artifact, destination, &path, 0) {
				return retained_expr_uncovered(input, report)
			}
			tuple, tuple_error := retained_operand_is_tuple(data.artifact, operand)
			if tuple_error != .None {return {}, tuple_error}
			if tuple {return retained_expr_uncovered(input, report)}
			from_size, _, from_error := retained_type_extent(data.artifact, operand.type, input.description)
			if from_error == .Invalid_Kind || from_error == .Unresolved {return retained_expr_uncovered(input, report)}
			if from_error != .None {return {}, from_error}
			to_size, _, to_error := retained_type_extent(data.artifact, destination, input.description)
			if to_error == .Invalid_Kind || to_error == .Unresolved {return retained_expr_uncovered(input, report)}
			if to_error != .None {return {}, to_error}
			if from_size != to_size || .Cast in input.options.vet {return retained_expr_uncovered(input, report)}
			_, supported_policy, policy_error := retained_body_using_policy(input)
			if policy_error != .None {return {}, policy_error}
			if !supported_policy {return retained_expr_uncovered(input, report)}
			operand.mode, operand.type, operand.exact, operand.symbol, operand.builtin = .Value, destination, 0, 0, 0
			operand.provenance = {input.node, node.span}
			operand.nonconstant_origin = input.node if nonconstant else 0
			return operand, .None
		}
		if operand.mode != .Constant || operand.type == 0 {return retained_expr_uncovered(input, report)}
		data := (^Retained_Checker_Data)(input.checker)
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error == .None && basic.untyped != .Invalid {
			return retained_transmute_untyped_error(input, report, node, value_id)
		}
		if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if basic_error != .None {return {}, basic_error}
		same, same_error := types_equal(data.artifact, operand.type, destination)
		if same_error != .None {return {}, same_error}
		if !same {return retained_expr_uncovered(input, report)}
		operand.symbol, operand.builtin = 0, 0
		operand.provenance = {input.node, node.span}
		return operand, .None
	}
	result, cast_error := retained_cast_value(input, report, operand, destination, true)
	if cast_error != .None {return {}, cast_error}
	result.provenance = {input.node, node.span}
	result.nonconstant_origin = input.node if nonconstant && result.mode == .Value else 0
	return result, .None
}
