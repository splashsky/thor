package semantic

import "../target"

@(private="package")
Retained_Intrinsic_Binding :: struct {
	symbol: Symbol_ID,
	builtin: Builtin_ID,
	type: Type_ID,
}

@(private="package")
RETAINED_ATOMIC_ORDER_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Relaxed", ""}, {"Consume", ""}, {"Acquire", ""},
	{"Release", ""}, {"Acq_Rel", ""}, {"Seq_Cst", ""},
}

@(private="package")
RETAINED_FAST_MATH_FIELDS :: [?]Retained_Target_Enum_Field{
	{"Allow_Reassoc", ""}, {"No_NaNs", ""}, {"No_Infs", ""}, {"No_Signed_Zeros", ""},
	{"Allow_Reciprocal", ""}, {"Allow_Contract", ""}, {"Approx_Func", ""},
}

Retained_Intrinsics_Field :: struct {
	name: string,
	type: target.Basic_Kind,
}

Retained_Intrinsics_Metadata :: struct {
	target_known: bool,
	description: target.Description,
	atomic_memory_order_known: bool,
	fast_math_known: bool,
	c_va_list_fields: []Retained_Intrinsics_Field,
}

@(require_results)
retained_initialize_intrinsics :: proc(checker: Retained_Checker, scope: Scope_ID, metadata := Retained_Intrinsics_Metadata{}) -> Error {
	if checker == nil {return .Invalid_Value}
	if (metadata.atomic_memory_order_known || metadata.fast_math_known || metadata.c_va_list_fields != nil) && !metadata.target_known ||
	   metadata.target_known && !target.valid_description(metadata.description) {return .Invalid_Value}
	if metadata.c_va_list_fields != nil && len(metadata.c_va_list_fields) == 0 {return .Invalid_Value}
	for field, i in metadata.c_va_list_fields {
		if field.name == "" || field.type <= .Invalid || field.type > .F64be {return .Invalid_Value}
		layout := target.basic_layout(metadata.description, field.type)
		if layout.size == 0 || layout.align == 0 {return .Invalid_Value}
		if field.name != "_" {
			for previous in metadata.c_va_list_fields[:i] {
				if previous.name == field.name {return .Invalid_Value}
			}
		}
	}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if scope == 0 || u64(scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(scope) - 1].kind != .Package ||
	   data.universe_scope == 0 || artifact.scopes[int(scope) - 1].parent != data.universe_scope {
		return .Invalid_Scope
	}
	if data.intrinsics_scope != 0 {return .Invalid_Value}
	for symbol in artifact.symbols {
		if symbol.scope == scope {return .Invalid_Value}
	}
	data.intrinsics_scope = scope
	intrinsics := RETAINED_INTRINSICS
	ordered: [len(RETAINED_INTRINSICS)]Builtin_Kind
	count := 0
	for entry, kind in intrinsics {
		if entry.order == 0 {continue}
		ordered[entry.order - 1] = kind
		count += 1
	}
	for kind in ordered[:count] {
		entry := intrinsics[kind]
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		symbol, symbol_error := artifact_symbol(data.artifact, entry.name, scope, .Builtin, 0, false, {})
		if symbol_error != .None {return symbol_error}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, Builtin_ID(kind), 0})
	}
	for entry in RETAINED_INTRINSICS[.Invalid].reserved {
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		symbol, symbol_error := artifact_symbol(data.artifact, entry.name, scope, .Builtin, 0, false, {})
		if symbol_error != .None {return symbol_error}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, Builtin_ID(0x8000_0000 + entry.index), 0})
	}
	if metadata.atomic_memory_order_known {
		fields := RETAINED_ATOMIC_ORDER_FIELDS
		type, symbol, error := retained_universe_named_enum(data, metadata.description, scope, "Atomic_Memory_Order", fields[:])
		if error != .None {return error}
		data.intrinsic_atomic_order_symbol = symbol
		data.intrinsic_atomic_order_type = type
	}
	if metadata.fast_math_known {
		fields := RETAINED_FAST_MATH_FIELDS
		flag, symbol, error := retained_universe_named_enum(data, metadata.description, scope, "Fast_Math_Flag", fields[:], 0, .U8)
		if error != .None {return error}
		backing, backing_error := retained_typed_basic(data.artifact, .U32)
		if backing_error != .None {return backing_error}
		set, set_error := retained_enum_bit_set(data.artifact, flag, backing, metadata.description, data.allocator)
		if set_error != .None {return set_error}
		named_set, named_error := artifact_distinct(data.artifact, set)
		if named_error != .None {return named_error}
		set_symbol, symbol_error := artifact_symbol(data.artifact, "Fast_Math_Flags", scope, .Type_Name, named_set, false, {})
		if symbol_error != .None {return symbol_error}
		if len(data.intrinsics) > max(int) - 2 {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 2) != nil {return .Allocation_Failed}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, 0, flag})
		append(&data.intrinsics, Retained_Intrinsic_Binding{set_symbol, 0, named_set})
	}
	if metadata.c_va_list_fields != nil {
		members, member_error := artifact_scope(data.artifact, 0, .Block)
		if member_error != .None {return member_error}
		for field in metadata.c_va_list_fields {
			field_type, type_error := retained_typed_basic(data.artifact, field.type)
			if type_error != .None {return type_error}
			_, symbol_error := artifact_symbol(data.artifact, field.name, members, .Variable, field_type, false, {})
			if symbol_error != .None {return symbol_error}
		}
		record, record_error := retained_struct_type(data.artifact, members)
		if record_error != .None {return record_error}
		named, named_error := artifact_distinct(data.artifact, record)
		if named_error != .None {return named_error}
		symbol, symbol_error := artifact_symbol(data.artifact, "c_va_list", scope, .Type_Name, named, false, {})
		if symbol_error != .None {return symbol_error}
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, 0, named})
	}
	for name in ([?]string{
		"Atomic_Memory_Order", "Fast_Math_Flag", "Fast_Math_Flags", "objc_object",
		"objc_selector", "objc_class", "objc_ivar", "objc_instancetype", "c_va_list",
	}) {
		if scope_member(artifact, scope, name, false) != 0 {continue}
		_, symbol_error := artifact_symbol(data.artifact, name, scope, .Type_Name, 0, false, {})
		if symbol_error != .None {return symbol_error}
	}
	return .None
}

