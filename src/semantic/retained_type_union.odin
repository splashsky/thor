package semantic

import "../source"
import "../target"

@(private="package", require_results)
retained_union_add :: proc(artifact: Artifact, members: Scope_ID, variant: Type_ID, span: source.Span) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if members == 0 || u64(members) > u64(len(data.scopes)) ||
	   data.scopes[int(members) - 1].kind != .Block {return .Invalid_Scope}
	if variant == 0 || u64(variant) > u64(len(data.types)) {return .Invalid_Type}
	for info in data.types {
		if info.members == members || info.params == members || info.results == members {return .Invalid_Scope}
	}
	for symbol in data.symbols {
		if symbol.scope != members {continue}
		if symbol.kind != .Variable || member_name(data, symbol) != "" {return .Invalid_Scope}
		equal, equal_error := types_equal(artifact, symbol.type, variant)
		if equal_error != .None {return equal_error}
		if equal {return .Invalid_Value}
	}
	_, symbol_error := artifact_symbol(artifact, "_", members, .Variable, variant, false, span)
	return symbol_error
}

@(private="package", require_results)
retained_union_type :: proc(artifact: Artifact, members: Scope_ID) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if members == 0 || u64(members) > u64(len(data.scopes)) ||
	   data.scopes[int(members) - 1].kind != .Block {return 0, .Invalid_Scope}
	for info in data.types {
		if info.members == members || info.params == members || info.results == members {return 0, .Invalid_Scope}
	}
	for symbol in data.symbols {
		if symbol.scope == members && (symbol.kind != .Variable || member_name(data, symbol) != "") {
			return 0, .Invalid_Scope
		}
	}
	return append_type(data, Type_Info{kind = .Union, members = members, retained_union = true})
}

@(private="package", require_results)
retained_union_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info, shape: bool) -> bool {
	if !a.retained_union || !b.retained_union {return false}
	_, a_policy := find_policy(data, a_id)
	_, b_policy := find_policy(data, b_id)
	if a_policy || b_policy {return false}
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a.members {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b.members {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols)
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != .Variable || right.kind != .Variable ||
		   member_name(data, left) != "" || member_name(data, right) != "" {return false}
		if shape {
			if !shape_equal(data, left.type, right.type) {return false}
		} else if !operands_equal(data, left.type, right.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_union_pointer_like :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> bool {
	current := id
	for _ in 0..=len(data.types) {
		canonical, valid := canonical_id(data, current)
		if !valid {return false}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Distinct:
			current = info.elem_a
		case .Pointer, .Multi_Pointer, .Proc, .CString, .Raw_Pointer:
			return true
		case .Basic:
			return info.basic.typed == .CString || info.basic.typed == .CString16 || info.basic.typed == .Rawptr
		case:
			return false
		}
	}
	return false
}

@(private="package", require_results)
retained_union_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	size, alignment, error := union_payload(data, info, description, depth)
	if error != .None {return 0, 0, error}
	count := count_variants(data, info.members)
	if count == 0 {return 0, 1, .None}
	if count == 1 {
		for symbol in data.symbols {
			if symbol.scope == info.members && symbol.kind == .Variable && member_name(data, symbol) == "" &&
			   retained_union_pointer_like(data, symbol.type) {
				return size, alignment, .None
			}
		}
	}
	if description.layout.max_align == 0 {return 0, 0, .Invalid_Kind}
	tag := tag_width(count)
	if alignment > tag {tag = alignment}
	if tag > u64(description.layout.max_align) {tag = u64(description.layout.max_align)}
	if tag > 8 {tag = 8}
	at, at_error := align_up(size, tag)
	if at_error != .None {return 0, 0, at_error}
	if at > max(u64) - tag {return 0, 0, .Overflow}
	result, result_error := align_up(at + tag, alignment)
	if result_error != .None {return 0, 0, result_error}
	return result, alignment, .None
}
