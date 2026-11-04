package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_where_spelling :: proc(input: Retained_Check_Input, id: syntax.Node_ID, output: []u8, depth := 0) -> (int, Error) {
	if depth >= 128 {return 0, .Uncovered_Construct}
	node, node_error := syntax.node(input.tree, id)
	view, view_error := source.view(input.snapshot)
	if node_error != .None || view_error != .None {return 0, .Invalid_Value}
	if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return 0, .Invalid_Value}
	if node.kind == .Identifier_Expression || node.kind == .Literal_Expression {
		text := view.text[int(node.span.start):int(node.span.end)]
		if len(text) > len(output) {return 0, .Too_Small}
		return copy(output, text), .None
	}
	if node.kind != .Parenthesized_Expression && node.kind != .Binary_Expression &&
	   node.kind != .Unary_Expression {return 0, .Uncovered_Construct}
	first, first_error := syntax.first_child(input.tree, id)
	if first_error != .None || first == 0 {return 0, .Invalid_Value}
	if node.kind == .Parenthesized_Expression {
		next, next_error := syntax.next_sibling(input.tree, first)
		if next_error != .None || next != 0 {return 0, .Invalid_Value}
		if len(output) < 2 {return 0, .Too_Small}
		output[0] = '('
		n, child_error := retained_generic_where_spelling(input, first, output[1:len(output) - 1], depth + 1)
		if child_error != .None {return 0, child_error}
		output[n + 1] = ')'
		return n + 2, .None
	}
	operator := first
	left_len := 0
	if node.kind == .Binary_Expression {
		render_error: Error
		left_len, render_error = retained_generic_where_spelling(input, first, output, depth + 1)
		if render_error != .None {return 0, render_error}
		next_operator, next_error := syntax.next_sibling(input.tree, first)
		if next_error != .None || next_operator == 0 {return 0, .Invalid_Value}
		operator = next_operator
	}
	op_node, op_error := syntax.node(input.tree, operator)
	right, right_error := syntax.next_sibling(input.tree, operator)
	if op_error != .None || op_node.kind != .Operator || right_error != .None || right == 0 ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return 0, .Invalid_Value}
	token, token_error := syntax.token(input.tree, op_node.tokens.start)
	after, after_error := syntax.next_sibling(input.tree, right)
	if token_error != .None || token.span != op_node.span || after_error != .None || after != 0 ||
	   token.span.end < token.span.start || token.span.end > u64(len(view.text)) {return 0, .Invalid_Value}
	op := view.text[int(token.span.start):int(token.span.end)]
	spaces := 0
	if node.kind == .Binary_Expression {spaces = 2}
	if len(op) + spaces > len(output) - left_len {return 0, .Too_Small}
	at := left_len
	if spaces != 0 {output[at] = ' '; at += 1}
	at += copy(output[at:], op)
	if spaces != 0 {output[at] = ' '; at += 1}
	right_len, child_error := retained_generic_where_spelling(input, right, output[at:], depth + 1)
	if child_error != .None {return 0, child_error}
	return at + right_len, .None
}

@(private="package")
retained_generic_name_hash :: proc(name: string) -> u32 {
	hash := u64(2166136261)
	for byte in transmute([]u8)name {
		hash = ((hash ~ u64(byte)) * 16777619) & 0xffff_ffff
	}
	result := u32(hash) & 0x7fff_ffff
	return max(result, 1)
}

@(private="package")
retained_generic_order_insert :: proc(slots: []int, hashes: []u32, index: int) {
	mask := len(slots) - 1
	current := index
	position := int(hashes[current]) & mask
	distance := 0
	for {
		if slots[position] == 0 {slots[position] = current + 1; return}
		previous := slots[position] - 1
		previous_distance := (position + len(slots) - (int(hashes[previous]) & mask)) & mask
		if distance > previous_distance {
			slots[position] = current + 1
			current, distance = previous, previous_distance
		}
		position = (position + 1) & mask
		distance += 1
	}
}

