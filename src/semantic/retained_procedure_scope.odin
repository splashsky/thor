package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Procedure_Body_Scope :: struct {
	tree: syntax.Tree,
	snapshot: source.Snapshot,
	parent_scope: Scope_ID,
	owner: Symbol_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
	nested: bool,
}

@(private="package")
Retained_Nested_Procedure :: struct {
	body_scope: Scope_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
}

@(private="package")
retained_new_scopes_unbound :: proc(artifact: ^Artifact_Data, first, second: Scope_ID) -> bool {
	for symbol in artifact.symbols {
		if symbol.scope == first || (second != 0 && symbol.scope == second) {return false}
	}
	for edge in artifact.usings {
		if edge.scope == first || edge.target == first ||
		   (second != 0 && (edge.scope == second || edge.target == second)) {
			return false
		}
	}
	for type in artifact.types {
		if type.members == first || type.params == first || type.results == first ||
		   (second != 0 && (type.members == second || type.params == second || type.results == second)) {return false}
	}
	return true
}

@(private="package")
retained_enclosing_body_node :: proc(data: ^Retained_Checker_Data, input: Retained_Check_Input) -> (syntax.Node_ID, bool) {
	for entry in data.procedure_bodies {
		if entry.scope == input.scope && entry.owner == input.retention_owner &&
		   entry.tree == input.tree && entry.snapshot == input.snapshot &&
		   entry.signature == input.enclosing_procedure {return entry.body, true}
	}
	return 0, false
}

@(private="package", require_results)
retained_is_direct_procedure_body_child :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	if input.foreign_syntax {return false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	body, found := retained_enclosing_body_node(data, input)
	return found && node.parent == body, .None
}

@(private="package")
retained_scope_descends_from :: proc(artifact: ^Artifact_Data, scope, ancestor: Scope_ID) -> bool {
	current := scope
	for current != 0 {
		if current == ancestor {return true}
		if u64(current) > u64(len(artifact.scopes)) {return false}
		current = artifact.scopes[int(current) - 1].parent
	}
	return false
}

@(private="package")
retained_release_procedure_body_scope :: proc(checker: Retained_Checker, body_scope: Scope_ID) {
	if checker == nil {return}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None || body_scope == 0 || u64(body_scope) > u64(len(artifact.scopes)) {return}
	found := false
	for entry in data.procedure_bodies {
		if entry.scope == body_scope && !entry.nested {found = true; break}
	}
	if !found {return}
	for i := 0; i < len(data.nested_procedures); {
		if !retained_scope_descends_from(artifact, data.nested_procedures[i].body_scope, body_scope) {
			i += 1
			continue
		}
		copy(data.nested_procedures[i:], data.nested_procedures[i+1:])
		data.nested_procedures[len(data.nested_procedures) - 1] = {}
		pop(&data.nested_procedures)
	}
	for i := 0; i < len(data.procedure_bodies); {
		if !retained_scope_descends_from(artifact, data.procedure_bodies[i].scope, body_scope) {
			i += 1
			continue
		}
		copy(data.procedure_bodies[i:], data.procedure_bodies[i+1:])
		data.procedure_bodies[len(data.procedure_bodies) - 1] = {}
		pop(&data.procedure_bodies)
	}
}

@(private="package", require_results)
retained_register_procedure_body_scope :: proc(input: Retained_Check_Input, body_scope: Scope_ID, report: ^Uncovered_Report) -> (Type_ID, syntax.Node_ID, Error) {
	_, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, 0, artifact_error}
	for entry in data.procedure_bodies {
		if entry.scope != body_scope {continue}
		if !entry.nested && entry.tree == input.tree && entry.snapshot == input.snapshot &&
		   entry.parent_scope == input.scope && entry.owner == input.retention_owner &&
		   entry.expression == input.node && input.enclosing_procedure == 0 && !input.foreign_syntax {
			procedure, procedure_error := retained_procedure_for_owner(data.artifact, input.retention_owner)
			if procedure_error != .None && procedure_error != .Unresolved {return 0, 0, procedure_error}
			if procedure_error == .None {
				info, info_error := retained_procedure_info(data.artifact, procedure)
				if info_error != .None {return 0, 0, info_error}
				if info.signature != entry.signature || info.body != entry.body {
					return 0, 0, retained_uncovered_node(input, report)
				}
			}
			return entry.signature, entry.body, .None
		}
		return 0, 0, retained_uncovered_node(input, report)
	}
	if body_scope == 0 || u64(body_scope) > u64(len(artifact.scopes)) {return 0, 0, .Invalid_Scope}
	body := artifact.scopes[int(body_scope) - 1]
	if body.kind != .Block || body.parent == 0 || u64(body.parent) > u64(len(artifact.scopes)) {
		return 0, 0, retained_uncovered_node(input, report)
	}
	procedure := artifact.scopes[int(body.parent) - 1]
	if procedure.kind != .Procedure || procedure.parent != input.scope ||
	   int(body_scope) != len(artifact.scopes) || int(body.parent) != len(artifact.scopes) - 1 {
		return 0, 0, retained_uncovered_node(input, report)
	}
	if !retained_new_scopes_unbound(artifact, body_scope, body.parent) {
		return 0, 0, retained_uncovered_node(input, report)
	}
	if data.procedure_bodies == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Body_Scope, 0, 0, data.allocator)
		if allocation_error != nil {return 0, 0, .Allocation_Failed}
		data.procedure_bodies = entries
	}
	if len(data.procedure_bodies) == max(int) {return 0, 0, .Too_Large}
	if reserve(&data.procedure_bodies, len(data.procedure_bodies) + 1) != nil {return 0, 0, .Allocation_Failed}
	signature, body_node, signature_error := retained_prepare_procedure_signature(input, report)
	if signature_error != .None {return 0, 0, signature_error}
	procedure_handle, handle_error := retained_procedure_for_owner(data.artifact, input.retention_owner)
	if handle_error != .None && handle_error != .Unresolved {return 0, 0, handle_error}
	if handle_error == .None {
		procedure_handle, handle_error = retained_prepare_procedure_handle(input, report)
		if handle_error != .None {return 0, 0, handle_error}
		info, info_error := retained_procedure_info(data.artifact, procedure_handle)
		if info_error != .None {return 0, 0, info_error}
		signature, body_node = info.signature, info.body
	}
	append(&data.procedure_bodies, Retained_Procedure_Body_Scope{
		input.tree, input.snapshot, input.scope, input.retention_owner, input.node, body_node, signature, body_scope, false,
	})
	return signature, body_node, .None
}

