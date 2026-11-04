package semantic

import "../source"
import "../target"

@(private="package")
Retained_Universe_Binding :: struct {
	symbol: Symbol_ID,
	operand: Retained_Operand,
	declaration: Symbol_ID,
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

@(private="package")
RETAINED_REFERENCE_CONSTANT_NAMES :: [?]string{
	"nil", "true", "false",
	"ODIN_ARCH", "ODIN_ARCH_STRING", "ODIN_BEDROCK", "ODIN_BUILD_MODE", "ODIN_BUILD_PROJECT_NAME",
	"ODIN_COMPILE_TIMESTAMP", "ODIN_DEBUG", "ODIN_DEFAULT_CALLING_CONVENTION",
	"ODIN_DEFAULT_TO_NIL_ALLOCATOR", "ODIN_DEFAULT_TO_PANIC_ALLOCATOR", "ODIN_DISABLE_ASSERT",
	"ODIN_ENDIAN", "ODIN_ENDIAN_STRING", "ODIN_ERROR_POS_STYLE", "ODIN_FOREIGN_ERROR_PROCEDURES",
	"ODIN_MICROARCH_STRING", "ODIN_MINIMUM_OS_VERSION", "ODIN_NO_BOUNDS_CHECK", "ODIN_NO_CRT",
	"ODIN_NO_ENTRY_POINT", "ODIN_NO_RTTI", "ODIN_NO_TYPE_ASSERT", "ODIN_OPTIMIZATION_MODE",
	"ODIN_OS", "ODIN_OS_STRING", "ODIN_PLATFORM_SUBTARGET", "ODIN_ROOT", "ODIN_SANITIZER_FLAGS",
	"ODIN_TEST", "ODIN_USE_SEPARATE_MODULES", "ODIN_VALGRIND_SUPPORT", "ODIN_VENDOR",
	"ODIN_VERSION", "ODIN_VERSION_HASH", "ODIN_WINDOWS_SUBSYSTEM", "ODIN_WINDOWS_SUBSYSTEM_STRING",
	"__ODIN_LLVM_F16_SUPPORTED",
}

@(private="package")
retained_universe_bedrock_excludes :: proc(kind: target.Basic_Kind) -> bool {
	#partial switch kind {
	case .I128, .U128, .I128le, .U128le, .I128be, .U128be:
		return true
	}
	return false
}

@(private="package")
Retained_Target_Enum_Field :: struct {
	name, target_name: string,
}

// Field order is the language enum value, not a host platform identifier.
@(private="package")
RETAINED_TARGET_OS_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Unknown", ""}, {"Windows", "windows"}, {"Darwin", "darwin"}, {"Linux", "linux"},
	{"FreeBSD", "freebsd"}, {"OpenBSD", "openbsd"}, {"NetBSD", "netbsd"},
	{"WASI", "wasi"}, {"JS", "js"}, {"Orca", "orca"}, {"Freestanding", "freestanding"},
}

@(private="package")
RETAINED_TARGET_ARCH_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Unknown", ""}, {"amd64", "amd64"}, {"i386", "i386"}, {"arm32", "arm32"},
	{"arm64", "arm64"}, {"wasm32", "wasm32"}, {"wasm64p32", "wasm64p32"}, {"riscv64", "riscv64"},
}

@(private="package")
RETAINED_TARGET_ENDIAN_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Little", "little"}, {"Big", "big"},
}

@(private="package")
RETAINED_CALLING_CONVENTION_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Invalid", ""}, {"Odin", ""}, {"Contextless", ""}, {"CDecl", ""},
	{"Std_Call", ""}, {"Fast_Call", ""}, {"None", ""}, {"Naked", ""},
	{"_", ""}, {"Win64", ""}, {"SysV", ""}, {"PreserveNone", ""},
	{"PreserveMost", ""}, {"PreserveAll", ""},
}

@(private="package")
RETAINED_BUILD_MODE_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Executable", "Executable"}, {"Dynamic", "Dynamic"}, {"Static", "Static"},
	{"Object", "Object"}, {"Assembly", "Assembly"}, {"LLVM_IR", "LLVM_IR"},
}

@(private="package")
RETAINED_SANITIZER_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Address", ""}, {"Memory", ""}, {"Thread", ""},
}

