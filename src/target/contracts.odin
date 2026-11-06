package target

Byte_Order :: enum {
	Little,
	Big,
}

Extent :: struct {
	size:  u16,
	align: u16,
}

Basic_Kind :: enum {
	Invalid,
	Bool, B8, B16, B32, B64,
	I8, U8, Byte, I16, U16, I32, U32, I64, U64, I128, U128, Rune,
	Int, Uint, Uintptr,
	F16, F32, F64,
	Complex32, Complex64, Complex128,
	Quaternion64, Quaternion128, Quaternion256,
	Rawptr, String, CString, String16, CString16, Any, Typeid,
	I16le, U16le, I32le, U32le, I64le, U64le, I128le, U128le,
	I16be, U16be, I32be, U32be, I64be, U64be, I128be, U128be,
	F16le, F32le, F64le, F16be, F32be, F64be,
}

Basic_Layouts :: struct {
	boolean, integer_8, integer_16, integer_32, integer_64, integer_128: Extent,
	machine_int, pointer: Extent,
	float_16, float_32, float_64: Extent,
	complex_32, complex_64, complex_128: Extent,
	quaternion_64, quaternion_128, quaternion_256: Extent,
	string, any, type_id: Extent,
}

Layout :: struct {
	word_size:      u16,
	pointer_size:   u16,
	int_size:       u16,
	max_align:      u16,
	max_simd_align: u16,
	basic:          Basic_Layouts,
}

Description :: struct {
	architecture: string,
	operating_system: string,
	abi: string,
	object_format: string,
	pointer_bits: u16,
	byte_order: Byte_Order,
	layout: Layout,
	feature_overrides: string,
	feature_defaults_known: bool,
	feature_defaults: string,
}
