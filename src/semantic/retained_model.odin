package semantic

import "../syntax"

Retained_Type_Kind :: enum {
	Invalid,
	Basic,
	Named,
	Alias,
	Generic,
	Pointer,
	Multi_Pointer,
	Array,
	Enumerated_Array,
	Slice,
	Dynamic_Array,
	Fixed_Dynamic_Array,
	Map,
	Struct,
	Union,
	Enum,
	Tuple,
	Procedure,
	Bit_Set,
	SIMD,
	Matrix,
	Bit_Field,
	SOA_Pointer,
}

Addressing_Mode :: enum {
	Invalid,
	No_Value,
	Value,
	Context,
	Variable,
	Constant,
	Type,
	Builtin,
	Procedure_Group,
	Map_Index,
	Optional_Ok,
	Optional_Ok_Pointer,
	SOA_Variable,
	Swizzle_Value,
	Swizzle_Variable,
}

Builtin_ID :: distinct u32

Retained_Operand :: struct {
	mode: Addressing_Mode,
	type: Type_ID,
	provenance: syntax.Node_Ref,
	exact: Exact_ID,
	symbol: Symbol_ID,
	builtin: Builtin_ID,
}