@(private="package")
RETAINED_SUBTARGET_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Default", "Default"}, {"iPhone", "iPhone"}, {"iPhoneSimulator", "iPhoneSimulator"},
	{"Android", "Android"}, {"Playdate", "Playdate"},
}

@(private="package")
RETAINED_ERROR_POS_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Default", "Default"}, {"Unix", "Unix"},
}

@(private="package")
RETAINED_OPTIMIZATION_FIELDS :: [?]Retained_Target_Enum_Field{
	{"None", "None"}, {"Minimal", "Minimal"}, {"Size", "Size"},
	{"Speed", "Speed"}, {"Aggressive", "Aggressive"},
}

@(private="package")
RETAINED_SUBSYSTEM_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Unknown", "Unknown"}, {"Boot_Application", ""}, {"Console", "Console"},
	{"EFI_Application", ""}, {"EFI_Boot_Service_Driver", ""}, {"EFI_Rom", ""},
	{"EFI_Runtime_Driver", ""}, {"Native", ""}, {"Posix", ""}, {"Windows", "Windows"},
	{"Windows_CE", ""},
}

@(private="package", require_results)
retained_universe_add :: proc(data: ^Retained_Checker_Data, name: string, kind: Symbol_Kind, operand: Retained_Operand) -> (Symbol_ID, Error) {
	if len(data.universe) == max(int) {return 0, .Too_Large}
	if reserve(&data.universe, len(data.universe) + 1) != nil {return 0, .Allocation_Failed}
	symbol, error := artifact_symbol(data.artifact, name, data.universe_scope, kind, operand.type, false, {})
	if error != .None {return 0, error}
	value := operand
	value.symbol = symbol
	append(&data.universe, Retained_Universe_Binding{symbol = symbol, operand = value})
	return symbol, .None
}

@(private="package", require_results)
retained_universe_add_declaration :: proc(checker: Retained_Checker, symbol: Symbol_ID, snapshot: source.Snapshot) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if data.universe_scope == 0 || symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {
		return .Invalid_Symbol
	}
	for binding in data.universe {
		if binding.declaration == symbol {return .None}
	}
	original := artifact.symbols[int(symbol) - 1]
	if original.kind != .Constant && original.kind != .Procedure {return .None}
	view, view_error := source.view(snapshot)
	if view_error != .None || original.span.file != view.file ||
	   original.span.end < original.span.start || original.span.end > u64(len(view.text)) {
		return .Invalid_Value
	}
	name := view.text[int(original.span.start):int(original.span.end)]
	if is_blank(name) {return .None}
	if len(data.universe) == max(int) {return .Too_Large}
	if reserve(&data.universe, len(data.universe) + 1) != nil {return .Allocation_Failed}
	alias, alias_error := artifact_symbol(data.artifact, name, data.universe_scope, original.kind, 0, false, original.span)
	if alias_error != .None {return alias_error}
	append(&data.universe, Retained_Universe_Binding{symbol = alias, declaration = symbol})
	return .None
}

@(private="package")
retained_universe_declaration :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID) -> Symbol_ID {
	for binding in data.universe {
		if binding.symbol == symbol && binding.declaration != 0 {return binding.declaration}
	}
	return symbol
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

@(private="package", require_results)
retained_universe_integer :: proc(data: ^Retained_Checker_Data, name: string, value: i64) -> Error {
	type, type_error := retained_untyped_basic(data.artifact, .Integer)
	if type_error != .None {return type_error}
	digits: [32]u8
	text := render_i64(value, digits[:])
	if len(text) == 0 {return .Too_Large}
	return retained_universe_constant(data, name, type, {kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}})
}

