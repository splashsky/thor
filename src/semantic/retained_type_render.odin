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
retained_render_linear_type :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	data, error := artifact_data(artifact)
	if error != .None {return "", false}
	current := id
	total := 0
	for {
		canonical, valid := canonical_id(data, current)
		if !valid {return "", false}
		info := data.types[int(canonical) - 1]
		if !single_element_type(info.kind) {break}
		if info.elem_a == 0 || u64(info.elem_a) >= u64(canonical) {return "", false}
		buffer: [128]u8
		prefix, prefix_ok := retained_render_linear_prefix(info, &buffer)
		if !prefix_ok || len(prefix) > max(int) - total {return "", false}
		total += len(prefix)
		current = info.elem_a
	}
	element, element_ok := render_member_depth(artifact, current, description, scratch, depth + 1)
	if !element_ok || len(element) > max(int) - total {return "", false}
	out := make([]u8, total + len(element), scratch)
	if out == nil {return "", false}
	current = id
	at := 0
	for {
		canonical, valid := canonical_id(data, current)
		if !valid {return "", false}
		info := data.types[int(canonical) - 1]
		if !single_element_type(info.kind) {break}
		buffer: [128]u8
		prefix, prefix_ok := retained_render_linear_prefix(info, &buffer)
		if !prefix_ok {return "", false}
		at += copy(out[at:], prefix)
		current = info.elem_a
	}
	at += copy(out[at:], element)
	return string(out[:at]), true
}
