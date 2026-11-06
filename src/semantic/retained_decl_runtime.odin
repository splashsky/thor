package semantic

@(private="package")
Retained_Runtime_Entity :: enum {
	Invalid,
	Source_Code_Location,
	Context,
	Allocator,
	Allocator_Error,
	Map_Info,
	Map_Cell_Info,
	Raw_Map,
	Type_Info,
	Type_Info_Enum_Value,
	Type_Info_String_Encoding_Kind,
	Type_Info_Struct_Soa_Kind,
	Type_Info_Struct_Flags,
	Type_Info_Struct_Flag,
	Type_Info_Flags,
	Type_Info_Flag,
	Type_Info_Named,
	Type_Info_Integer,
	Type_Info_Rune,
	Type_Info_Float,
	Type_Info_Quaternion,
	Type_Info_Complex,
	Type_Info_String,
	Type_Info_Boolean,
	Type_Info_Any,
	Type_Info_Type_Id,
	Type_Info_Pointer,
	Type_Info_Multi_Pointer,
	Type_Info_Procedure,
	Type_Info_Array,
	Type_Info_Enumerated_Array,
	Type_Info_Dynamic_Array,
	Type_Info_Slice,
	Type_Info_Parameters,
	Type_Info_Struct,
	Type_Info_Union,
	Type_Info_Enum,
	Type_Info_Map,
	Type_Info_Bit_Set,
	Type_Info_Simd_Vector,
	Type_Info_Matrix,
	Type_Info_Soa_Pointer,
	Type_Info_Bit_Field,
	Type_Info_Fixed_Capacity_Dynamic_Array,
	Type_Info_Base,
	Type_Info_Core,
	Type_Info_Underlying,
	Type_Info_Base_Without_Enum,
	Type_Info_Of,
	Typeid_Base,
	Typeid_Core,
	Typeid_Base_Without_Enum,
	Typeid_Underlying,
	Abs_Complex32,
	Abs_Complex64,
	Abs_Complex128,
	Abs_Quaternion64,
	Abs_Quaternion128,
	Abs_Quaternion256,
	CString_Len,
	CString16_Len,
	CString_To_String,
	CString16_To_String16,
	Map_Desired_Position,
	Map_Probe_Distance,
	Dynamic_Map_Get,
	Modti3,
	Divti3,
	Umodti3,
	Udivti3,
	Gnu_H2f_Ieee,
	Extendhfsf2,
	Truncsfhf2,
	Truncdfhf2,
	Gnu_F2h_Ieee,
	Type_Assertion_Check_With_Context,
	Type_Assertion_Check2_With_Context,
	Type_Assertion_Check_Contextless,
	Type_Assertion_Check2_Contextless,
}

