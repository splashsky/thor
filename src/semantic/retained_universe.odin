package semantic

import "../target"

@(private="package")
Retained_Universe_Binding :: struct {
	symbol: Symbol_ID,
	operand: Retained_Operand,
}

@(private="package")
Retained_Universe_Type :: struct {
	name: string,
	kind: target.Basic_Kind,
}

@(private="package")
RETAINED_UNIVERSE_TYPES :: [?]Retained_Universe_Type{
	{"bool", .Bool}, {"b8", .B8}, {"b16", .B16}, {"b32", .B32}, {"b64", .B64},
	{"i8", .I8}, {"u8", .U8}, {"byte", .Byte},
	{"i16", .I16}, {"u16", .U16}, {"i32", .I32}, {"u32", .U32},
	{"i64", .I64}, {"u64", .U64}, {"i128", .I128}, {"u128", .U128}, {"rune", .Rune},
	{"int", .Int}, {"uint", .Uint}, {"uintptr", .Uintptr},
	{"f16", .F16}, {"f32", .F32}, {"f64", .F64},
	{"complex32", .Complex32}, {"complex64", .Complex64}, {"complex128", .Complex128},
	{"quaternion64", .Quaternion64}, {"quaternion128", .Quaternion128}, {"quaternion256", .Quaternion256},
	{"rawptr", .Rawptr}, {"string", .String}, {"cstring", .CString},
	{"string16", .String16}, {"cstring16", .CString16}, {"any", .Any}, {"typeid", .Typeid},
	{"i16le", .I16le}, {"u16le", .U16le}, {"i32le", .I32le}, {"u32le", .U32le},
	{"i64le", .I64le}, {"u64le", .U64le}, {"i128le", .I128le}, {"u128le", .U128le},
	{"i16be", .I16be}, {"u16be", .U16be}, {"i32be", .I32be}, {"u32be", .U32be},
	{"i64be", .I64be}, {"u64be", .U64be}, {"i128be", .I128be}, {"u128be", .U128be},
	{"f16le", .F16le}, {"f32le", .F32le}, {"f64le", .F64le},
	{"f16be", .F16be}, {"f32be", .F32be}, {"f64be", .F64be},
}

@(private="package")
Retained_Universe_Builtin :: struct {
	name: string,
	kind: Builtin_Kind,
}

@(private="package")
RETAINED_UNIVERSE_BUILTINS :: [?]Retained_Universe_Builtin{
	{"len", .Len}, {"cap", .Cap},
	{"size_of", .Size_Of}, {"align_of", .Align_Of}, {"offset_of", .Offset_Of},
	{"offset_of_by_string", .Offset_Of_By_String}, {"type_of", .Type_Of},
	{"type_info_of", .Type_Info_Of}, {"typeid_of", .Typeid_Of}, {"swizzle", .Swizzle},
	{"complex", .Complex}, {"quaternion", .Quaternion}, {"real", .Real}, {"imag", .Imag},
	{"jmag", .Jmag}, {"kmag", .Kmag}, {"conj", .Conj},
	{"expand_values", .Expand_Values}, {"expand_to_tuple", .Expand_Values},
	{"compress_values", .Compress_Values}, {"min", .Min}, {"max", .Max},
	{"abs", .Abs}, {"clamp", .Clamp}, {"soa_zip", .SOA_Zip}, {"soa_unzip", .SOA_Unzip},
	{"unreachable", .Unreachable}, {"raw_data", .Raw_Data},
}

@(private="package", require_results)
retained_universe_add :: proc(data: ^Retained_Checker_Data, name: string, kind: Symbol_Kind, operand: Retained_Operand) -> (Symbol_ID, Error) {
	if len(data.universe) == max(int) {return 0, .Too_Large}
	if reserve(&data.universe, len(data.universe) + 1) != nil {return 0, .Allocation_Failed}
	symbol, error := artifact_symbol(data.artifact, name, data.universe_scope, kind, operand.type, false, {})
	if error != .None {return 0, error}
	value := operand
	value.symbol = symbol
	append(&data.universe, Retained_Universe_Binding{symbol, value})
	return symbol, .None
}

@(private="package", require_results)
retained_universe_constant :: proc(data: ^Retained_Checker_Data, name: string, type: Type_ID, value: Exact_Value) -> Error {
	symbol, add_error := retained_universe_add(data, name, .Constant, {mode = .Constant, type = type})
	if add_error != .None {return add_error}
	exact, exact_error := retained_store_exact(data, symbol, value)
	if exact_error != .None {return exact_error}
	data.universe[len(data.universe) - 1].operand.exact = exact
	return .None
}

@(require_results)
retained_initialize_universe :: proc(checker: Retained_Checker, scope: Scope_ID, description: target.Description, options: Check_Options) -> Error {
	if checker == nil {return .Invalid_Value}
	if !target.valid_description(description) {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(scope) - 1].kind != .Universe {
		return .Invalid_Scope
	}
	if data.universe_scope != 0 {return .Invalid_Value}
	for symbol in artifact.symbols {
		if symbol.scope == scope {return .Invalid_Value}
	}
	data.universe_scope = scope
	for entry in RETAINED_UNIVERSE_TYPES {
		type, error := retained_typed_basic(data.artifact, entry.kind)
		if error != .None {return error}
		_, add_error := retained_universe_add(data, entry.name, .Type_Name, {mode = .Type, type = type})
		if add_error != .None {return add_error}
	}
	bool_type, bool_error := retained_untyped_basic(data.artifact, .Bool)
	if bool_error != .None {return bool_error}
	for value in ([2]bool{true, false}) {
		name := "true" if value else "false"
		constant_error := retained_universe_constant(data, name, bool_type, exact_bool(value))
		if constant_error != .None {return constant_error}
	}
	entry_error := retained_universe_constant(data, "ODIN_NO_ENTRY_POINT", bool_type, exact_bool(options.no_entry_point))
	if entry_error != .None {return entry_error}
	rtti_error := retained_universe_constant(data, "ODIN_NO_RTTI", bool_type, exact_bool(options.no_rtti))
	if rtti_error != .None {return rtti_error}
	string_type, string_error := retained_untyped_basic(data.artifact, .String)
	if string_error != .None {return string_error}
	os_error := retained_universe_constant(data, "ODIN_OS_STRING", string_type, exact_string(description.operating_system))
	if os_error != .None {return os_error}
	arch_error := retained_universe_constant(data, "ODIN_ARCH_STRING", string_type, exact_string(description.architecture))
	if arch_error != .None {return arch_error}
	endian := "little" if description.byte_order == .Little else "big"
	endian_error := retained_universe_constant(data, "ODIN_ENDIAN_STRING", string_type, exact_string(endian))
	if endian_error != .None {return endian_error}
	nil_type, nil_error := retained_untyped_basic(data.artifact, .Nil)
	if nil_error != .None {return nil_error}
	_, add_error := retained_universe_add(data, "nil", .Nil, {mode = .Value, type = nil_type})
	if add_error != .None {return add_error}
	for entry in RETAINED_UNIVERSE_BUILTINS {
		_, builtin_error := retained_universe_add(data, entry.name, .Builtin, {
			mode = .Builtin, builtin = Builtin_ID(entry.kind),
		})
		if builtin_error != .None {return builtin_error}
	}
	return .None
}

@(private="package", require_results)
retained_universe_operand :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, error := artifact_data(data.artifact)
	if error != .None {return {}, error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	for binding in data.universe {
		if binding.symbol == symbol {return binding.operand, .None}
	}
	return {}, .Unresolved
}