@(private="package", require_results)
retained_universe_named_enum :: proc(data: ^Retained_Checker_Data, description: target.Description, scope: Scope_ID, type_name: string, fields: []Retained_Target_Enum_Field, start: i64 = 0, base_kind := target.Basic_Kind.Int) -> (Type_ID, Symbol_ID, Error) {
	members, scope_error := artifact_scope(data.artifact, 0, .Block)
	if scope_error != .None {return 0, 0, scope_error}
	base, base_error := retained_typed_basic(data.artifact, base_kind)
	if base_error != .None {return 0, 0, base_error}
	enum_type, enum_error := retained_enum_type(data.artifact, members, base, description)
	if enum_error != .None {return 0, 0, enum_error}
	named, named_error := artifact_distinct(data.artifact, enum_type)
	if named_error != .None {return 0, 0, named_error}
	symbol, type_error := artifact_symbol(data.artifact, type_name, scope, .Type_Name, named, false, {})
	if type_error != .None {return 0, 0, type_error}
	for field, i in fields {
		digits: [32]u8
		text := render_i64(i64(i) + start, digits[:])
		if len(text) == 0 {return 0, 0, .Too_Large}
		value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		_, add_error := retained_enum_add_synthetic(data.artifact, enum_type, named, field.name, value, {}, description, data.allocator)
		if add_error != .None {return 0, 0, add_error}
	}
	if finish_error := retained_enum_finish(data.artifact, enum_type); finish_error != .None {return 0, 0, finish_error}
	return named, symbol, .None
}

@(private="package", require_results)
retained_universe_target_enum :: proc(data: ^Retained_Checker_Data, description: target.Description, type_name, constant_name, selected: string, fields: []Retained_Target_Enum_Field, start: i64 = 0) -> Error {
	if len(selected) == 0 {return .Invalid_Value}
	selected_value := -1
	for field, i in fields {
		if field.target_name != selected {continue}
		if selected_value >= 0 {return .Invalid_Value}
		selected_value = i
	}
	if selected_value < 0 {return .Invalid_Value}
	names, names_error := artifact_scope(data.artifact, 0, .Block)
	if names_error != .None {return names_error}
	named, _, enum_error := retained_universe_named_enum(data, description, names, type_name, fields, start)
	if enum_error != .None {return enum_error}
	digits: [32]u8
	text := render_i64(i64(selected_value) + start, digits[:])
	if len(text) == 0 {return .Too_Large}
	value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
	return retained_universe_constant(data, constant_name, named, value)
}

Retained_Build_Mode :: enum {
	Unknown,
	Executable,
	Dynamic,
	Static,
	Object,
	Assembly,
	LLVM_IR,
}

Retained_Platform_Subtarget :: enum {
	Unknown,
	Default,
	iPhone,
	iPhoneSimulator,
	Android,
	Playdate,
}

Retained_Error_Pos_Style :: enum {
	Unknown,
	Default,
	Unix,
}

Retained_Optimization_Mode :: enum {
	Unknown,
	None,
	Minimal,
	Size,
	Speed,
	Aggressive,
}

Retained_Windows_Subsystem :: enum {
	Unspecified,
	Unknown,
	Console,
	Windows,
}

Retained_Universe_Flag :: enum {
	Invalid,
	Debug,
	Disable_Assert,
	No_Bounds_Check,
	No_Type_Assert,
	No_CRT,
	Use_Separate_Modules,
	Test,
	Foreign_Error_Procedures,
	Valgrind_Support,
	LLVM_F16_Supported,
}

Retained_Universe_Flag_Value :: struct {
	flag: Retained_Universe_Flag,
	value: bool,
}

Retained_Universe_String :: enum {
	Invalid,
	Vendor,
	Version,
	Root,
	Build_Project_Name,
	Microarchitecture,
	Version_Hash,
}

Retained_Universe_String_Value :: struct {
	name: Retained_Universe_String,
	value: string,
}

@(private="package")
RETAINED_UNIVERSE_FLAG_NAMES :: [Retained_Universe_Flag]string{
	.Invalid = "",
	.Debug = "ODIN_DEBUG",
	.Disable_Assert = "ODIN_DISABLE_ASSERT",
	.No_Bounds_Check = "ODIN_NO_BOUNDS_CHECK",
	.No_Type_Assert = "ODIN_NO_TYPE_ASSERT",
	.No_CRT = "ODIN_NO_CRT",
	.Use_Separate_Modules = "ODIN_USE_SEPARATE_MODULES",
	.Test = "ODIN_TEST",
	.Foreign_Error_Procedures = "ODIN_FOREIGN_ERROR_PROCEDURES",
	.Valgrind_Support = "ODIN_VALGRIND_SUPPORT",
	.LLVM_F16_Supported = "__ODIN_LLVM_F16_SUPPORTED",
}

