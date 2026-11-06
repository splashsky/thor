package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
retained_type_selector_text :: proc(input: Retained_Check_Input, id: syntax.Node_ID, output: []u8) -> (string, Error) {
	node, node_error := syntax.node(input.tree, id)
	view, view_error := source.view(input.snapshot)
	if node_error != .None || view_error != .None || node.span.end > u64(len(view.text)) {
		return "", .Invalid_Value
	}
	at := 0
	for index := node.tokens.start; index < node.tokens.end; index += 1 {
		token, token_error := syntax.token(input.tree, index)
		if token_error != .None || token.span.file != node.span.file ||
		   token.span.start < node.span.start || token.span.end > node.span.end ||
		   token.span.end < token.span.start {return "", .Invalid_Value}
		#partial switch token.kind {
		case .Identifier, .Dot, .Open_Paren, .Close_Paren:
		case: return "", .Invalid_Kind
		}
		part := view.text[int(token.span.start):int(token.span.end)]
		if len(part) > len(output) - at {return "", .Too_Small}
		at += copy(output[at:], part)
	}
	return string(output[:at]), .None
}

@(private="package")
retained_collection_spelling_proven :: proc(artifact: Artifact, type: Type_ID, scratch: mem.Allocator, depth: int) -> bool {
	if depth >= 64 {return false}
	identity, error := type_identity(artifact, type)
	if error != .None {return false}
	info, info_error := type_info(artifact, identity)
	if info_error != .None {return false}
	#partial switch info.kind {
	case .Basic:
		return info.basic.untyped == .Invalid && retained_basic_spelling(info.basic) != ""
	case .Distinct:
		_, named := render_member_nominal(artifact, identity, scratch)
		return named
	case .Pointer, .Multi_Pointer, .Array, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array:
		return retained_collection_spelling_proven(artifact, info.elem_a, scratch, depth + 1)
	case .Map:
		return retained_collection_spelling_proven(artifact, info.elem_a, scratch, depth + 1) &&
		       retained_collection_spelling_proven(artifact, info.elem_b, scratch, depth + 1)
	case:
		return false
	}
}

