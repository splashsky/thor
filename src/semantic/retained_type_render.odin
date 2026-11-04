package semantic

import "../target"
import "core:mem"

@(private="package", require_results)
retained_render_linear_prefix :: proc(info: Type_Info, buffer: ^[128]u8) -> (string, bool) {
	at := 0
	#partial switch info.kind {
	case .Array, .SIMD, .Fixed_Dynamic_Array:
		prefix := "["
		if info.kind == .SIMD {prefix = "#simd["}
		if info.kind == .Fixed_Dynamic_Array {prefix = "[dynamic; "}
		digits: [24]u8
		count := render_u64(info.count, digits[:])
		if count == "" {return "", false}
		at += copy(buffer[at:], prefix)
		at += copy(buffer[at:], count)
		at += copy(buffer[at:], "]")
	case .Matrix:
		prefix := "matrix["
		if info.matrix_row_major {prefix = "#row_major matrix["}
		row_digits, column_digits: [24]u8
		row := render_u64(info.rows, row_digits[:])
		column := render_u64(info.cols, column_digits[:])
		if row == "" || column == "" {return "", false}
		at += copy(buffer[at:], prefix)
		at += copy(buffer[at:], row)
		at += copy(buffer[at:], ", ")
		at += copy(buffer[at:], column)
		at += copy(buffer[at:], "]")
	case .Pointer:
		at += copy(buffer[at:], "^")
	case .Multi_Pointer:
		at += copy(buffer[at:], "[^]")
	case .SOA_Pointer:
		at += copy(buffer[at:], "#soa ^")
	case .Slice:
		at += copy(buffer[at:], "[]")
	case .Dynamic_Array:
		at += copy(buffer[at:], "[dynamic]")
	case:
		return "", false
	}
	return string(buffer[:at]), true
}

@(private="package", require_results)
retained_render_type_chain :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int, recovery_leaf: Type_ID = 0, recovery_name: string = "") -> (string, bool) {
	data, error := artifact_data(artifact)
	if error != .None {return "", false}
	sides := make([dynamic]string, 0, 0, scratch)
	defer delete(sides)
	current := id
	total := 0
	for {
		canonical, valid := canonical_id(data, current)
		if !valid {return "", false}
		info := data.types[int(canonical) - 1]
		if !value_chain_type(info.kind) {break}
		element := info.elem_a
		if info.kind == .Enumerated_Array || info.kind == .Map {
			side := info.elem_b
			prefix := "["
			if info.retained_enum_array_sparse {prefix = "#sparse["}
			if info.kind == .Map {
				side, element, prefix = info.elem_a, info.elem_b, "map["
			}
			if side == 0 || u64(side) >= u64(canonical) {return "", false}
			spelling, spelling_ok := render_member_depth(artifact, side, description, scratch, depth + 1)
			if !spelling_ok || append(&sides, spelling) != 1 {return "", false}
			if total > max(int) - len(prefix) - 1 ||
			   len(spelling) > max(int) - total - len(prefix) - 1 {return "", false}
			total += len(prefix) + len(spelling) + 1
		} else {
			buffer: [128]u8
			prefix, prefix_ok := retained_render_linear_prefix(info, &buffer)
			if !prefix_ok || len(prefix) > max(int) - total {return "", false}
			total += len(prefix)
		}
		if element == 0 || u64(element) >= u64(canonical) {return "", false}
		current = element
	}
	element, element_ok := "", false
	if current == recovery_leaf && recovery_name != "" {
		element, element_ok = recovery_name, true
	} else {
		element, element_ok = render_member_depth(artifact, current, description, scratch, depth + 1)
	}
	if !element_ok || len(element) > max(int) - total {return "", false}
	out := make([]u8, total + len(element), scratch)
	if out == nil {return "", false}
	current = id
	at := 0
	side_index := 0
	for {
		canonical, valid := canonical_id(data, current)
		if !valid {return "", false}
		info := data.types[int(canonical) - 1]
		if !value_chain_type(info.kind) {break}
		element := info.elem_a
		if info.kind == .Enumerated_Array || info.kind == .Map {
			prefix := "["
			if info.retained_enum_array_sparse {prefix = "#sparse["}
			if info.kind == .Map {prefix, element = "map[", info.elem_b}
			if side_index >= len(sides) {return "", false}
			at += copy(out[at:], prefix)
			at += copy(out[at:], sides[side_index])
			at += copy(out[at:], "]")
			side_index += 1
		} else {
			buffer: [128]u8
			prefix, prefix_ok := retained_render_linear_prefix(info, &buffer)
			if !prefix_ok {return "", false}
			at += copy(out[at:], prefix)
		}
		current = element
	}
	at += copy(out[at:], element)
	return string(out[:at]), true
}
