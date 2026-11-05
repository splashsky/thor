package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Procedure_ID :: distinct u32

@(private="package")
Retained_Procedure_Info :: struct {
	owner: Symbol_ID,
	declaring_scope: Scope_ID,
	parent: Retained_Procedure_ID,
	procedure_scope: Scope_ID,
	file: source.File_ID,
	declaration, expression, body: syntax.Node_ID,
	signature: Type_ID,
}

@(private="package", require_results)
retained_prepare_procedure_handle :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Procedure_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	if node.kind != .Procedure_Expression || input.retention_owner == 0 {
		return 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	entry: Retained_Declaration
	found := false
	for candidate in data.declarations {
		if candidate.collected.symbol != input.retention_owner {continue}
		if found {return 0, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.file_scope != input.scope || entry.declaring_scope != input.scope {
		return 0, retained_uncovered_node(input, report)
	}
	type_node := syntax.Node_ID(0)
	expression, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
	if value_error != .None {return 0, value_error}
	expression, _, value_error = retained_procedure_value(input, expression, report)
	if value_error != .None {return 0, value_error}
	if type_node != 0 || expression != input.node {return 0, retained_uncovered_node(input, report)}
	declaration := input
	declaration.node = entry.collected.declaration
	signature, body, signature_error := retained_prepare_scope_independent_procedure(declaration, report)
	if signature_error != .None {return 0, signature_error}
	info := Retained_Procedure_Info{
		owner = input.retention_owner,
		declaring_scope = input.scope,
		file = entry.collected.file,
		declaration = entry.collected.declaration,
		expression = expression,
		body = body,
		signature = signature,
	}
	if info_error := retained_procedure_validate(artifact, info); info_error != .None {
		if info_error == .Invalid_Value {return 0, retained_uncovered_node(input, report)}
		return 0, info_error
	}
	for previous, index in artifact.retained_procedures {
		if previous.owner != info.owner {continue}
		if previous.declaring_scope != info.declaring_scope || previous.file != info.file ||
		   previous.declaration != info.declaration || previous.expression != info.expression ||
		   previous.body != info.body {
			return 0, retained_uncovered_node(input, report)
		}
		equal, equal_error := types_equal(data.artifact, previous.signature, info.signature)
		if equal_error != .None {return 0, equal_error}
		if !equal {return 0, retained_uncovered_node(input, report)}
		if info_error := retained_procedure_validate(artifact, previous); info_error != .None {return 0, info_error}
		return Retained_Procedure_ID(index + 1), .None
	}
	if u64(len(artifact.retained_procedures)) >= u64(max(u32)) {return 0, .Too_Large}
	if artifact.retained_procedures == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Info, 0, 0, artifact.allocator)
		if allocation_error != nil {return 0, .Allocation_Failed}
		artifact.retained_procedures = entries
	}
	if reserve(&artifact.retained_procedures, len(artifact.retained_procedures) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&artifact.retained_procedures, info)
	return Retained_Procedure_ID(len(artifact.retained_procedures)), .None
}