@(private="package")
retained_missing_type_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, member: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	base, base_error := syntax.node(input.tree, base_id)
	if base_error != .None || base.span.end < base.span.start ||
	   base.span.end - base.span.start > u64(max(int)) {return {}, .Invalid_Value}
	buffer := make([]u8, max(1, int(base.span.end - base.span.start)), input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, base_id, buffer)
	if spelling_error == .Invalid_Kind {
		spelling, spelling_error = retained_type_selector_text(input, base_id, buffer)
	}
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	prefix, middle, suffix := "Type '", "' has no field '", "'"
	fixed := len(prefix) + len(middle) + len(suffix)
	if len(spelling) > max(int) - fixed || len(member) > max(int) - fixed - len(spelling) {return {}, .Too_Large}
	message := make([]u8, fixed + len(spelling) + len(member), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], middle)
	at += copy(message[at:], member)
	at += copy(message[at:], suffix)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM011", severity = .Error, primary = base.span, message = string(message[:at]),
	}); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_missing_struct_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, base: Retained_Operand, type: Type_ID, info: Type_Info, indirect: bool, member: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	_, named := render_member_nominal(checker.artifact, type, scratch)
	if !named {return retained_expr_uncovered(input, report)}
	type_name, rendered := render_member_type(checker.artifact, base.type, input.description, scratch)
	if !rendered {return retained_expr_uncovered(input, report)}
	suggestion := ""
	if !indirect {
		for byte in member {if byte >= 128 {return retained_expr_uncovered(input, report)}}
		for symbol in artifact.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || symbol.private {return retained_expr_uncovered(input, report)}
			name := member_name(artifact, symbol)
			if name == "" || name == "_" {continue}
			for byte in name {if byte >= 128 {return retained_expr_uncovered(input, report)}}
			distance, ok := offset_field_distance(member, name, scratch)
			if !ok {return {}, .Allocation_Failed}
			if distance <= 2 {
				if suggestion != "" {return retained_expr_uncovered(input, report)}
				suggestion = name
			}
		}
	}
	base_node, base_error := syntax.node(input.tree, base_id)
	if base_error != .None || base_node.span.end < base_node.span.start ||
	   base_node.span.end - base_node.span.start > u64(max(int)) {return {}, .Invalid_Value}
	buffer := make([]u8, max(1, int(base_node.span.end - base_node.span.start)), scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	name, name_error := retained_simple_expression_text(input, base_id, buffer)
	if name_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if name_error != .None {return {}, name_error}
	fixed := len("'' of type '' has no field ''")
	if len(name) > max(int) - fixed || len(type_name) > max(int) - fixed - len(name) ||
	   len(member) > max(int) - fixed - len(name) - len(type_name) {return {}, .Too_Large}
	message := make([]u8, fixed + len(name) + len(type_name) + len(member), scratch)
	if message == nil {return {}, .Allocation_Failed}
	at := copy(message, "'")
	at += copy(message[at:], name)
	at += copy(message[at:], "' of type '")
	at += copy(message[at:], type_name)
	at += copy(message[at:], "' has no field '")
	at += copy(message[at:], member)
	at += copy(message[at:], "'")
	notes: [2]string
	finding := diagnostic.Message{
		code = "SEM011", severity = .Error, primary = base_node.span, message = string(message[:at]),
	}
	if suggestion != "" {
		if len(suggestion) > max(int) - 2 {return {}, .Too_Large}
		suggest_text := make([]u8, len(suggestion) + 2, scratch)
		if suggest_text == nil {return {}, .Allocation_Failed}
		copy(suggest_text, "\t\t")
		copy(suggest_text[2:], suggestion)
		notes = {"\tSuggestion: Did you mean?", string(suggest_text)}
		finding.notes = notes[:]
	}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_simd_selector_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, member_name: string) -> (Retained_Operand, Error) {
	base, base_error := syntax.node(input.tree, base_id)
	if base_error != .None {return {}, .Invalid_Value}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	prefix := "Extracting elements from a #simd array using ."
	suffix := " syntax is disallowed, prefer `swizzle`"
	if len(member_name) == 1 {
		prefix = "Extracting an element from a #simd array using ."
		suffix = " syntax is disallowed, prefer `simd.extract`"
	}
	if len(member_name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
	message := make([]u8, len(prefix) + len(member_name) + len(suffix), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], member_name)
	at += copy(message[at:], suffix)
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = base.span, message = string(message[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_struct_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, member_name: string) -> (Retained_Operand, Error) {
	nested := input
	nested.node = base_id
	nested.expected_type = 0
	base, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	return retained_struct_selector_value(input, report, node, base_id, member_name, base)
}

@(private="package")
retained_struct_selector_value :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, base_id: syntax.Node_ID, member_name: string, base: Retained_Operand) -> (Retained_Operand, Error) {
	if base.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if base.mode == .Type && base.type != 0 {
		data := (^Retained_Checker_Data)(input.checker)
		type, type_error := retained_selector_underlying(input, report, base.type)
		if type_error != .None {return {}, type_error}
		info, info_error := type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
		if info.kind == .Enum && info.retained_enum && info.enum_complete {
			_, member_error := retained_enum_member(data.artifact, base.type, member_name)
			if member_error == .Unresolved {return retained_missing_type_selector(input, report, node, base_id, member_name)}
			if member_error != .None {return {}, member_error}
		} else if info.kind != .Enum {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
			return retained_missing_type_selector(input, report, node, base_id, member_name)
		}
		return retained_enum_selector(input, report, node, base.type, member_name)
	}
	if (base.mode != .Value && base.mode != .Variable && base.mode != .Context && base.mode != .Constant) || base.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_underlying_type(data.artifact, base.type)
	if type_error != .None {return {}, type_error}
	info, info_error := type_info(data.artifact, type)
	if info_error != .None {return {}, info_error}
	indirect := info.kind == .Pointer
	array_identity := base.type
	if indirect {
		array_identity = info.elem_a
		type, type_error = retained_underlying_type(data.artifact, info.elem_a)
		if type_error != .None {return {}, type_error}
		info, info_error = type_info(data.artifact, type)
		if info_error != .None {return {}, info_error}
	}
	if base.mode == .Constant && info.kind != .Struct {return retained_expr_uncovered(input, report)}
	if info.kind == .SIMD {return retained_simd_selector_error(input, report, node, base_id, member_name)}
	if info.kind == .Basic && info.basic.untyped == .Invalid {
		#partial switch info.basic.typed {
		case .Quaternion64, .Quaternion128, .Quaternion256:
			return retained_quaternion_selector(input, report, node, base, info.basic.typed, indirect, member_name)
		}
	}
	if info.kind == .Basic && info.basic.typed != .Any {
		return retained_scalar_selector_error(input, report, node, base_id, base, type, member_name)
	}
	if info.kind == .Basic && info.basic.typed == .Any && info.basic.untyped == .Invalid {
		return retained_any_selector(input, report, node, base, indirect, member_name)
	}
	if info.kind == .Array {return retained_array_selector(input, report, node, base, array_identity, info, indirect, member_name)}
	if info.kind == .Union && info.retained_union {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		outer, outer_error := type_identity(data.artifact, base.type)
		if outer_error != .None {return {}, outer_error}
		outer_info, outer_info_error := type_info(data.artifact, outer)
		if outer_info_error != .None {return {}, outer_info_error}
		type_name: string
		if indirect && outer_info.kind == .Distinct {
			rendered: bool
			type_name, rendered = render_member_nominal(data.artifact, outer, scratch)
			if !rendered {return retained_expr_uncovered(input, report)}
		} else {
			identity, identity_error := type_identity(data.artifact, array_identity)
			if identity_error != .None {return {}, identity_error}
			named, rendered := render_member_nominal(data.artifact, identity, scratch)
			if !rendered {return retained_expr_uncovered(input, report)}
			type_name = named
			if indirect {
				if len(named) == max(int) {return {}, .Too_Large}
				pointer_name := make([]u8, len(named) + 1, scratch)
				if pointer_name == nil {return {}, .Allocation_Failed}
				pointer_name[0] = '^'
				copy(pointer_name[1:], named)
				type_name = string(pointer_name)
			}
		}
		return retained_value_selector_error(input, report, node, base_id, type_name, member_name, "SEM011")
	}
	if (info.kind == .Dynamic_Array || info.kind == .Map) && member_name == "allocator" {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
		allocator_type, allocator_error := retained_runtime_type(input, .Allocator)
		if allocator_error == .Unresolved {return retained_expr_uncovered(input, report)}
		if allocator_error != .None {return {}, allocator_error}
		if !retained_type_proven(artifact, allocator_type, &path, 0) {return retained_expr_uncovered(input, report)}
		mode := base.mode
		if indirect {mode = .Variable}
		return {mode = mode, type = allocator_type, provenance = {input.node, node.span}}, .None
	}
	if info.kind == .Slice || info.kind == .Dynamic_Array || info.kind == .Fixed_Dynamic_Array || info.kind == .Map {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, base.type, &path, 0) {return retained_expr_uncovered(input, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		if !retained_collection_spelling_proven(data.artifact, base.type, scratch, 0) {
			return retained_expr_uncovered(input, report)
		}
		type_name, rendered := render_member_type(data.artifact, base.type, input.description, scratch)
		if !rendered {return retained_expr_uncovered(input, report)}
		return retained_value_selector_error(input, report, node, base_id, type_name, member_name, "SEM011")
	}
	if ((info.kind != .Struct || !info.retained_struct) && info.kind != .Bit_Field) || info.members == 0 {
		return retained_expr_uncovered(input, report)
	}
	selected, lookup_error := retained_lookup_field(data.artifact, base.type, member_name, input.description, input.scratch)
	if lookup_error == .Unresolved && info.kind == .Struct && info.retained_struct {
		return retained_missing_struct_selector(input, report, node, base_id, base, type, info, indirect, member_name)
	}
	if lookup_error == .Unresolved || lookup_error == .Invalid_Kind {
		return retained_expr_uncovered(input, report)
	}
	if lookup_error != .None {return {}, lookup_error}
	defer delete(selected.path, input.scratch)
	for step in selected.path {
		carrier, carrier_error := symbol_info(data.artifact, step.symbol)
		if carrier_error != .None {return {}, carrier_error}
		if carrier.kind != .Variable || carrier.type == 0 || carrier.private {
			return retained_expr_uncovered(input, report)
		}
	}
	field, field_error := symbol_info(data.artifact, selected.field)
	if field_error != .None {return {}, field_error}
	if base.mode == .Constant {
		if selected.indirect || base.exact == 0 || u64(base.exact) > u64(len(data.values)) {
			return retained_expr_uncovered(input, report)
		}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		exact := base.exact
		unknown := false
		for step in selected.path {
			value := data.values[int(exact) - 1]
			if value.value.kind != .Compound {return retained_expr_uncovered(input, report)}
			if len(value.compound_elements) == 0 {unknown = true; break}
			index := step.array_index
			if index < 0 {
				if step.symbol == 0 || u64(step.symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
				field_scope := artifact.symbols[int(step.symbol) - 1].scope
				index = 0
				for symbol, symbol_index in artifact.symbols {
					if Symbol_ID(symbol_index + 1) == step.symbol {break}
					if symbol.scope == field_scope {index += 1}
				}
			}
			if index < 0 || index >= len(value.compound_elements) {return retained_expr_uncovered(input, report)}
			exact = value.compound_elements[index]
			if exact == 0 || u64(exact) > u64(len(data.values)) {return retained_expr_uncovered(input, report)}
		}
		if unknown {
			if input.type_only_operand != input.node {return retained_expr_uncovered(input, report)}
			stored, store_error := retained_store_exact(data, 0, Exact_Value{})
			if store_error != .None {return {}, store_error}
			exact = stored
		}
		return {mode = .Constant, type = field.type, symbol = selected.field, exact = exact, provenance = {input.node, node.span}}, .None
	}
	mode := Addressing_Mode.Value
	if selected.indirect || base.mode == .Variable {mode = .Variable}
	if !selected.indirect && base.mode == .Context {mode = .Context}
	writable_indirect := mode == .Variable && (selected.indirect || base.writable_indirect)
	if mode == .Variable && !writable_indirect && base.symbol != 0 {
		registered, registered_error := retained_lexical_operand(input.checker, input.scope, base.symbol)
		if registered_error != .None && registered_error != .Unresolved {return {}, registered_error}
		if registered_error == .None && registered.mode == .Variable && registered.type == base.type {
			writable_indirect = true
		}
	}
	if writable_indirect {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		for bit in artifact.bit_fields {
			if bit.symbol == selected.field {writable_indirect = false; break}
		}
	}
	nonconstant_origin := syntax.Node_ID(0)
	if mode == .Value {
		nonconstant, proof_error := retained_operand_nonconstant(input, base, base_id)
		if proof_error != .None {return {}, proof_error}
		if nonconstant {nonconstant_origin = input.node}
	}
	return {
		mode = mode, type = field.type, symbol = selected.field, provenance = {input.node, node.span},
		writable_indirect = writable_indirect, nonconstant_origin = nonconstant_origin,
	}, .None
}
