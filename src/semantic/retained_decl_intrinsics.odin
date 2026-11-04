package semantic

import "../target"

@(private="package")
Retained_Intrinsic_Binding :: struct {
	symbol: Symbol_ID,
	builtin: Builtin_ID,
	type: Type_ID,
}

@(private="package")
RETAINED_INTRINSICS :: [?]Retained_Universe_Builtin{
	{"mem_copy", .Intrinsic_Mem_Copy},
	{"mem_copy_non_overlapping", .Intrinsic_Mem_Copy_Non_Overlapping},
	{"mem_zero", .Intrinsic_Mem_Zero},
	{"trap", .Intrinsic_Trap},
	{"byte_swap", .Intrinsic_Byte_Swap},
	{"count_ones", .Intrinsic_Count_Ones},
	{"count_zeros", .Intrinsic_Count_Zeros},
	{"count_trailing_zeros", .Intrinsic_Count_Trailing_Zeros},
	{"count_leading_zeros", .Intrinsic_Count_Leading_Zeros},
	{"count_trailing_ones", .Intrinsic_Count_Trailing_Ones},
	{"count_leading_ones", .Intrinsic_Count_Leading_Ones},
	{"reverse_bits", .Intrinsic_Reverse_Bits},
	{"unaligned_load", .Intrinsic_Unaligned_Load},
	{"unaligned_store", .Intrinsic_Unaligned_Store},
	{"simd_add", .Intrinsic_SIMD_Add},
	{"simd_lanes_ne", .Intrinsic_SIMD_Lanes_Ne},
	{"simd_reduce_or", .Intrinsic_SIMD_Reduce_Or},
	{"simd_reduce_min", .Intrinsic_SIMD_Reduce_Min},
	{"simd_reduce_max", .Intrinsic_SIMD_Reduce_Max},
	{"simd_bit_xor", .Intrinsic_SIMD_Bit_Xor},
	{"simd_shl", .Intrinsic_SIMD_Shl},
	{"simd_shr", .Intrinsic_SIMD_Shr},
	{"has_target_feature", .Intrinsic_Has_Target_Feature},
	{"is_package_imported", .Intrinsic_Is_Package_Imported},
	{"overflow_add", .Intrinsic_Overflow_Add},
	{"overflow_sub", .Intrinsic_Overflow_Sub},
	{"overflow_mul", .Intrinsic_Overflow_Mul},
	{"type_is_array", .Intrinsic_Type_Is_Array},
	{"type_is_comparable", .Intrinsic_Type_Is_Comparable},
	{"type_is_enum", .Intrinsic_Type_Is_Enum},
	{"type_is_float", .Intrinsic_Type_Is_Float},
	{"type_is_numeric", .Intrinsic_Type_Is_Numeric},
	{"type_is_ordered", .Intrinsic_Type_Is_Ordered},
	{"type_is_ordered_numeric", .Intrinsic_Type_Is_Ordered_Numeric},
	{"type_struct_field_count", .Intrinsic_Type_Struct_Field_Count},
	{"type_map_cell_info", .Intrinsic_Type_Map_Cell_Info},
	{"type_map_info", .Intrinsic_Type_Map_Info},
	{"type_is_internally_pointer_like", .Intrinsic_Type_Is_Internally_Pointer_Like},
	{"type_is_unsigned", .Intrinsic_Type_Is_Unsigned},
	{"type_bit_set_underlying_type", .Intrinsic_Type_Bit_Set_Underlying_Type},
	{"type_field_type", .Intrinsic_Type_Field_Type},
	{"type_has_field", .Intrinsic_Type_Has_Field},
	{"type_is_integer", .Intrinsic_Type_Is_Integer},
	{"type_is_proc", .Intrinsic_Type_Is_Proc},
	{"atomic_exchange_explicit", .Intrinsic_Atomic_Exchange_Explicit},
	{"atomic_compare_exchange_weak_explicit", .Intrinsic_Atomic_Compare_Exchange_Weak_Explicit},
	{"atomic_load", .Intrinsic_Atomic_Load},
	{"sqrt", .Intrinsic_Sqrt},
	{"mem_zero_volatile", .Intrinsic_Mem_Zero_Volatile},
	{"simd_sub", .Intrinsic_SIMD_Sub},
	{"simd_mul", .Intrinsic_SIMD_Mul},
	{"simd_div", .Intrinsic_SIMD_Div},
	{"simd_min", .Intrinsic_SIMD_Min},
	{"simd_max", .Intrinsic_SIMD_Max},
	{"simd_pairwise_add", .Intrinsic_SIMD_Pairwise_Add},
	{"simd_pairwise_sub", .Intrinsic_SIMD_Pairwise_Sub},
	{"simd_lanes_eq", .Intrinsic_SIMD_Lanes_Eq},
	{"simd_lanes_lt", .Intrinsic_SIMD_Lanes_Lt},
	{"simd_lanes_le", .Intrinsic_SIMD_Lanes_Le},
	{"simd_lanes_gt", .Intrinsic_SIMD_Lanes_Gt},
	{"simd_lanes_ge", .Intrinsic_SIMD_Lanes_Ge},
	{"simd_reduce_and", .Intrinsic_SIMD_Reduce_And},
	{"simd_reduce_xor", .Intrinsic_SIMD_Reduce_Xor},
	{"simd_bit_and", .Intrinsic_SIMD_Bit_And},
	{"simd_bit_or", .Intrinsic_SIMD_Bit_Or},
	{"simd_bit_and_not", .Intrinsic_SIMD_Bit_And_Not},
	{"atomic_load_explicit", .Intrinsic_Atomic_Load_Explicit},
	{"atomic_store_explicit", .Intrinsic_Atomic_Store_Explicit},
	{"constant_log2", .Intrinsic_Constant_Log2},
	{"type_is_specialization_of", .Intrinsic_Type_Is_Specialization_Of},
	{"atomic_compare_exchange_strong_explicit", .Intrinsic_Atomic_Compare_Exchange_Strong_Explicit},
	{"simd_reduce_add_bisect", .Intrinsic_SIMD_Reduce_Add_Bisect},
	{"simd_reduce_mul_bisect", .Intrinsic_SIMD_Reduce_Mul_Bisect},
	{"simd_reduce_add_ordered", .Intrinsic_SIMD_Reduce_Add_Ordered},
	{"simd_reduce_mul_ordered", .Intrinsic_SIMD_Reduce_Mul_Ordered},
	{"simd_reduce_add_pairs", .Intrinsic_SIMD_Reduce_Add_Pairs},
	{"simd_reduce_mul_pairs", .Intrinsic_SIMD_Reduce_Mul_Pairs},
	{"simd_indices", .Intrinsic_SIMD_Indices},
	{"simd_select", .Intrinsic_SIMD_Select},
	{"type_bit_set_elem_type", .Intrinsic_Type_Bit_Set_Elem_Type},
	{"type_elem_type", .Intrinsic_Type_Elem_Type},
	{"read_cycle_counter", .Intrinsic_Read_Cycle_Counter},
	{"atomic_add", .Intrinsic_Atomic_Add},
	{"atomic_sub", .Intrinsic_Atomic_Sub},
	{"atomic_and", .Intrinsic_Atomic_And},
	{"atomic_nand", .Intrinsic_Atomic_Nand},
	{"atomic_or", .Intrinsic_Atomic_Or},
	{"atomic_xor", .Intrinsic_Atomic_Xor},
	{"read_cycle_counter_frequency", .Intrinsic_Read_Cycle_Counter_Frequency},
	{"type_is_enumerated_array", .Intrinsic_Type_Is_Enumerated_Array},
	{"type_is_union", .Intrinsic_Type_Is_Union},
	{"type_proc_parameter_count", .Intrinsic_Type_Proc_Parameter_Count},
	{"type_proc_return_count", .Intrinsic_Type_Proc_Return_Count},
	{"type_proc_parameter_type", .Intrinsic_Type_Proc_Parameter_Type},
	{"type_proc_return_type", .Intrinsic_Type_Proc_Return_Type},
	{"fixed_point_mul", .Intrinsic_Fixed_Point_Mul},
	{"fixed_point_div", .Intrinsic_Fixed_Point_Div},
	{"fixed_point_mul_sat", .Intrinsic_Fixed_Point_Mul_Sat},
	{"fixed_point_div_sat", .Intrinsic_Fixed_Point_Div_Sat},
	{"saturating_add", .Intrinsic_Saturating_Add},
	{"saturating_sub", .Intrinsic_Saturating_Sub},
	{"type_polymorphic_record_parameter_count", .Intrinsic_Type_Polymorphic_Record_Parameter_Count},
	{"type_polymorphic_record_parameter_value", .Intrinsic_Type_Polymorphic_Record_Parameter_Value},
	{"constant_utf16_cstring", .Intrinsic_Constant_UTF16_CString},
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

Retained_Intrinsics_Metadata :: struct {
	target_known: bool,
	description: target.Description,
	atomic_memory_order_known: bool,
	fast_math_known: bool,
}

@(require_results)
retained_initialize_intrinsics :: proc(checker: Retained_Checker, scope: Scope_ID, metadata := Retained_Intrinsics_Metadata{}) -> Error {
	if checker == nil {return .Invalid_Value}
	if (metadata.atomic_memory_order_known || metadata.fast_math_known) && !metadata.target_known ||
	   metadata.target_known && !target.valid_description(metadata.description) {return .Invalid_Value}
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
	for entry in RETAINED_INTRINSICS {
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		symbol, symbol_error := artifact_symbol(data.artifact, entry.name, scope, .Builtin, 0, false, {})
		if symbol_error != .None {return symbol_error}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, Builtin_ID(entry.kind), 0})
	}
	for name, index in RETAINED_INTRINSIC_NAMES {
		handled := false
		for entry in RETAINED_INTRINSICS {
			if entry.name == name {handled = true; break}
		}
		if handled {continue}
		if len(data.intrinsics) == max(int) {return .Too_Large}
		if reserve(&data.intrinsics, len(data.intrinsics) + 1) != nil {return .Allocation_Failed}
		symbol, symbol_error := artifact_symbol(data.artifact, name, scope, .Builtin, 0, false, {})
		if symbol_error != .None {return symbol_error}
		append(&data.intrinsics, Retained_Intrinsic_Binding{symbol, Builtin_ID(0x8000_0000 + u32(index)), 0})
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
