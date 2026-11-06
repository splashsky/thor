package semantic

import "../diagnostic"
import "../syntax"

@(private="package", require_results)
retained_decl_integer_overflow :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID, report: ^Uncovered_Report, preserve_expression := false) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
	if source_error != .None {return {}, source_error}
	if source_basic.untyped != .Integer && source_basic.untyped != .Rune {
		return {}, retained_uncovered_node(input, report)
	}
	target_basic, target_error := retained_basic_info(data.artifact, destination)
	if target_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
	if target_error != .None {return {}, target_error}
	exact_type, exact_error := retained_exact_destination(input.description, target_basic.typed)
	if exact_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
	if exact_error != .None {return {}, exact_error}
	if exact_type.kind != .Int && exact_type.kind != .Uint && exact_type.kind != .Rune {
		return {}, retained_uncovered_node(input, report)
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Integer {return {}, retained_uncovered_node(input, report)}
	type_name, source_name := retained_basic_spelling(target_basic), retained_basic_spelling(source_basic)
	if type_name == "" || source_name == "" {return {}, retained_uncovered_node(input, report)}

	current := input.node
	node, node_error := syntax.node(input.tree, current)
	if node_error != .None {return {}, .Invalid_Value}
	for !preserve_expression && node.kind == .Parenthesized_Expression {
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		current = child
		node, node_error = syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
	}
	if !preserve_expression && node.kind == .Identifier_Expression {return {}, retained_uncovered_node(input, report)}
	if node.span.end < node.span.start || node.span.end - node.span.start > u64(max(int)) {
		return {}, .Invalid_Value
	}
	spelling_buffer := make([]u8, max(1, int(node.span.end - node.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, current, spelling_buffer)
	if spelling_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
	if spelling_error != .None {return {}, spelling_error}

	one := Exact_Value{kind = .Integer, components = {Exact_Scalar{kind = .Integer, text = "1"}, {}, {}, {}}}
	zero := Exact_Value{kind = .Integer, components = {Exact_Scalar{kind = .Integer, text = "0"}, {}, {}, {}}}
	negative, negative_error := exact_compare(.Less, value, zero, input.scratch)
	if negative_error != .None {return {}, negative_error}
	bits := int(exact_type.size_bytes) * 8
	if bits < 1 || bits > 128 {return {}, .Invalid_Value}
	shift := bits - 1 if exact_type.signed else bits
	digits: [32]u8
	shift_text := render_u64(u64(shift), digits[:])
	shift_value := Exact_Value{kind = .Integer, components = {Exact_Scalar{kind = .Integer, text = shift_text}, {}, {}, {}}}
	power_buffer, bound_buffer, negative_buffer: [64]u8
	power, power_error := exact_binary(.Shl, one, shift_value, {}, power_buffer[:], input.scratch)
	if power_error != .None {return {}, power_error}
	bound: Exact_Value
	bound_error: Error
	if exact_type.signed && negative {
		bound, bound_error = exact_unary(.Negate, power, {}, bound_buffer[:], input.scratch)
	} else {
		bound, bound_error = exact_binary(.Sub, power, one, {}, bound_buffer[:], input.scratch)
	}
	if bound_error != .None {return {}, bound_error}

	note_buffer, suggestion_buffer: [256]u8
	notes: [2]string
	note_count := 1
	at := 0
	if !exact_type.signed && negative {
		at += copy(note_buffer[at:], "\tA negative value cannot be represented by the unsigned integer type '")
		at += copy(note_buffer[at:], type_name)
		at += copy(note_buffer[at:], "'")
		limit, limit_error := exact_unary(.Negate, bound, {}, negative_buffer[:], input.scratch)
		if limit_error != .None {return {}, limit_error}
		suggest, suggest_error := exact_compare(.Greater, value, limit, input.scratch)
		if suggest_error != .None {return {}, suggest_error}
		if suggest {
			magnitude_buffer, complement_buffer: [64]u8
			magnitude, magnitude_error := exact_unary(.Negate, value, {}, magnitude_buffer[:], input.scratch)
			if magnitude_error != .None {return {}, magnitude_error}
			complement, complement_error := exact_binary(.Sub, magnitude, one, {}, complement_buffer[:], input.scratch)
			if complement_error != .None {return {}, complement_error}
			position := copy(suggestion_buffer[:], "\tSuggestion: ~")
			position += copy(suggestion_buffer[position:], type_name)
			position += copy(suggestion_buffer[position:], "(")
			position += copy(suggestion_buffer[position:], complement.components[0].text)
			position += copy(suggestion_buffer[position:], ")")
			notes[1] = string(suggestion_buffer[:position])
			note_count = 2
		}
	} else {
		at += copy(note_buffer[at:], "\tThe maximum value that can be represented by '")
		at += copy(note_buffer[at:], type_name)
		at += copy(note_buffer[at:], "' is '")
		at += copy(note_buffer[at:], bound.components[0].text)
		at += copy(note_buffer[at:], "'")
	}
	notes[0] = string(note_buffer[:at])
	parts := [?]string{
		"Cannot convert numeric value '", value.components[0].text, "' from '", spelling,
		"' to '", type_name, "' from '", source_name, "'",
	}
	size := 0
	for part in parts {
		if len(part) > max(int) - size {return {}, .Too_Large}
		size += len(part)
	}
	message := make([]u8, size, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	position := 0
	for part in parts {position += copy(message[position:], part)}
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM016", severity = .Error, primary = node.span,
		message = string(message), notes = notes[:note_count],
	})
	if record_error != .None {return {}, record_error}
	return Retained_Operand{mode = .Invalid, provenance = {current, node.span}}, .None
}
