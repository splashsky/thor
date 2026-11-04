package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Procedure_Body_Scope :: struct {
	tree: syntax.Tree,
	snapshot: source.Snapshot,
	file_scope: Scope_ID,
	owner: Symbol_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
}

@(private="package")
Retained_Nested_Procedure :: struct {
	body_scope: Scope_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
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
		if entry.tree == input.tree && entry.snapshot == input.snapshot &&
		   entry.file_scope == input.scope && entry.owner == input.retention_owner &&
		   entry.expression == input.node && input.enclosing_procedure == 0 && !input.foreign_syntax {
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
	for symbol in artifact.symbols {
		if symbol.scope == body_scope || symbol.scope == body.parent {
			return 0, 0, retained_uncovered_node(input, report)
		}
	}
	for edge in artifact.usings {
		if edge.scope == body_scope || edge.scope == body.parent ||
		   edge.target == body_scope || edge.target == body.parent {
			return 0, 0, retained_uncovered_node(input, report)
		}
	}
	for type in artifact.types {
		if type.members == body_scope || type.members == body.parent ||
		   type.params == body_scope || type.params == body.parent ||
		   type.results == body_scope || type.results == body.parent {
			return 0, 0, retained_uncovered_node(input, report)
		}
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
	append(&data.procedure_bodies, Retained_Procedure_Body_Scope{
		input.tree, input.snapshot, input.scope, input.retention_owner, input.node, body_node, signature, body_scope,
	})
	return signature, body_node, .None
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
	enclosing: Retained_Procedure_Body_Scope
	found := false
	for entry in data.procedure_bodies {
		if entry.scope == input.scope && entry.owner == input.retention_owner &&
		   entry.tree == input.tree && entry.snapshot == input.snapshot &&
		   entry.signature == input.enclosing_procedure {
			enclosing, found = entry, true
			break
		}
	}
	if !found {return 0, 0, 0, retained_uncovered_node(input, report)}
	list, list_error := syntax.node(input.tree, node.parent)
	if list_error != .None {return 0, 0, 0, .Invalid_Value}
	if list.kind != .Expression_List {return 0, 0, 0, retained_uncovered_node(input, report)}
	declaration, declaration_error := syntax.node(input.tree, list.parent)
	if declaration_error != .None {return 0, 0, 0, .Invalid_Value}
	if declaration.kind != .Local_Declaration || declaration.parent != enclosing.body {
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
