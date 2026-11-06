package semantic

@(private="package")
Retained_Builtin_Handler :: #type proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, callee_checked: bool) -> (Retained_Operand, Error)

@(private="package")
Retained_Builtin_Entry :: struct {
	id: Builtin_ID,
	handler: Retained_Builtin_Handler,
}

@(private="package")
RETAINED_BUILTINS :: [?]Retained_Builtin_Entry{
	{Builtin_ID(Builtin_Kind.Len), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Cap), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Size_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Align_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Raw_Data), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Type_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Type_Info_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Typeid_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Real), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Imag), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Jmag), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Kmag), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Min), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Max), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Abs), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Clamp), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Swizzle), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Offset_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Offset_Of_By_String), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Conj), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Complex), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Quaternion), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Compress_Values), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Expand_Values), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.SOA_Zip), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.SOA_Unzip), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Unreachable), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy_Non_Overlapping), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Trap), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Add), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Sub), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Mul), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Div), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Min), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Max), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Add), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Sub), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Eq), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Lt), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Le), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Gt), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ge), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_And), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Xor), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Xor), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Or), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And_Not), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shl), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shr), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Load), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Store), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Array), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Struct_Field_Count), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Map_Cell_Info), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Expect), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Internally_Pointer_Like), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Unsigned), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Underlying_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Integer), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Proc), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Add), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Sub), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Mul), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Store_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Thread_Fence), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Signal_Fence), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Constant_Log2), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Constant_UTF16_CString), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Specialization_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Superset_Of), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Strong_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Ones), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Zeros), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Trailing_Zeros), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Leading_Zeros), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Trailing_Ones), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Count_Leading_Ones), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Reverse_Bits), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Comparable), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Float), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Numeric), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Ordered), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Ordered_Numeric), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Enum), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Min), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Max), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Bisect), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Bisect), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Ordered), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Ordered), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Pairs), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Pairs), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Sqrt), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Indices), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Select), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Elem_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Elem_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Add), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Sub), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_And), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Nand), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Or), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Xor), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Add_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Sub_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_And_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Nand_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Or_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Xor_Explicit), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Enumerated_Array), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Union), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Count), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Count), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Type), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul_Sat), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div_Sat), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Add), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Sub), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Count), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store), retained_builtin_query},
	{Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shuffle), retained_builtin_query},
}

@(require_results)
check_retained_builtin :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_dispatch_builtin(input, id, report, false)
}

@(private="package")
retained_check_builtin_after_callee :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_dispatch_builtin(input, id, report, true)
}

@(private="package")
retained_dispatch_builtin :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, callee_checked: bool) -> (Retained_Operand, Error) {
	_, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if id == 0 {return {}, .Invalid_Value}
	for entry in RETAINED_BUILTINS {
		if entry.id != id {continue}
		diagnostic_start := 0
		if input.diagnostics != nil {diagnostic_start = input.diagnostics.message_count}
		operand, handler_error := entry.handler(input, id, report, callee_checked)
		if handler_error == .None && operand.mode != .Invalid && retained_call_diagnostics_clean(input, diagnostic_start) {
			#partial switch Builtin_Kind(id) {
			case .Intrinsic_Atomic_Load, .Intrinsic_Atomic_Load_Explicit: operand.intrinsic_effect = .Atomic_Load
			case .Intrinsic_Atomic_Store_Explicit: operand.intrinsic_effect = .Atomic_Store
			case .Intrinsic_Atomic_Thread_Fence: operand.intrinsic_effect = .Atomic_Thread_Fence
			case .Intrinsic_Atomic_Signal_Fence: operand.intrinsic_effect = .Atomic_Signal_Fence
			case .Intrinsic_Atomic_Exchange_Explicit, .Intrinsic_Atomic_Compare_Exchange_Weak_Explicit,
			     .Intrinsic_Atomic_Compare_Exchange_Strong_Explicit:
				operand.intrinsic_effect = .Atomic_Read_Modify_Write
			case .Intrinsic_Atomic_Add, .Intrinsic_Atomic_Sub, .Intrinsic_Atomic_And,
			     .Intrinsic_Atomic_Nand, .Intrinsic_Atomic_Or, .Intrinsic_Atomic_Xor,
			     .Intrinsic_Atomic_Add_Explicit, .Intrinsic_Atomic_Sub_Explicit, .Intrinsic_Atomic_And_Explicit,
			     .Intrinsic_Atomic_Nand_Explicit, .Intrinsic_Atomic_Or_Explicit, .Intrinsic_Atomic_Xor_Explicit:
				operand.intrinsic_effect = .Atomic_Read_Modify_Write
			case .Intrinsic_Mem_Copy, .Intrinsic_Mem_Copy_Non_Overlapping: operand.intrinsic_effect = .Memory_Copy
			case .Intrinsic_Mem_Zero: operand.intrinsic_effect = .Memory_Zero
			case .Intrinsic_Mem_Zero_Volatile: operand.intrinsic_effect = .Memory_Zero_Volatile
			case .Intrinsic_Unaligned_Load: operand.intrinsic_effect = .Unaligned_Load
			case .Intrinsic_Unaligned_Store: operand.intrinsic_effect = .Unaligned_Store
			case .Intrinsic_Trap: operand.intrinsic_effect = .Trap
			case .Unreachable: operand.intrinsic_effect = .Unreachable
			case .Intrinsic_Read_Cycle_Counter: operand.intrinsic_effect = .Read_Cycle_Counter
			case .Intrinsic_Entry_Point: operand.intrinsic_effect = .Entry_Point
			case .Intrinsic_Volatile_Load: operand.intrinsic_effect = .Volatile_Load
			case .Intrinsic_Volatile_Store: operand.intrinsic_effect = .Volatile_Store
			}
		}
		return operand, handler_error
	}
	return {}, retained_uncovered_builtin(input, id, report)
}