@(private="package")
RETAINED_UNIVERSE_STRING_NAMES :: [Retained_Universe_String]string{
	.Invalid = "",
	.Vendor = "ODIN_VENDOR",
	.Version = "ODIN_VERSION",
	.Root = "ODIN_ROOT",
	.Build_Project_Name = "ODIN_BUILD_PROJECT_NAME",
	.Microarchitecture = "ODIN_MICROARCH_STRING",
	.Version_Hash = "ODIN_VERSION_HASH",
}

Retained_Universe_Metadata :: struct {
	bedrock_known: bool,
	bedrock: bool,
	nil_allocator_known: bool,
	nil_allocator: bool,
	panic_allocator_known: bool,
	panic_allocator: bool,
	build_mode: Retained_Build_Mode,
	subtarget: Retained_Platform_Subtarget,
	error_pos_style: Retained_Error_Pos_Style,
	optimization: Retained_Optimization_Mode,
	windows_subsystem: Retained_Windows_Subsystem,
	flags: []Retained_Universe_Flag_Value,
	strings: []Retained_Universe_String_Value,
	sanitizer_known: bool,
	sanitizer_mask: u32,
	minimum_os_known: bool,
	minimum_os_version: i64,
	compile_timestamp_known: bool,
	compile_timestamp: i64,
}

@(require_results)
retained_reference_universe_names :: proc(metadata: Retained_Universe_Metadata, output: []string) -> (int, Error) {
	if !metadata.bedrock_known {
		if metadata.bedrock {return 0, .Invalid_Value}
		return 0, .Uncovered_Construct
	}
	count := len(RETAINED_UNIVERSE_BUILTINS) + len(RETAINED_REFERENCE_CONSTANT_NAMES)
	for entry in RETAINED_UNIVERSE_TYPES {
		if !metadata.bedrock || !retained_universe_bedrock_excludes(entry.kind) {count += 1}
	}
	if len(output) < count {return count, .Too_Small}
	next := 0
	for entry in RETAINED_UNIVERSE_TYPES {
		if metadata.bedrock && retained_universe_bedrock_excludes(entry.kind) {continue}
		output[next] = entry.name
		next += 1
	}
	for entry in RETAINED_UNIVERSE_BUILTINS {
		output[next] = entry.name
		next += 1
	}
	for name in RETAINED_REFERENCE_CONSTANT_NAMES {
		output[next] = name
		next += 1
	}
	return count, .None
}

