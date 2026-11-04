package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_reflection_runtime_type :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Type_ID, Error) {
	symbol, symbol_error := retained_runtime_entity(input, .Type_Info)
	if symbol_error != .None {return 0, symbol_error}
	runtime := input
	runtime.scope = input.runtime_scope
	runtime.lexical_body = nil
	selected, lookup_error := retained_lookup_checked(runtime, RETAINED_RUNTIME_NAMES[.Type_Info], report)
	if lookup_error != .None {return 0, lookup_error}
	if selected != symbol {return 0, .Unresolved}
	type, type_error := retained_runtime_type(input, .Type_Info)
	if type_error != .Unresolved {return type, type_error}
	resolved, resolve_error := retained_resolve_entity(runtime, symbol, report)
	if resolve_error != .None {return 0, resolve_error}
	if resolved.mode != .Type || resolved.type == 0 {return 0, .Unresolved}
	type, type_error = retained_runtime_type(input, .Type_Info)
	if type_error != .None {return 0, type_error}
	if type != resolved.type {return 0, .Invalid_Value}
	return type, .None
}

@(private="package")
retained_reflection_argument_error :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, argument: syntax.Node_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	argument_node, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, .Invalid_Value}
	message := "Expected a type or typeid for 'type_info_of'"
	if id == Builtin_ID(Builtin_Kind.Typeid_Of) {message = "Expected a type for 'typeid_of'"}
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = argument_node.span, message = message}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_reflection :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, argument: syntax.Node_ID) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if input.runtime_scope != 0 && (u64(input.runtime_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(input.runtime_scope) - 1].kind != .Package) {
		return {}, .Invalid_Scope
	}
	scope := input.scope
	enclosing_package: Scope_ID
	procedure_scope := false
	for _ in 0..<len(artifact.scopes) {
		if scope == 0 {break}
		if u64(scope) > u64(len(artifact.scopes)) {return {}, .Invalid_Scope}
		current := artifact.scopes[int(scope) - 1]
		if current.kind == .Package {enclosing_package = scope; break}
		if current.kind == .Universe {break}
		if current.kind == .Procedure {procedure_scope = true}
		scope = current.parent
	}
	if enclosing_package == 0 || !procedure_scope &&
	   (input.runtime_scope == 0 || enclosing_package == input.runtime_scope) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if input.options.no_rtti {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		message := "'type_info_of' has been disallowed"
		if id == Builtin_ID(Builtin_Kind.Typeid_Of) {message = "'typeid_of' has been disallowed"}
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = message}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if input.runtime_scope == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	runtime_type, runtime_error := retained_reflection_runtime_type(input, report)
	if runtime_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
	if runtime_error != .None {return {}, runtime_error}
	operand, operand_error := retained_builtin_expression_or_type(input, report, argument)
	if operand_error != .None {return {}, operand_error}
	if operand.mode == .Invalid {
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
	default_type, default_error := retained_default_type(data.artifact, operand.type)
	if default_error != .None {return {}, default_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, default_type, &path, 0) {
		basic, basic_error := retained_basic_info(data.artifact, default_type)
		if basic_error == .None && basic.untyped == .Nil && operand.mode == .Value {
			return retained_reflection_argument_error(input, id, report, node, argument)
		}
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		return {}, retained_uncovered_builtin(input, id, report)
	}
	value := false
	#partial switch operand.mode {
	case .Value, .Variable, .Context, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		value = true
	case .Type:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	info_pointer: Type_ID
	if id == Builtin_ID(Builtin_Kind.Type_Info_Of) {
		pointer, pointer_error := artifact_pointer(data.artifact, runtime_type)
		if pointer_error != .None {return {}, pointer_error}
		info_pointer = pointer
	}
	if input.retention_owner != 0 {
		dependency_error := artifact_record_retention_dependency(data.artifact, {
			owner = input.retention_owner, type = default_type, reason = .Type_Info, span = node.span,
		})
		if dependency_error != .None {return {}, dependency_error}
		if info_pointer != 0 {
			dependency_error = artifact_record_retention_dependency(data.artifact, {
				owner = input.retention_owner, type = info_pointer, reason = .Type_Info, span = node.span,
			})
			if dependency_error != .None {return {}, dependency_error}
		}
	}
	accept := operand.mode == .Type
	if id == Builtin_ID(Builtin_Kind.Type_Info_Of) && value {
		base, base_error := retained_underlying_type(data.artifact, default_type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		accept = retained_legacy_basic(info) == .Typeid
		if accept && input.retention_owner != 0 {
			helper_error := retained_builtin_runtime_support(input, id, report, node, .Type_Info_Of)
			if helper_error != .None {return {}, helper_error}
		}
	}
	if !accept {
		return retained_reflection_argument_error(input, id, report, node, argument)
	}
	result_type: Type_ID
	result_error: Error
	if id == Builtin_ID(Builtin_Kind.Type_Info_Of) {
		result_type = info_pointer
	} else {
		result_type, result_error = retained_typed_basic(data.artifact, .Typeid)
	}
	if result_error != .None {return {}, result_error}
	return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
