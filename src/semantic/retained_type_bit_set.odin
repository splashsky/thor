package semantic

import "../target"
import "core:mem"

@(private="package", require_results)
retained_bit_set_backing :: proc(artifact: Artifact, id: Type_ID, description: target.Description) -> (u64, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	underlying, valid := retained_enum_underlying(data, id)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(underlying) - 1]
	integer := underlying
	if info.kind == .Array {integer = info.elem_a}
	integer, valid = retained_enum_underlying(data, integer)
	if !valid {return 0, .Invalid_Type}
	kind := retained_legacy_basic(data.types[int(integer) - 1])
	#partial switch kind {
	case .I128, .U128, .I128le, .U128le, .I128be, .U128be:
	case:
		if _, base_error := retained_enum_base(artifact, integer, description); base_error != .None {
			return 0, .Invalid_Type
		}
	}
	size, _, extent_error := type_extent(artifact, id, description)
	if extent_error != .None {return 0, extent_error}
	if size > max(u64) / 8 {return 0, .Overflow}
	return size * 8, .None
}

@(private="package", require_results)
retained_enum_bit_set :: proc(artifact: Artifact, element, backing: Type_ID, description: target.Description, scratch: mem.Allocator) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	enum_type, valid := retained_enum_underlying(data, element)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(enum_type) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return 0, .Invalid_Type}
	base, base_error := retained_enum_base(artifact, info.elem_a, description)
	if base_error != .None {return 0, base_error}
	if base.size_bytes != info.enum_base_size {return 0, .Invalid_Value}
	width: u64 = 1
	if info.enum_min != 0 {
		minimum := data.constants[int(info.enum_min) - 1]
		maximum := data.constants[int(info.enum_max) - 1]
		low := pool_text(data, minimum.text_off, minimum.text_len)
		high := pool_text(data, maximum.text_off, maximum.text_len)
		bounds := [?]string{low, high}
		for text in bounds {
			buffer: [32]u8
			_, conversion_error := exact_convert(
				Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}},
				Exact_Type{kind = .Int, size_bytes = 8, signed = true},
				buffer[:], scratch,
			)
			if conversion_error != .None {return 0, conversion_error}
		}
		if backing != 0 {
			if len(low) > 0 && low[0] == '-' {return 0, .Invalid_Value}
			low = "0"
		}
		measured, width_error := range_width(high, low, false, scratch)
		if width_error != .None {return 0, width_error}
		width = measured
	}
	if backing == 0 {
		if width > 128 {return 0, .Too_Small}
	} else {
		cover, cover_error := retained_bit_set_backing(artifact, backing, description)
		if cover_error != .None {return 0, cover_error}
		if width > cover {return 0, .Too_Small}
	}
	return append_type(data, Type_Info{kind = .Bit_Set, elem_a = element, elem_b = backing, count = width, retained_bit_set = true})
}
