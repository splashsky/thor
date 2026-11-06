package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

// A zero instance checks represented type obligations without searching for a self-cycle.
@(private="package", require_results)
retained_generic_self_cycle :: proc(input: Retained_Check_Input, data: ^Artifact_Data, current, instance: Type_ID, path: ^[65]Type_ID, depth: int, layout := true, allow_proven_recursion := false) -> (bool, bool) {
	if instance != 0 && current == instance {return layout, true}
	if current == 0 || u64(current) > u64(len(data.types)) || depth >= len(path) {return false, false}
	for previous, index in path[:depth] {
		if previous != current {continue}
		if !allow_proven_recursion || instance != 0 {return false, false}
		indirect, named := false, false
		for member in path[index:depth] {
			kind := data.types[int(member) - 1].kind
			if kind == .Distinct && is_reserved_named(data, member) {named = true}
			#partial switch kind {
			case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array, .Map, .Proc:
				indirect = true
			}
		}
		proof: [65]Type_ID
		return false, named && indirect && retained_type_proven(data, current, &proof, 0)
	}
	path[depth] = current
	info := data.types[int(current) - 1]
	#partial switch info.kind {
	case .Distinct:
		found, known := retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, layout, allow_proven_recursion)
		if found && is_reserved_named(data, current) {return false, false}
		return found, known
	case .Alias, .Array, .Enumerated_Array, .SIMD:
		// The reference accepts an array count only when it fits one 28-bit exact-integer limb.
		if info.kind != .Alias && info.count >= 1 << 28 {return false, false}
		if info.kind == .SIMD {
			if info.count == 0 || info.count > 64 || info.count & (info.count - 1) != 0 {return false, false}
			valid, valid_error := retained_simd_element_valid((^Retained_Checker_Data)(input.checker).artifact, info.elem_a)
			if valid_error != .None || !valid {return false, false}
		}
		found, known := retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, layout, allow_proven_recursion)
		if !known {return false, false}
		if !found {
			_, _, extent_error := retained_type_extent((^Retained_Checker_Data)(input.checker).artifact, current, input.description)
			if extent_error != .None {return false, false}
		}
		return found, true
	case .Enum:
		if !info.retained_enum || !info.enum_complete {return false, false}
		return retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, layout, allow_proven_recursion)
	case .Bit_Set, .Matrix:
		proof: [65]Type_ID
		if !retained_type_proven(data, current, &proof, 0) {return false, false}
		found, known := retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, layout, allow_proven_recursion)
		if !known {return false, false}
		if info.kind == .Bit_Set && info.elem_b != 0 {
			backing_found, backing_known := retained_generic_self_cycle(input, data, info.elem_b, instance, path, depth + 1, layout, allow_proven_recursion)
			if !backing_known {return false, false}
			found = found || backing_found
		}
		if !found {
			_, _, extent_error := retained_type_extent((^Retained_Checker_Data)(input.checker).artifact, current, input.description)
			if extent_error != .None {return false, false}
		}
		return found, true
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array:
		_, known := retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, false, allow_proven_recursion)
		return false, known
	case .Map:
		_, key_known := retained_generic_self_cycle(input, data, info.elem_a, instance, path, depth + 1, false, allow_proven_recursion)
		_, value_known := retained_generic_self_cycle(input, data, info.elem_b, instance, path, depth + 1, false, allow_proven_recursion)
		return false, key_known && value_known
	case .Proc:
		if !info.retained_proc || info.params == 0 || info.results == 0 ||
		   u64(info.params) > u64(len(data.scopes)) || u64(info.results) > u64(len(data.scopes)) ||
		   u64(info.params) > u64(len(data.scope_last_symbol)) || u64(info.results) > u64(len(data.scope_last_symbol)) {
			return false, false
		}
		for scope, index in ([2]Scope_ID{info.params, info.results}) {
			if index == 1 && scope == info.params {continue}
			for symbol := data.scope_last_symbol[int(scope) - 1]; symbol != 0; {
				if u64(symbol) > u64(len(data.symbols)) || u64(symbol) > u64(len(data.previous_symbol)) {
					return false, false
				}
				member := data.symbols[int(symbol) - 1]
				if member.scope != scope || member.kind != .Variable {return false, false}
				_, known := retained_generic_self_cycle(input, data, member.type, instance, path, depth + 1, false, allow_proven_recursion)
				if !known {return false, false}
				symbol = data.previous_symbol[int(symbol) - 1]
			}
		}
		return false, true
	case .Struct, .Union:
		if info.members == 0 || u64(info.members) > u64(len(data.scopes)) ||
		   u64(info.members) > u64(len(data.scope_last_symbol)) {return false, false}
		cycle := false
		for symbol := data.scope_last_symbol[int(info.members) - 1]; symbol != 0; {
			if u64(symbol) > u64(len(data.symbols)) || u64(symbol) > u64(len(data.previous_symbol)) {
				return false, false
			}
			member := data.symbols[int(symbol) - 1]
			if member.scope != info.members || member.kind != .Variable {return false, false}
			found, known := retained_generic_self_cycle(input, data, member.type, instance, path, depth + 1, layout, allow_proven_recursion)
			if !known {return false, false}
			cycle = cycle || found
			symbol = data.previous_symbol[int(symbol) - 1]
		}
		if !cycle {
			_, _, extent_error := retained_type_extent((^Retained_Checker_Data)(input.checker).artifact, current, input.description)
			if extent_error != .None {return false, false}
		}
		return cycle, true
	case .Basic, .Boolean, .Integer, .Float, .String, .CString, .Typeid, .Any, .Raw_Pointer:
		return false, true
	case:
		return false, false
	}
}

