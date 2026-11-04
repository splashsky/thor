package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Lexical_Body :: distinct rawptr

@(private="package")
Retained_Lexical_Scope :: struct {
	scope: Scope_ID,
	node: syntax.Node_ID,
	bindings_proven: bool,
}

@(private="package")
Retained_Lexical_Procedure :: struct {
	owner: Symbol_ID,
	expression, body: syntax.Node_ID,
	signature: Type_ID,
	scope: Scope_ID,
	checked: bool,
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
retained_body_note_lexical_scope :: proc(input: Retained_Check_Input, scope: Scope_ID, node: syntax.Node_ID, preparing := false) -> Error {
	if input.lexical_body == nil {return .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if body.tree != input.tree || body.snapshot != input.snapshot {return .Invalid_Value}
	entry, entry_error := syntax.node(input.tree, node)
	if entry_error != .None {return .Invalid_Value}
	proven := true
	if preparing {
		proof_error: Error
		proven, proof_error = retained_body_when_preparation_safe(input, node, 0)
		if proof_error != .None {return proof_error}
		if node == body.body {
			artifact, artifact_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
			if artifact_error != .None {return artifact_error}
			for field in body.using_fields {
				if artifact.symbols[int(field.symbol) - 1].scope == body.procedure_scope {proven = false}
			}
		}
	} else if scope != body.procedure_scope && (entry.kind == .Block_Statement || entry.kind == .Case_Body) {
		bindings, proof_error := retained_body_lexical_items_proven(input, scope, node)
		if proof_error != .None {return proof_error}
		proven = bindings
	}
	for previous in body.scopes {
		if previous.scope == scope {return .Invalid_Scope}
	}
	if len(body.scopes) == max(int) {return .Too_Large}
	if reserve(&body.scopes, len(body.scopes) + 1) != nil {return .Allocation_Failed}
	append(&body.scopes, Retained_Lexical_Scope{scope, node, proven})
	return .None
}

@(private="package", require_results)
retained_body_finish_lexical_scope :: proc(input: Retained_Check_Input, scope: Scope_ID, node: syntax.Node_ID) -> Error {
	if input.lexical_body == nil {return .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	proven, error := retained_body_lexical_items_proven(input, scope, node)
	if error != .None {return error}
	for &entry in body.scopes {
		if entry.scope == scope && entry.node == node {
			entry.bindings_proven = proven
			return .None
		}
	}
	return .Invalid_Scope
}

@(private="package", require_results)
retained_body_signature_bindings_proven :: proc(input: Retained_Check_Input, data: ^Retained_Checker_Data, artifact: ^Artifact_Data, body: ^Retained_Lexical_Body_Data) -> bool {
	signature := artifact.types[int(body.signature) - 1]
	expected := 0
	for original, index in artifact.symbols {
		if original.scope != signature.params && original.scope != signature.results {continue}
		if original.kind != .Variable || original.type == 0 {return false}
		name := member_name(artifact, original)
		if name == "" || name == "_" {continue}
		for earlier in artifact.symbols[:index] {
			if (earlier.scope == signature.params || earlier.scope == signature.results) &&
			   member_name(artifact, earlier) == name {return false}
		}
		if original.scope == signature.params && body.polymorphic_scope != 0 {
			value_parameter, value_error := retained_generic_value_parameter(input, body.polymorphic_scope, Symbol_ID(index + 1))
			if value_error != .None {return false}
			if value_parameter {continue}
		}
		expected += 1
		matches := 0
		for binding, binding_index in artifact.symbols {
			if binding.scope != body.procedure_scope || member_name(artifact, binding) != name {continue}
			if binding.kind != .Variable || binding.type != original.type || binding.span != original.span {
				return false
			}
			mode := Addressing_Mode.Value if original.scope == signature.params else Addressing_Mode.Variable
			registered := false
			for lexical in data.lexical_operands {
				if lexical.symbol != Symbol_ID(binding_index + 1) {continue}
				if lexical.type != binding.type || lexical.mode != mode || registered {return false}
				registered = true
			}
			if !registered {return false}
			matches += 1
		}
		if matches != 1 {return false}
	}
	actual := 0
	for field in body.using_fields {
		if field.symbol == 0 || u64(field.symbol) > u64(len(artifact.symbols)) {return false}
		if artifact.symbols[int(field.symbol) - 1].scope == body.procedure_scope {expected += 1}
	}
	for symbol in artifact.symbols {
		if symbol.scope == body.procedure_scope {actual += 1}
	}
	return expected == actual
}

@(private="package", require_results)
retained_body_lexical_items_proven :: proc(input: Retained_Check_Input, scope: Scope_ID, block: syntax.Node_ID) -> (bool, Error) {
	tree := input.tree
	child, child_error := syntax.first_child(tree, block)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(tree, child)
		if node_error != .None {return false, .Invalid_Value}
		statement := child
		for node.kind == .Checking_Statement || node.kind == .Control_Directive_Statement {
			body := syntax.Node_ID(0)
			body_error := Error.None
			if node.kind == .Checking_Statement {
				_, body, body_error = retained_checking_statement_parts(tree, input.snapshot, statement)
			} else {
				scoped := false
				body, scoped, body_error = retained_control_directive_scoped(input, statement)
				if body_error == .None && !scoped {return false, .None}
			}
			if body_error == .Uncovered_Construct {return false, .None}
			if body_error != .None {return false, body_error}
			statement = body
			node, node_error = syntax.node(tree, statement)
			if node_error != .None {return false, .Invalid_Value}
		}
		#partial switch node.kind {
		case .Empty_Statement, .Block_Statement, .Expression_Statement, .Assignment_Statement,
		     .Return_Statement, .Branch_Statement, .Defer_Statement, .If_Statement,
		     .For_Statement, .Range_For_Statement, .Unroll_For_Statement, .Switch_Statement, .Type_Switch_Statement,
		     .Labeled_Statement, .Using_Statement:
		case .Local_Declaration:
			names, _, constant, known, local_error := retained_body_local_binding(tree, statement)
			if local_error != .None {return false, local_error}
			if !known {return false, .None}
			if constant {
				matched, match_error := retained_body_constants_registered(input, scope, statement, names)
				if match_error != .None || !matched {return false, match_error}
			}
		case .When_Statement:
			proven, when_error := retained_body_when_bindings_proven(input, scope, statement)
			if when_error != .None || !proven {return false, when_error}
		case:
			return false, .None
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}

@(private="package", require_results)
retained_body_lexical_bindings_proven :: proc(input: Retained_Check_Input) -> (bool, Error) {
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if body == nil || body.tree != input.tree || body.snapshot != input.snapshot {return false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if body.signature == 0 || body.signature != input.enclosing_procedure ||
	   u64(body.signature) > u64(len(artifact.types)) {return false, .None}
	signature := artifact.types[int(body.signature) - 1]
	if signature.kind != .Proc || !signature.retained_proc {return false, .None}
	if !retained_body_signature_bindings_proven(input, data, artifact, body) {return false, .None}
	for promoted in body.using_fields {
		if promoted.symbol == 0 || promoted.field == 0 || promoted.carrier == 0 ||
		   u64(promoted.symbol) > u64(len(artifact.symbols)) ||
		   u64(promoted.field) > u64(len(artifact.symbols)) ||
		   u64(promoted.carrier) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
		binding := artifact.symbols[int(promoted.symbol) - 1]
		field := artifact.symbols[int(promoted.field) - 1]
		carrier := artifact.symbols[int(promoted.carrier) - 1]
		if binding.kind != .Variable || field.kind != .Variable || carrier.kind != .Variable ||
		   binding.type != field.type || binding.span != field.span ||
		   member_name(artifact, binding) != member_name(artifact, field) {return false, .None}
		base, indirect, base_error := retained_field_base(artifact, carrier.type)
		if base_error != .None {return false, base_error}
		if artifact.types[int(base) - 1].kind != .Struct ||
		   artifact.types[int(base) - 1].members != field.scope {return false, .None}
		carrier_mode := Addressing_Mode.Invalid
		binding_mode := Addressing_Mode.Invalid
		for lexical in data.lexical_operands {
			if lexical.symbol == promoted.carrier {carrier_mode = lexical.mode}
			if lexical.symbol == promoted.symbol {binding_mode = lexical.mode}
		}
		if carrier_mode != .Value && carrier_mode != .Variable {return false, .None}
		expected_mode := carrier_mode
		if indirect {expected_mode = .Variable}
		if binding_mode != expected_mode {return false, .None}
	}
	if body.procedure_scope == 0 || u64(body.procedure_scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
	procedure := artifact.scopes[int(body.procedure_scope) - 1]
	if body.parent == nil {
		if procedure.kind != .Procedure {return false, .Invalid_Scope}
		if body.polymorphic_scope != 0 && procedure.parent != body.polymorphic_scope {return false, .None}
		if body.polymorphic_scope != 0 {
			proven, proof_error := retained_body_polymorphic_bindings_proven(input, body.polymorphic_scope)
			if proof_error != .None || !proven {return false, proof_error}
		}
	} else {
		if procedure.kind != .Nested || procedure.parent != body.parent_scope {return false, .None}
		expression, expression_error := syntax.node(input.tree, body.expression)
		if expression_error != .None || expression.kind != .Procedure_Expression ||
		   expression.parent != body.parent_node {return false, .None}
		parent := (^Retained_Lexical_Body_Data)(body.parent)
		parent_input := input
		parent_input.lexical_body = body.parent
		parent_input.scope, parent_input.node = body.parent_scope, body.parent_node
		parent_input.enclosing_procedure = parent.signature
		proven, parent_error := retained_body_lexical_bindings_proven(parent_input)
		if parent_error != .None || !proven {return false, parent_error}
	}
	for scope := input.scope; scope != 0; {
		if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		info := artifact.scopes[int(scope) - 1]
		if scope != body.procedure_scope && info.kind != .Block {return false, .None}
		found := false
		for lexical in body.scopes {
			if lexical.scope != scope {continue}
			if found || !lexical.bindings_proven {return false, .None}
			found = true
			contains := false
			for id := input.node; id != 0; {
				if id == lexical.node {contains = true; break}
				node, node_error := syntax.node(input.tree, id)
				if node_error != .None {return false, .Invalid_Value}
				if node.kind == .Procedure_Expression {break}
				id = node.parent
			}
			if !contains {return false, .None}
		}
		if !found {return false, .None}
		for edge in artifact.usings {
			if edge.scope == scope {return false, .None}
		}
		if scope == body.procedure_scope {break}
		scope = info.parent
		if scope == 0 {return false, .None}
	}
	for id := input.node; id != 0; {
		node, node_error := syntax.node(input.tree, id)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Procedure_Expression {return false, .None}
		if id == body.body {return true, .None}
		id = node.parent
	}
	return false, .None
}