@(require_results)
retained_intrinsics_atomic_memory_order :: proc(checker: Retained_Checker) -> (Symbol_ID, Type_ID, Error) {
	if checker == nil {return 0, 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	if data.intrinsic_atomic_order_symbol == 0 {return 0, 0, .Unresolved}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, 0, artifact_error}
	symbol := data.intrinsic_atomic_order_symbol
	type := data.intrinsic_atomic_order_type
	if u64(symbol) > u64(len(artifact.symbols)) || type == 0 || u64(type) > u64(len(artifact.types)) {
		return 0, 0, .Invalid_Value
	}
	info := artifact.symbols[int(symbol) - 1]
	if info.scope != data.intrinsics_scope || info.kind != .Type_Name || info.type != type {
		return 0, 0, .Invalid_Value
	}
	for other, i in artifact.symbols {
		if Symbol_ID(i + 1) != symbol && other.scope == info.scope && member_name(artifact, other) == "Atomic_Memory_Order" {
			return 0, 0, .Invalid_Value
		}
	}
	return symbol, type, .None
}

@(private="package", require_results)
retained_intrinsics_operand :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	if checker == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	if symbol == data.intrinsic_atomic_order_symbol {
		_, type, order_error := retained_intrinsics_atomic_memory_order(checker)
		if order_error != .None {return {}, order_error}
		return {mode = .Type, symbol = symbol, type = type}, .None
	}
	for binding in data.intrinsics {
		if binding.symbol == symbol {
			if binding.type != 0 {
				info := artifact.symbols[int(symbol) - 1]
				if info.scope != data.intrinsics_scope || info.kind != .Type_Name || info.type != binding.type {
					return {}, .Invalid_Value
				}
				name := member_name(artifact, info)
				for other, i in artifact.symbols {
					if Symbol_ID(i + 1) != symbol && other.scope == info.scope && member_name(artifact, other) == name {
						return {}, .Invalid_Value
					}
				}
				return {mode = .Type, symbol = symbol, type = binding.type}, .None
			}
			return {mode = .Builtin, symbol = symbol, builtin = binding.builtin}, .None
		}
	}
	return {}, .Unresolved
}