@(private="package", require_results)
retained_generic_cycle_append :: proc(buffer: ^[dynamic]u8, text: string) -> Error {
	if len(text) > max(int) - len(buffer^) {return .Too_Large}
	if reserve(buffer, len(buffer^) + len(text)) != nil {return .Allocation_Failed}
	append(buffer, text)
	return .None
}

@(private="package", require_results)
retained_generic_cycle_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, owner: Symbol_ID, parameters: []Retained_Generic_Record_Parameter, arguments: []Retained_Operand) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if len(parameters) != len(arguments) {return .Invalid_Value}
	if input.diagnostics.message_count < 0 || input.diagnostics.message_count > len(input.diagnostics.messages) {
		return .Invalid_Value
	}
	for previous in input.diagnostics.messages[:input.diagnostics.message_count] {
		if previous.code == "SEM061" {return retained_uncovered_node(input, report)}
	}
	data := (^Retained_Checker_Data)(input.checker)
	name, name_error := symbol_name(data.artifact, owner)
	if name_error != .None {return name_error}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	keyword, keyword_error := syntax.node(input.tree, operator)
	if keyword_error != .None || keyword.kind != .Operator {return .Invalid_Value}
	point := source.Span{keyword.span.file, keyword.span.start, keyword.span.start}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	text, allocation_error := make([dynamic]u8, 0, 128, scratch)
	if allocation_error != nil || cap(text) < 128 {return .Allocation_Failed}
	for part in ([?]string{"Illegal type declaration cycle of `", name, "("}) {
		if error := retained_generic_cycle_append(&text, part); error != .None {return error}
	}
	for parameter, i in parameters {
		if i != 0 {
			if error := retained_generic_cycle_append(&text, ", "); error != .None {return error}
		}
		for part in ([?]string{"$", parameter.name, "="}) {
			if error := retained_generic_cycle_append(&text, part); error != .None {return error}
		}
		argument := arguments[i]
		value := ""
		exact_buffer: [256]u8
		if argument.mode == .Type {
			rendered: bool
			value, rendered = render_deref_type(data.artifact, argument.type, input.description, scratch)
			if !rendered {return retained_uncovered_node(input, report)}
		} else if argument.mode == .Constant {
			format_error: Error
			value, format_error = retained_exact_format(input.checker, argument.exact, 32, exact_buffer[:], scratch)
			if format_error == .Too_Small {return retained_uncovered_node(input, report)}
			if format_error != .None {return format_error}
		} else {
			return .Invalid_Value
		}
		if error := retained_generic_cycle_append(&text, value); error != .None {return error}
	}
	if error := retained_generic_cycle_append(&text, ")`"); error != .None {return error}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM061", severity = .Error, primary = point, message = string(text[:]),
	})
}
