package semantic

import "../diagnostic"
import "../source"

// Answers whether a resolved type may be used as a map key.
@(require_results)
is_map_key_type :: proc(artifact: Artifact, key: Type_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None { return false, data_error }
	valid, key_error := map_key_type_rec(artifact, data, key, 0)
	if key_error != .None || !valid { return valid, key_error }
	zero, zero_error := map_key_zero_size(artifact, data, key, 0)
	if zero_error != .None { return false, zero_error }
	return !zero, .None
}

@(private="package", require_results)
map_key_type_rec :: proc(artifact: Artifact, data: ^Artifact_Data, key: Type_ID, depth: int) -> (bool, Error) {
	if depth > 64 { return false, .Too_Large }
	canonical, identity_error := type_identity(artifact, key)
	if identity_error != .None { return false, identity_error }
	info, info_error := type_info(artifact, canonical)
	if info_error != .None { return false, info_error }
	#partial switch info.kind {
	case .Boolean, .Integer, .Float, .Pointer, .Multi_Pointer, .Enum, .Bit_Set, .String, .CString, .Raw_Pointer, .Typeid, .Proc:
		return true, .None
	case .Any, .Slice, .Map:
		return false, .None
	case .Distinct, .Array, .Matrix:
		return map_key_type_rec(artifact, data, info.elem_a, depth + 1)
	case .Struct, .Union:
		for member in data.symbols {
			if member.scope != info.members || member.kind != .Variable { continue }
			if info.kind == .Union && member_name(data, member) != "" { continue }
			valid, member_error := map_key_type_rec(artifact, data, member.type, depth + 1)
			if member_error != .None || !valid { return valid, member_error }
		}
		return true, .None
	case .Invalid, .Void, .Alias, .Poly:
		return false, .Invalid_Type
	}
	return false, .Invalid_Type
}

// Detects structural zero sizes without relying on host layout. Nonempty
// unions carry a discriminator; nonzero primitive and pointer extents are
// established by the target contract.
@(private="package", require_results)
map_key_zero_size :: proc(artifact: Artifact, data: ^Artifact_Data, key: Type_ID, depth: int) -> (bool, Error) {
	if depth > 64 { return false, .Too_Large }
	canonical, identity_error := type_identity(artifact, key)
	if identity_error != .None { return false, identity_error }
	info, info_error := type_info(artifact, canonical)
	if info_error != .None { return false, info_error }
	#partial switch info.kind {
	case .Distinct:
		return map_key_zero_size(artifact, data, info.elem_a, depth + 1)
	case .Array:
		if info.count == 0 { return true, .None }
		return map_key_zero_size(artifact, data, info.elem_a, depth + 1)
	case .Struct:
		for member in data.symbols {
			if member.scope != info.members || member.kind != .Variable { continue }
			zero, err := map_key_zero_size(artifact, data, member.type, depth + 1)
			if err != .None || !zero { return zero, err }
		}
		return true, .None
	case .Union:
		for member in data.symbols {
			if member.scope == info.members && member.kind == .Variable && member_name(data, member) == "" { return false, .None }
		}
		return true, .None
	}
	return false, .None
}

// Reports an invalid map key at the whole map type span.
@(require_results)
check_invalid_map_key :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "Invalid type of a key for a map, got '", spelling, "'")
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM037", .Error, span, message, nil, nil, "Use a comparable key type."})
	return drained(&state)
}

// Reports a type name whose declaration has already failed.
@(require_results)
check_failed_type_name :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "'", name, "' is not a type")
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Use a type name."})
	return drained(&state)
}

// Reports a literal used where a type is required.
@(require_results)
check_literal_not_type :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "'", spelling, "' is not a type")
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Use a type name."})
	return drained(&state)
}