@(private="package", require_results)
retained_register_nested_procedure_body_scope :: proc(input: Retained_Check_Input, body_scope: Scope_ID, report: ^Uncovered_Report) -> (Type_ID, syntax.Node_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, error}
	if node.kind != .Procedure_Expression || input.foreign_syntax {
		return 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, 0, artifact_error}
	_, parent_found := retained_enclosing_body_node(data, input)
	if !parent_found {return 0, 0, retained_uncovered_node(input, report)}
	nested: Retained_Nested_Procedure
	found := false
	for entry in data.nested_procedures {
		if entry.body_scope == input.scope && entry.expression == input.node {
			nested, found = entry, true
			break
		}
	}
	if !found {return 0, 0, retained_uncovered_node(input, report)}
	for entry in data.procedure_bodies {
		if entry.scope == body_scope {
			if entry.nested && entry.tree == input.tree && entry.snapshot == input.snapshot &&
			   entry.parent_scope == input.scope && entry.owner == input.retention_owner &&
			   entry.expression == input.node && entry.signature == nested.signature &&
			   entry.body == nested.body {
				return entry.signature, entry.body, .None
			}
			return 0, 0, retained_uncovered_node(input, report)
		}
		if entry.nested && entry.tree == input.tree && entry.snapshot == input.snapshot &&
		   entry.parent_scope == input.scope && entry.owner == input.retention_owner &&
		   entry.expression == input.node {
			return 0, 0, retained_uncovered_node(input, report)
		}
	}
	if body_scope == 0 || u64(body_scope) > u64(len(artifact.scopes)) {return 0, 0, .Invalid_Scope}
	body := artifact.scopes[int(body_scope) - 1]
	if body.kind != .Block || body.parent != nested.scope || int(body_scope) != len(artifact.scopes) {
		return 0, 0, retained_uncovered_node(input, report)
	}
	if !retained_new_scopes_unbound(artifact, body_scope, 0) {
		return 0, 0, retained_uncovered_node(input, report)
	}
	if len(data.procedure_bodies) == max(int) {return 0, 0, .Too_Large}
	if reserve(&data.procedure_bodies, len(data.procedure_bodies) + 1) != nil {return 0, 0, .Allocation_Failed}
	append(&data.procedure_bodies, Retained_Procedure_Body_Scope{
		input.tree, input.snapshot, input.scope, input.retention_owner, input.node, nested.body, nested.signature, body_scope, true,
	})
	return nested.signature, nested.body, .None
}

@(private="package", require_results)
retained_prepare_nested_procedure :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Type_ID, syntax.Node_ID, Scope_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, 0, 0, error}
	if node.kind != .Procedure_Expression || input.foreign_syntax {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	_, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, 0, 0, artifact_error}
	enclosing_body, found := retained_enclosing_body_node(data, input)
	if !found {return 0, 0, 0, retained_uncovered_node(input, report)}
	list, list_error := syntax.node(input.tree, node.parent)
	if list_error != .None {return 0, 0, 0, .Invalid_Value}
	if list.kind != .Expression_List {return 0, 0, 0, retained_uncovered_node(input, report)}
	declaration, declaration_error := syntax.node(input.tree, list.parent)
	if declaration_error != .None {return 0, 0, 0, .Invalid_Value}
	if declaration.kind != .Local_Declaration || declaration.parent != enclosing_body {
		return 0, 0, 0, retained_uncovered_node(input, report)
	}
	for entry in data.nested_procedures {
		if entry.body_scope == input.scope && entry.expression == input.node {
			return entry.signature, entry.body, entry.scope, .None
		}
	}
	if data.nested_procedures == nil {
		entries, allocation_error := make([dynamic]Retained_Nested_Procedure, 0, 0, data.allocator)
		if allocation_error != nil {return 0, 0, 0, .Allocation_Failed}
		data.nested_procedures = entries
	}
	if len(data.nested_procedures) == max(int) {return 0, 0, 0, .Too_Large}
	if reserve(&data.nested_procedures, len(data.nested_procedures) + 1) != nil {return 0, 0, 0, .Allocation_Failed}
	signature, body, signature_error := retained_prepare_procedure_literal_signature(input, report)
	if signature_error != .None {return 0, 0, 0, signature_error}
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Nested)
	if scope_error != .None {return 0, 0, 0, scope_error}
	append(&data.nested_procedures, Retained_Nested_Procedure{input.scope, input.node, body, signature, scope})
	return signature, body, scope, .None
}
