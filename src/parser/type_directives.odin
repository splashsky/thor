package parser

import "../source"
import "../lexer"
import "../syntax"

@(private="package")
Type_Directive_Kind :: enum {Unknown, Type, Simd, Soa, Row_Major, Column_Major, Sparse}

@(private="package")
Type_Directive_Frame :: struct {
	kind: Type_Directive_Kind,
	hash, name: int,
}

@(private="package", require_results)
type_directive_kind :: proc "contextless" (name: string) -> Type_Directive_Kind {
	switch name {
	case "type": return .Type
	case "simd": return .Simd
	case "soa": return .Soa
	case "row_major": return .Row_Major
	case "column_major": return .Column_Major
	case "sparse": return .Sparse
	}
	return .Unknown
}

@(private="package", require_results)
type_directive_value :: proc "contextless" (data: ^Expression_Data, node: int) -> int {
	hash := data.nodes[node - 1].first
	if hash == 0 {return 0}
	name := data.nodes[hash - 1].next
	return data.nodes[name - 1].next if name != 0 else 0
}

@(private="package", require_results)
type_directive_shape :: proc "contextless" (data: ^Expression_Data, value: int) -> syntax.Kind {
	current := value
	for current != 0 {
		kind := data.nodes[current - 1].node.kind
		if kind == .Parenthesized_Expression {current = data.nodes[current - 1].first} else if kind == .Type_Directive {
			current = type_directive_value(data, current)
		} else {return kind}
	}
	return .Invalid
}

@(private="package", require_results)
expression_type_directive_operand :: proc(data: ^Expression_Data, frame: ^Expression_Frame, kind: lexer.Kind, snapshot: source.Snapshot) -> bool {
	if kind != .Hash || data.position + 1 >= data.end || data.tokens[data.position + 1].kind != .Identifier {return false}
	view, _ := source.view(snapshot)
	span := data.tokens[data.position + 1].span
	d := &frame.type_directive
	d.kind = type_directive_kind(view.text[int(span.start):int(span.end)])
	if d.kind == .Unknown {return false}
	d.hash = expression_node(data, .Operator, data.position, data.position + 1)
	d.name = expression_node(data, .Name, data.position + 1, data.position + 2)
	data.position += 2
	if frame.allow_newlines {for data.position < data.end && data.tokens[data.position].synthetic {data.position += 1}}
	frame.phase = .Type_Directive_Value
	type_push(data, false, stop_hash = frame.stop_hash)
	return true
}

@(private="package", require_results)
expression_type_directive_phase :: proc(data: ^Expression_Data, frame: ^Expression_Frame) -> bool {
	if frame.phase != .Type_Directive_Value {return false}
	d := &frame.type_directive
	value := data.returned
	if value != 0 && d.kind != .Type {
		shape := type_directive_shape(data, value)
		array := shape == .Array_Type || shape == .Slice_Type
		valid := false
		message, help: string
		switch d.kind {
		case .Simd:
			valid = array
			message, help = "The '#simd' directive needs array syntax.", "Write an array type after '#simd'."
		case .Sparse:
			valid = array
			message, help = "The '#sparse' directive needs array syntax.", "Write an enumerated array type after '#sparse'."
		case .Soa:
			valid = array || shape == .Dynamic_Array_Type || shape == .Fixed_Dynamic_Array_Type || shape == .Pointer_Type
			message, help = "The '#soa' directive needs array or pointer syntax.", "Write an array or pointer type after '#soa'."
		case .Row_Major, .Column_Major:
			valid = shape == .Matrix_Type
			message, help = "The matrix-order directive needs matrix syntax.", "Write a matrix type after the directive."
		case .Unknown, .Type:
		}
		if !valid {expression_message(data, "PAR120", message, help, int(data.nodes[value - 1].node.tokens.start))}
	}
	children := [?]int{d.hash, d.name, value}
	frame.left = expression_node(data, .Helper_Type if d.kind == .Type else .Type_Directive, frame.start, data.position, children[:])
	frame.phase = .Tail
	frame.postfix = true
	return true
}