@(private="package")
RETAINED_RUNTIME_NAMES :: [Retained_Runtime_Entity]string{
	.Invalid = "",
	.Source_Code_Location = "Source_Code_Location",
	.Context = "Context",
	.Allocator = "Allocator",
	.Allocator_Error = "Allocator_Error",
	.Map_Info = "Map_Info",
	.Map_Cell_Info = "Map_Cell_Info",
	.Raw_Map = "Raw_Map",
	.Type_Info = "Type_Info",
	.Type_Info_Enum_Value = "Type_Info_Enum_Value",
	.Type_Info_String_Encoding_Kind = "Type_Info_String_Encoding_Kind",
	.Type_Info_Struct_Soa_Kind = "Type_Info_Struct_Soa_Kind",
	.Type_Info_Struct_Flags = "Type_Info_Struct_Flags",
	.Type_Info_Struct_Flag = "Type_Info_Struct_Flag",
	.Type_Info_Flags = "Type_Info_Flags",
	.Type_Info_Flag = "Type_Info_Flag",
	.Type_Info_Named = "Type_Info_Named",
	.Type_Info_Integer = "Type_Info_Integer",
	.Type_Info_Rune = "Type_Info_Rune",
	.Type_Info_Float = "Type_Info_Float",
	.Type_Info_Quaternion = "Type_Info_Quaternion",
	.Type_Info_Complex = "Type_Info_Complex",
	.Type_Info_String = "Type_Info_String",
	.Type_Info_Boolean = "Type_Info_Boolean",
	.Type_Info_Any = "Type_Info_Any",
	.Type_Info_Type_Id = "Type_Info_Type_Id",
	.Type_Info_Pointer = "Type_Info_Pointer",
	.Type_Info_Multi_Pointer = "Type_Info_Multi_Pointer",
	.Type_Info_Procedure = "Type_Info_Procedure",
	.Type_Info_Array = "Type_Info_Array",
	.Type_Info_Enumerated_Array = "Type_Info_Enumerated_Array",
	.Type_Info_Dynamic_Array = "Type_Info_Dynamic_Array",
	.Type_Info_Slice = "Type_Info_Slice",
	.Type_Info_Parameters = "Type_Info_Parameters",
	.Type_Info_Struct = "Type_Info_Struct",
	.Type_Info_Union = "Type_Info_Union",
	.Type_Info_Enum = "Type_Info_Enum",
	.Type_Info_Map = "Type_Info_Map",
	.Type_Info_Bit_Set = "Type_Info_Bit_Set",
	.Type_Info_Simd_Vector = "Type_Info_Simd_Vector",
	.Type_Info_Matrix = "Type_Info_Matrix",
	.Type_Info_Soa_Pointer = "Type_Info_Soa_Pointer",
	.Type_Info_Bit_Field = "Type_Info_Bit_Field",
	.Type_Info_Fixed_Capacity_Dynamic_Array = "Type_Info_Fixed_Capacity_Dynamic_Array",
	.Type_Info_Base = "type_info_base",
	.Type_Info_Core = "type_info_core",
	.Type_Info_Underlying = "type_info_underlying",
	.Type_Info_Base_Without_Enum = "type_info_base_without_enum",
	.Type_Info_Of = "__type_info_of",
	.Typeid_Base = "typeid_base",
	.Typeid_Core = "typeid_core",
	.Typeid_Base_Without_Enum = "typeid_base_without_enum",
	.Typeid_Underlying = "typeid_underlying",
	.Abs_Complex32 = "abs_complex32",
	.Abs_Complex64 = "abs_complex64",
	.Abs_Complex128 = "abs_complex128",
	.Abs_Quaternion64 = "abs_quaternion64",
	.Abs_Quaternion128 = "abs_quaternion128",
	.Abs_Quaternion256 = "abs_quaternion256",
	.CString_Len = "cstring_len",
	.CString16_Len = "cstring16_len",
	.CString_To_String = "cstring_to_string",
	.CString16_To_String16 = "cstring16_to_string16",
	.Map_Desired_Position = "map_desired_position",
	.Map_Probe_Distance = "map_probe_distance",
	.Dynamic_Map_Get = "__dynamic_map_get",
	.Modti3 = "modti3",
	.Divti3 = "divti3",
	.Umodti3 = "umodti3",
	.Udivti3 = "udivti3",
	.Gnu_H2f_Ieee = "gnu_h2f_ieee",
	.Extendhfsf2 = "extendhfsf2",
	.Truncsfhf2 = "truncsfhf2",
	.Truncdfhf2 = "truncdfhf2",
	.Gnu_F2h_Ieee = "gnu_f2h_ieee",
	.Type_Assertion_Check_With_Context = "type_assertion_check_with_context",
	.Type_Assertion_Check2_With_Context = "type_assertion_check2_with_context",
	.Type_Assertion_Check_Contextless = "type_assertion_check_contextless",
	.Type_Assertion_Check2_Contextless = "type_assertion_check2_contextless",
}

@(private="package", require_results)
retained_runtime_entity :: proc(input: Retained_Check_Input, identity: Retained_Runtime_Entity) -> (Symbol_ID, Error) {
	if input.checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if identity <= .Invalid || int(identity) >= len(RETAINED_RUNTIME_NAMES) {return 0, .Invalid_Kind}
	if input.runtime_scope == 0 {return 0, .Unresolved}
	if u64(input.runtime_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(input.runtime_scope) - 1].kind != .Package {return 0, .Invalid_Scope}
	names := RETAINED_RUNTIME_NAMES
	name := names[identity]
	symbol := Symbol_ID(0)
	for info, index in artifact.symbols {
		if info.scope != input.runtime_scope || member_name(artifact, info) != name {continue}
		if symbol != 0 {return 0, .Invalid_Value}
		symbol = Symbol_ID(index + 1)
	}
	if symbol == 0 {return 0, .Unresolved}
	kind := artifact.symbols[int(symbol) - 1].kind
	is_type := identity <= .Type_Info_Fixed_Capacity_Dynamic_Array
	if kind != .Constant && ((is_type && kind != .Type_Name) || (!is_type && kind != .Procedure)) {
		return 0, .Invalid_Kind
	}
	return symbol, .None
}

@(private="package", require_results)
retained_runtime_type :: proc(input: Retained_Check_Input, identity: Retained_Runtime_Entity) -> (Type_ID, Error) {
	if identity <= .Invalid || identity > .Type_Info_Fixed_Capacity_Dynamic_Array {return 0, .Invalid_Kind}
	symbol, error := retained_runtime_entity(input, identity)
	if error != .None {return 0, error}
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	info, info_error := symbol_info(artifact, symbol)
	if info_error != .None {return 0, info_error}
	if info.kind != .Type_Name || info.type == 0 {return 0, .Unresolved}
	_, type_error := type_info(artifact, info.type)
	if type_error != .None {return 0, type_error}
	return info.type, .None
}