@(require_results)
retained_initialize_universe :: proc(checker: Retained_Checker, scope: Scope_ID, description: target.Description, options: Check_Options, metadata := Retained_Universe_Metadata{}) -> Error {
	if checker == nil {return .Invalid_Value}
	if !metadata.bedrock_known && metadata.bedrock ||
	   !metadata.nil_allocator_known && metadata.nil_allocator ||
	   !metadata.panic_allocator_known && metadata.panic_allocator ||
	   !metadata.sanitizer_known && metadata.sanitizer_mask != 0 ||
	   !metadata.minimum_os_known && metadata.minimum_os_version != 0 ||
	   !metadata.compile_timestamp_known && metadata.compile_timestamp != 0 ||
	   metadata.sanitizer_mask > 7 {return .Invalid_Value}
	build_mode := ""
	switch metadata.build_mode {
	case .Unknown:
	case .Executable: build_mode = "Executable"
	case .Dynamic: build_mode = "Dynamic"
	case .Static: build_mode = "Static"
	case .Object: build_mode = "Object"
	case .Assembly: build_mode = "Assembly"
	case .LLVM_IR: build_mode = "LLVM_IR"
	case: return .Invalid_Value
	}
	subtarget := ""
	switch metadata.subtarget {
	case .Unknown:
	case .Default: subtarget = "Default"
	case .iPhone: subtarget = "iPhone"
	case .iPhoneSimulator: subtarget = "iPhoneSimulator"
	case .Android: subtarget = "Android"
	case .Playdate: subtarget = "Playdate"
	case: return .Invalid_Value
	}
	error_pos := ""
	switch metadata.error_pos_style {
	case .Unknown:
	case .Default: error_pos = "Default"
	case .Unix: error_pos = "Unix"
	case: return .Invalid_Value
	}
	optimization := ""
	switch metadata.optimization {
	case .Unknown:
	case .None: optimization = "None"
	case .Minimal: optimization = "Minimal"
	case .Size: optimization = "Size"
	case .Speed: optimization = "Speed"
	case .Aggressive: optimization = "Aggressive"
	case: return .Invalid_Value
	}
	subsystem, subsystem_string := "", ""
	switch metadata.windows_subsystem {
	case .Unspecified:
	case .Unknown: subsystem = "Unknown"
	case .Console: subsystem, subsystem_string = "Console", "CONSOLE"
	case .Windows: subsystem, subsystem_string = "Windows", "WINDOWS"
	case: return .Invalid_Value
	}
	for flag, i in metadata.flags {
		if flag.flag <= .Invalid || int(flag.flag) >= len(RETAINED_UNIVERSE_FLAG_NAMES) {return .Invalid_Value}
		for earlier in metadata.flags[:i] {
			if earlier.flag == flag.flag {return .Invalid_Value}
		}
	}
	for value, i in metadata.strings {
		if value.name <= .Invalid || int(value.name) >= len(RETAINED_UNIVERSE_STRING_NAMES) {return .Invalid_Value}
		for earlier in metadata.strings[:i] {
			if earlier.name == value.name {return .Invalid_Value}
		}
	}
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
		if retained_universe_bedrock_excludes(entry.kind) {
			if metadata.bedrock {continue}
			if !metadata.bedrock_known {
				_, add_error := retained_universe_add(data, entry.name, .Constant, {})
				if add_error != .None {return add_error}
				continue
			}
		}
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
	if metadata.minimum_os_known {
		error := retained_universe_integer(data, "ODIN_MINIMUM_OS_VERSION", metadata.minimum_os_version)
		if error != .None {return error}
	}
	if metadata.compile_timestamp_known {
		error := retained_universe_integer(data, "ODIN_COMPILE_TIMESTAMP", metadata.compile_timestamp)
		if error != .None {return error}
	}
	rtti_error := retained_universe_constant(data, "ODIN_NO_RTTI", bool_type, exact_bool(options.no_rtti))
	if rtti_error != .None {return rtti_error}
	if metadata.bedrock_known {
		bedrock_error := retained_universe_constant(data, "ODIN_BEDROCK", bool_type, exact_bool(metadata.bedrock))
		if bedrock_error != .None {return bedrock_error}
	}
	if metadata.nil_allocator_known {
		error := retained_universe_constant(data, "ODIN_DEFAULT_TO_NIL_ALLOCATOR", bool_type, exact_bool(metadata.nil_allocator))
		if error != .None {return error}
	}
	if metadata.panic_allocator_known {
		error := retained_universe_constant(data, "ODIN_DEFAULT_TO_PANIC_ALLOCATOR", bool_type, exact_bool(metadata.panic_allocator))
		if error != .None {return error}
	}
	flag_names := RETAINED_UNIVERSE_FLAG_NAMES
	for flag in metadata.flags {
		error := retained_universe_constant(data, flag_names[flag.flag], bool_type, exact_bool(flag.value))
		if error != .None {return error}
	}
	string_type, string_error := retained_untyped_basic(data.artifact, .String)
	if string_error != .None {return string_error}
	string_names := RETAINED_UNIVERSE_STRING_NAMES
	for value in metadata.strings {
		error := retained_universe_constant(data, string_names[value.name], string_type, exact_string(value.value))
		if error != .None {return error}
	}
	os_error := retained_universe_constant(data, "ODIN_OS_STRING", string_type, exact_string(description.operating_system))
	if os_error != .None {return os_error}
	arch_error := retained_universe_constant(data, "ODIN_ARCH_STRING", string_type, exact_string(description.architecture))
	if arch_error != .None {return arch_error}
	if metadata.windows_subsystem != .Unspecified {
		fields := RETAINED_SUBSYSTEM_FIELDS
		error := retained_universe_target_enum(data, description, "Odin_Windows_Subsystem_Type", "ODIN_WINDOWS_SUBSYSTEM", subsystem, fields[:])
		if error != .None {return error}
		error = retained_universe_constant(data, "ODIN_WINDOWS_SUBSYSTEM_STRING", string_type, exact_string(subsystem_string))
		if error != .None {return error}
	}
	endian := "little" if description.byte_order == .Little else "big"
	endian_error := retained_universe_constant(data, "ODIN_ENDIAN_STRING", string_type, exact_string(endian))
	if endian_error != .None {return endian_error}
	os_fields, arch_fields, endian_fields := RETAINED_TARGET_OS_FIELDS, RETAINED_TARGET_ARCH_FIELDS, RETAINED_TARGET_ENDIAN_FIELDS
	target_error := retained_universe_target_enum(data, description, "Odin_OS_Type", "ODIN_OS", description.operating_system, os_fields[:])
	if target_error != .None {return target_error}
	target_error = retained_universe_target_enum(data, description, "Odin_Arch_Type", "ODIN_ARCH", description.architecture, arch_fields[:])
	if target_error != .None {return target_error}
	target_error = retained_universe_target_enum(data, description, "Odin_Endian_Type", "ODIN_ENDIAN", endian, endian_fields[:])
	if target_error != .None {return target_error}
	convention_names, convention_names_error := artifact_scope(data.artifact, 0, .Block)
	if convention_names_error != .None {return convention_names_error}
	convention_fields := RETAINED_CALLING_CONVENTION_FIELDS
	convention_type, _, convention_error := retained_universe_named_enum(
		data, description, convention_names, "Odin_Calling_Convention", convention_fields[:], 0, .U8,
	)
	if convention_error != .None {return convention_error}
	convention_value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
	if convention_error = retained_universe_constant(data, "ODIN_DEFAULT_CALLING_CONVENTION", convention_type, convention_value); convention_error != .None {
		return convention_error
	}
	if metadata.build_mode != .Unknown {
		fields := RETAINED_BUILD_MODE_FIELDS
		build_error := retained_universe_target_enum(data, description, "Odin_Build_Mode_Type", "ODIN_BUILD_MODE", build_mode, fields[:])
		if build_error != .None {return build_error}
	}
	if metadata.subtarget != .Unknown {
		fields := RETAINED_SUBTARGET_FIELDS
		error := retained_universe_target_enum(data, description, "Odin_Platform_Subtarget_Type", "ODIN_PLATFORM_SUBTARGET", subtarget, fields[:])
		if error != .None {return error}
	}
	if metadata.error_pos_style != .Unknown {
		fields := RETAINED_ERROR_POS_FIELDS
		error := retained_universe_target_enum(data, description, "Odin_Error_Pos_Style_Type", "ODIN_ERROR_POS_STYLE", error_pos, fields[:])
		if error != .None {return error}
	}
	if metadata.optimization != .Unknown {
		fields := RETAINED_OPTIMIZATION_FIELDS
		error := retained_universe_target_enum(data, description, "Odin_Optimization_Mode", "ODIN_OPTIMIZATION_MODE", optimization, fields[:], -1)
		if error != .None {return error}
	}
	if metadata.sanitizer_known {
		names, names_error := artifact_scope(data.artifact, 0, .Block)
		if names_error != .None {return names_error}
		fields := RETAINED_SANITIZER_FIELDS
		element, _, enum_error := retained_universe_named_enum(data, description, names, "Odin_Sanitizer_Flag", fields[:])
		if enum_error != .None {return enum_error}
		backing, backing_error := retained_typed_basic(data.artifact, .U32)
		if backing_error != .None {return backing_error}
		set, set_error := retained_enum_bit_set(data.artifact, element, backing, description, data.allocator)
		if set_error != .None {return set_error}
		named, named_error := artifact_distinct(data.artifact, set)
		if named_error != .None {return named_error}
		_, name_error := artifact_symbol(data.artifact, "Odin_Sanitizer_Flags", names, .Type_Name, named, false, {})
		if name_error != .None {return name_error}
		digits: [32]u8
		text := render_u64(u64(metadata.sanitizer_mask), digits[:])
		if len(text) == 0 {return .Too_Large}
		value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		constant_error := retained_universe_constant(data, "ODIN_SANITIZER_FLAGS", named, value)
		if constant_error != .None {return constant_error}
	}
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
	for name in RETAINED_REFERENCE_CONSTANT_NAMES {
		if scope_member(artifact, scope, name, false) != 0 {continue}
		_, unknown_error := retained_universe_add(data, name, .Constant, {})
		if unknown_error != .None {return unknown_error}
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
		if binding.symbol == symbol && binding.declaration == 0 {
			if binding.operand.mode == .Invalid {return {}, .Unresolved}
			return binding.operand, .None
		}
	}
	return {}, .Unresolved
}