@(private="package", require_results)
retained_prepare_nested_procedure_handle :: proc(input: Retained_Check_Input, parent: Retained_Procedure_ID, owner: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Procedure_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	if node.kind != .Procedure_Expression || owner == 0 {return 0, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	parent_info, parent_error := retained_procedure_info(data.artifact, parent)
	if parent_error != .None {return 0, parent_error}
	body, found := retained_enclosing_body_node(data, input)
	if !found || body != parent_info.body || input.enclosing_procedure != parent_info.signature ||
	   node.span.file != parent_info.file || input.foreign_syntax {
		return 0, retained_uncovered_node(input, report)
	}
	root := parent_info
	for root.parent != 0 {
		root, parent_error = retained_procedure_info(data.artifact, root.parent)
		if parent_error != .None {return 0, parent_error}
	}
	if root.owner != input.retention_owner {return 0, retained_uncovered_node(input, report)}
	entry: Retained_Declaration
	found = false
	for candidate in data.declarations {
		if candidate.collected.symbol != owner {continue}
		if found {return 0, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.file_scope != root.declaring_scope || entry.declaring_scope != input.scope ||
	   entry.enclosing_procedure != parent_info.signature || entry.collected.file != parent_info.file {
		return 0, retained_uncovered_node(input, report)
	}
	type_node := syntax.Node_ID(0)
	expression, value_error := retained_declaration_value_node(input, entry.collected, &type_node, report)
	if value_error != .None {return 0, value_error}
	if type_node != 0 || expression != input.node {return 0, retained_uncovered_node(input, report)}
	symbol := artifact.symbols[int(owner) - 1]
	view, view_error := source.view(input.snapshot)
	name, name_error := symbol_name(data.artifact, owner)
	if view_error != .None || name_error != .None || symbol.span.end < symbol.span.start ||
	   symbol.span.end > u64(len(view.text)) {return 0, .Invalid_Value}
	if is_blank(name) || name != view.text[int(symbol.span.start):int(symbol.span.end)] {
		return 0, retained_uncovered_node(input, report)
	}
	signature, nested_body, scope, signature_error := retained_prepare_nested_procedure(input, report)
	if signature_error != .None {return 0, signature_error}
	info := Retained_Procedure_Info{
		owner = owner, declaring_scope = input.scope, parent = parent, procedure_scope = scope,
		file = entry.collected.file, declaration = entry.collected.declaration,
		expression = expression, body = nested_body, signature = signature,
	}
	if info_error := retained_procedure_validate(artifact, info); info_error != .None {
		if info_error == .Invalid_Value {return 0, retained_uncovered_node(input, report)}
		return 0, info_error
	}
	for previous, index in artifact.retained_procedures {
		if previous.owner != owner {continue}
		if previous != info {return 0, retained_uncovered_node(input, report)}
		return Retained_Procedure_ID(index + 1), .None
	}
	if u64(len(artifact.retained_procedures)) >= u64(max(u32)) {return 0, .Too_Large}
	if reserve(&artifact.retained_procedures, len(artifact.retained_procedures) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&artifact.retained_procedures, info)
	return Retained_Procedure_ID(len(artifact.retained_procedures)), .None
}

@(private="package", require_results)
retained_procedure_validate :: proc(data: ^Artifact_Data, info: Retained_Procedure_Info) -> Error {
	if info.owner == 0 || u64(info.owner) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if info.declaring_scope == 0 || u64(info.declaring_scope) > u64(len(data.scopes)) {return .Invalid_Scope}
	scope := data.scopes[int(info.declaring_scope) - 1]
	symbol := data.symbols[int(info.owner) - 1]
	if info.file == 0 || symbol.span.file != info.file || info.declaration == 0 ||
	   info.expression == 0 || info.body == 0 {
		return .Invalid_Value
	}
	if info.parent == 0 {
		if scope.kind != .File || scope.parent == 0 || u64(scope.parent) > u64(len(data.scopes)) ||
		   data.scopes[int(scope.parent) - 1].kind != .Package || symbol.kind != .Procedure ||
		   (symbol.scope != info.declaring_scope && symbol.scope != scope.parent) || info.procedure_scope != 0 {
			return .Invalid_Value
		}
	} else {
		if u64(info.parent) > u64(len(data.retained_procedures)) || info.procedure_scope == 0 ||
		   u64(info.procedure_scope) > u64(len(data.scopes)) ||
		   data.scopes[int(info.procedure_scope) - 1].kind != .Nested ||
		   data.scopes[int(info.procedure_scope) - 1].parent != info.declaring_scope ||
		   scope.kind != .Block || (symbol.kind != .Constant && symbol.kind != .Procedure) ||
		   symbol.scope != info.declaring_scope {
			return .Invalid_Value
		}
		parent := data.retained_procedures[int(info.parent) - 1]
		if parent.file != info.file || !retained_scope_descends_from(data, info.declaring_scope, parent.declaring_scope) {
			return .Invalid_Value
		}
		if parent.parent != 0 && scope.parent != parent.procedure_scope {return .Invalid_Value}
	}
	if info.signature == 0 || u64(info.signature) > u64(len(data.types)) {return .Invalid_Type}
	signature := data.types[int(info.signature) - 1]
	if signature.kind != .Proc || !signature.retained_proc {return .Invalid_Type}
	if signature.params == 0 || signature.results == 0 || signature.params == signature.results ||
	   u64(signature.params) > u64(len(data.scopes)) || u64(signature.results) > u64(len(data.scopes)) ||
	   data.scopes[int(signature.params) - 1].kind != .Block ||
	   data.scopes[int(signature.results) - 1].kind != .Block ||
	   signature.elem_a != 0 || signature.retained_proc_variadic ||
	   signature.retained_proc_c_vararg || signature.retained_proc_diverging || signature.retained_proc_optional {
		return .Invalid_Value
	}
	convention, convention_ok := conv_canonical(data, signature.conv_off, signature.conv_len)
	if !convention_ok {return .Invalid_Value}
	switch convention {
	case "", "contextless", "cdecl", "stdcall", "fastcall", "none", "naked", "win64", "sysv", "preserve/none", "preserve/most", "preserve/all":
	case: return .Invalid_Value
	}
	for parameter in data.symbols {
		if parameter.scope == signature.params || parameter.scope == signature.results {return .Invalid_Value}
	}
	if symbol.type != 0 {
		equal, error := types_equal(Artifact(data), symbol.type, info.signature)
		if error != .None {return error}
		if !equal {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_procedure_info :: proc(artifact: Artifact, procedure: Retained_Procedure_ID) -> (Retained_Procedure_Info, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if procedure == 0 || u64(procedure) > u64(len(data.retained_procedures)) {return {}, .Invalid_Value}
	info := data.retained_procedures[int(procedure) - 1]
	current := procedure
	for current != 0 {
		entry := data.retained_procedures[int(current) - 1]
		if validation_error := retained_procedure_validate(data, entry); validation_error != .None {
			return {}, validation_error
		}
		if entry.parent >= current {return {}, .Invalid_Value}
		current = entry.parent
	}
	return info, .None
}

@(private="package", require_results)
retained_procedure_for_owner :: proc(artifact: Artifact, owner: Symbol_ID) -> (Retained_Procedure_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	if owner == 0 || u64(owner) > u64(len(data.symbols)) {return 0, .Invalid_Symbol}
	for info, index in data.retained_procedures {
		if info.owner != owner {continue}
		procedure := Retained_Procedure_ID(index + 1)
		if _, validation_error := retained_procedure_info(artifact, procedure); validation_error != .None {return 0, validation_error}
		return procedure, .None
	}
	return 0, .Unresolved
}

@(private="package", require_results)
validate_retained_procedures :: proc(data: ^Artifact_Data) -> Error {
	for info, index in data.retained_procedures {
		if error := retained_procedure_validate(data, info); error != .None {return error}
		if info.parent >= Retained_Procedure_ID(index + 1) {return .Invalid_Value}
		for previous in data.retained_procedures[:index] {
			if previous.owner == info.owner {return .Invalid_Value}
		}
	}
	return .None
}