@(private="package", require_results)
retained_generic_where_false :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, condition: syntax.Node_ID, parameters: []Retained_Generic_Record_Parameter, arguments: []Retained_Operand) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if len(parameters) != len(arguments) {return .Invalid_Value}
	node, node_error := syntax.node(input.tree, condition)
	view, view_error := source.view(input.snapshot)
	if node_error != .None || view_error != .None || node.span.end < node.span.start ||
	   node.span.end - node.span.start > u64((max(int) - 64) / 3) {return .Invalid_Value}
	if input.diagnostics.message_count < 0 || input.diagnostics.message_count > len(input.diagnostics.messages) {
		return .Invalid_Value
	}
	for previous in input.diagnostics.messages[:input.diagnostics.message_count] {
		if previous.code == "SEM060" && previous.primary == node.span {return retained_uncovered_node(input, report)}
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling_buffer := make([]u8, int(node.span.end - node.span.start) * 3 + 64, scratch)
	if spelling_buffer == nil {return .Allocation_Failed}
	length, spelling_error := retained_generic_where_spelling(input, condition, spelling_buffer)
	if spelling_error == .Uncovered_Construct || spelling_error == .Too_Small {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	prefix := "'where' clause evaluated to false:\n\t"
	message_buffer := make([]u8, len(prefix) + length, scratch)
	if message_buffer == nil {return .Allocation_Failed}
	at := copy(message_buffer, prefix)
	copy(message_buffer[at:], spelling_buffer[:length])

	hashes := make([]u32, len(parameters), scratch)
	slots := make([]int, 16, scratch)
	notes := make([]string, len(parameters) + 3, scratch)
	if (len(parameters) > 0 && hashes == nil) || slots == nil || notes == nil {return .Allocation_Failed}
	for parameter, i in parameters {
		hashes[i] = retained_generic_name_hash(parameter.name)
		if i >= len(slots) - len(slots) / 4 {
			if len(slots) > max(int) / 2 {return .Too_Large}
			grown := make([]int, len(slots) * 2, scratch)
			if grown == nil {return .Allocation_Failed}
			for previous in slots {
				if previous != 0 {retained_generic_order_insert(grown, hashes, previous - 1)}
			}
			slots = grown
		}
		retained_generic_order_insert(slots, hashes, i)
	}
	notes[0] = " "
	notes[1] = "\tWith the following definitions:"
	data := (^Retained_Checker_Data)(input.checker)
	count := 2
	for entry in slots {
		if entry == 0 {continue}
		i := entry - 1
		parameter, argument := parameters[i], arguments[i]
		type_name, rendered := render_deref_type(data.artifact, argument.type, input.description, scratch)
		if !rendered {return retained_uncovered_node(input, report)}
		value := ""
		separator := " :: "
		exact_buffer: [256]u8
		if argument.mode == .Constant {
			formatted, format_error := retained_exact_format(input.checker, argument.exact, 32, exact_buffer[:], scratch)
			if format_error == .Too_Small {return retained_uncovered_node(input, report)}
			if format_error != .None {return format_error}
			value, separator = formatted, " : "
		} else if argument.mode != .Type {return .Invalid_Value}
		extra := ""
		if argument.mode == .Constant {extra = " : "}
		size := 2 + len(parameter.name) + len(separator) + len(type_name) + len(extra) + len(value) + 1
		line := make([]u8, size, scratch)
		if line == nil {return .Allocation_Failed}
		n := copy(line, "\t\t")
		n += copy(line[n:], parameter.name)
		n += copy(line[n:], separator)
		n += copy(line[n:], type_name)
		n += copy(line[n:], extra)
		n += copy(line[n:], value)
		copy(line[n:], ";")
		notes[count] = string(line)
		count += 1
	}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	position, position_error := source.locate(input.snapshot, operator_node.span.start)
	if operator_node_error != .None || position_error != .None {return .Invalid_Value}
	line_digits, column_digits: [32]u8
	line_number := render_u64(position.line, line_digits[:])
	column_number := render_u64(position.column, column_digits[:])
	suffix := " at caller location"
	location := make([]u8, len(view.name) + len(line_number) + len(column_number) + len(suffix) + 3, scratch)
	if location == nil {return .Allocation_Failed}
	n := copy(location, view.name)
	for i in 0..<n {if location[i] == '\\' {location[i] = '/'}}
	n += copy(location[n:], "(")
	n += copy(location[n:], line_number)
	n += copy(location[n:], ":")
	n += copy(location[n:], column_number)
	n += copy(location[n:], ")")
	copy(location[n:], suffix)
	notes[count] = string(location)
	count += 1
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM060", severity = .Error, primary = node.span,
		message = string(message_buffer), notes = notes[:count],
	})
}
