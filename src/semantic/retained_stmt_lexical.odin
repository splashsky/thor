package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Lexical_Body :: distinct rawptr

@(private="package")
Retained_Lexical_Scope :: struct {
	scope: Scope_ID,
	node: syntax.Node_ID,
	context_availability: Retained_Context_Availability,
}

@(private="package")
Retained_Lexical_Procedure :: struct {
	owner: Symbol_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
	input: Retained_Check_Input,
	checked, requires_clean: bool,
}

@(private="package")
Retained_Lexical_Label :: struct {
	symbol: Symbol_ID,
	target: syntax.Node_ID,
}

@(private="package")
Retained_Lexical_Using_Field :: struct {
	symbol, field, carrier: Symbol_ID,
}

@(private="package")
Retained_Lexical_Body_Data :: struct {
	tree: syntax.Tree,
	snapshot: source.Snapshot,
	body: syntax.Node_ID,
	procedure_scope: Scope_ID,
	polymorphic_scope: Scope_ID,
	signature: Type_ID,
	name_owner: Symbol_ID,
	base_checking_policy: Retained_Checking_Policy,
	unroll_node: syntax.Node_ID,
	unroll_depth: int,
	parent: Retained_Lexical_Body,
	parent_scope: Scope_ID,
	parent_node, expression: syntax.Node_ID,
	scopes: [dynamic]Retained_Lexical_Scope,
	procedures: [dynamic]Retained_Lexical_Procedure,
	labels: [dynamic]Retained_Lexical_Label,
	whens: [dynamic]Retained_Control_Flow_Selection,
	using_fields: [dynamic]Retained_Lexical_Using_Field,
}

@(private="package", require_results)
retained_body_note_lexical_scope :: proc(input: Retained_Check_Input, scope: Scope_ID, node: syntax.Node_ID) -> Error {
	if input.lexical_body == nil {return .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if body.tree != input.tree || body.snapshot != input.snapshot {return .Invalid_Value}
	_, node_error := syntax.node(input.tree, node)
	if node_error != .None {return .Invalid_Value}
	for previous in body.scopes {
		if previous.scope == scope {return .Invalid_Scope}
	}
	if len(body.scopes) == max(int) {return .Too_Large}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
	parent := artifact.scopes[int(scope) - 1].parent
	availability := input.context_availability
	for previous in body.scopes {
		if previous.scope == parent {availability = previous.context_availability; break}
	}
	if reserve(&body.scopes, len(body.scopes) + 1) != nil {return .Allocation_Failed}
	append(&body.scopes, Retained_Lexical_Scope{scope, node, availability})
	return .None
}

@(private="package", require_results)
retained_body_context :: proc(input: Retained_Check_Input) -> Retained_Context_Availability {
	if input.lexical_body == nil || input.signature_scope != 0 {return input.context_availability}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for scope in body.scopes {
		if scope.scope == input.scope {return scope.context_availability}
	}
	return .Unknown
}

@(private="package", require_results)
retained_body_define_context :: proc(input: Retained_Check_Input) -> bool {
	if input.lexical_body == nil {return false}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for &scope in body.scopes {
		if scope.scope == input.scope {
			scope.context_availability = .Available
			return true
		}
	}
	return false
}
