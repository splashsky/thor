package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_expression_or_type :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, argument: syntax.Node_ID) -> (Retained_Operand, Error) {
	node, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, .Invalid_Value}
	_, unwrapped, unparen_error := retained_builtin_unparen(input.tree, argument)
	if unparen_error != .None {return {}, unparen_error}
	nested := input
	nested.node, nested.expected_type = argument, 0
	if retained_is_expression(unwrapped.kind) {return check_retained_expression(nested, report)}
	type, error := retained_resolve_type(nested, report)
	if error != .None {return {}, error}
	return {mode = .Type, type = type, provenance = {argument, node.span}}, .None
}

@(private="package")
retained_builtin_type_argument :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, argument: syntax.Node_ID) -> (Type_ID, Error) {
	operand, error := retained_builtin_expression_or_type(input, report, argument)
	if error != .None {return 0, error}
	if operand.mode != .Type || operand.type == 0 {return 0, retained_uncovered_builtin(input, id, report)}
	return operand.type, .None
}

@(private="package")
retained_builtin_query_arity :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, callee: syntax.Node_ID, list: syntax.Node, count: int, want: int = 1) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	callee_node, callee_error := syntax.node(input.tree, callee)
	if callee_error != .None || callee_node.span.end < callee_node.span.start ||
	   callee_node.span.end - callee_node.span.start > u64(max(int)) || list.tokens.end <= list.tokens.start {
		return {}, .Invalid_Value
	}
	close, close_error := syntax.token(input.tree, list.tokens.end - 1)
	if close_error != .None || close.kind != .Close_Paren {return {}, .Invalid_Value}
	spelling_buffer := make([]u8, max(1, int(callee_node.span.end - callee_node.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	name, name_error := retained_simple_expression_text(input, callee, spelling_buffer)
	if name_error == .Invalid_Kind {
		name, name_error = retained_expression_diagnostic_text(input, callee, spelling_buffer)
	}
	if name_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if name_error != .None {return {}, name_error}
	if len(name) > max(int) - 128 {return {}, .Too_Large}
	text := make([]u8, len(name) + 128, input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	point := close.span
	point.end = point.start
	error: Error
	if want == 1 {
		_, error = check_type_query_arity(name, count, point, messages[:], labels[:], text)
	} else {
		_, error = check_math_builtin_arity(name, want, count, point, messages[:], labels[:], text)
	}
	if error != .None {return {}, error}
	if error = retained_record_diagnostic(input.diagnostics, messages[0]); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_query :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, callee_checked: bool) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Call_Expression {return {}, .Invalid_Value}
	callee, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
	list_id, list_error := syntax.next_sibling(input.tree, callee)
	if list_error != .None || list_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, list_id)
	list, list_node_error := syntax.node(input.tree, list_id)
	if next_error != .None || next != 0 || list_node_error != .None || list.kind != .Argument_List {
		return {}, .Invalid_Value
	}
	first, first_error := syntax.first_child(input.tree, list_id)
	if first_error != .None {return {}, .Invalid_Value}
	positional_only := retained_builtin_is_type_query(id) || retained_builtin_is_bit_count(id) ||
		id == Builtin_ID(Builtin_Kind.Offset_Of_By_String) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Underlying_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Elem_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Elem_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Map_Cell_Info) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Expect) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Type) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Count) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul_Sat) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div_Sat) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy_Non_Overlapping) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Load) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Store) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shuffle) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Store_Explicit) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Thread_Fence) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Signal_Fence) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Constant_Log2) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Constant_UTF16_CString) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Specialization_Of) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Superset_Of) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Strong_Explicit) ||
		retained_builtin_is_atomic_arithmetic(id) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Sub) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Mul) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Div) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Min) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Max) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Add) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Sub) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Eq) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Lt) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Le) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Gt) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ge) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_And) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Xor) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Min) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Max) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Bisect) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Bisect) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Ordered) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Ordered) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Pairs) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Pairs) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Sqrt) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Indices) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Select) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Xor) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Or) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And_Not) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shl) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shr) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Add) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Sub) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Mul) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Add) ||
		id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Sub)
	count := 0
	for arg := first; arg != 0; {
		if positional_only {
			argument, argument_error := syntax.node(input.tree, arg)
			if argument_error != .None {return {}, .Invalid_Value}
			if argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
				return {}, retained_uncovered_builtin(input, id, report)
			}
		}
		if count == max(int) {return {}, .Too_Large}
		count += 1
		next_arg, sibling_error := syntax.next_sibling(input.tree, arg)
		if sibling_error != .None {return {}, .Invalid_Value}
		arg = next_arg
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Entry_Point) {
		if count != 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 0)}
		return retained_builtin_entry_point(input, id, report, node)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shuffle) {
		if count < 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_simd_shuffle(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Trap) || id == Builtin_ID(Builtin_Kind.Unreachable) {
		if count != 0 {
			if (^Retained_Checker_Data)(input.checker).program_obligations_enabled {
				consumed, consumed_error := retained_required_call_consumed(input)
				if consumed_error != .None {return {}, consumed_error}
				if !consumed {
					if obligation_error := retained_program_record_obligation(input.checker, "Diverging_Arity_Result", node.span, node.kind); obligation_error != .None {
						return {}, obligation_error
					}
				}
			}
			return retained_builtin_query_arity(input, id, report, node, callee, list, count, 0)
		}
		return Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}}, .None
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter) {
		if count != 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 0)}
		data := (^Retained_Checker_Data)(input.checker)
		type, type_error := retained_typed_basic(data.artifact, .I64)
		if type_error != .None {return {}, type_error}
		return Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}, .None
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Read_Cycle_Counter_Frequency) {
		if count != 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 0)}
		if !target.valid_description(input.description) {return {}, .Invalid_Value}
		if input.description.architecture == "arm64" || input.diagnostics == nil {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		finding := diagnostic.Message{
			code = "SEM013", severity = .Error, primary = node.span,
			message = "'read_cycle_counter_frequency' is only allowed on arm64 targets",
		}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if retained_builtin_is_bit_count(id) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_bit_count(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Min) || id == Builtin_ID(Builtin_Kind.Max) {
		if count == 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_ordered(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Clamp) {
		if count != 3 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 3)}
		return retained_builtin_ordered(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Swizzle) {
		if count == 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_swizzle(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Offset_Of) {
		if count == 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		if count > 2 {return {}, retained_uncovered_builtin(input, id, report)}
		return retained_builtin_offset_of(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Offset_Of_By_String) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_offset_by_string(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Expect) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_expect(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Complex) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_complex(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Quaternion) {
		if count != 4 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 4)}
		return retained_builtin_quaternion(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Add) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Sub) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Mul) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Div) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Min) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Max) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Add) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Pairwise_Sub) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_simd_add(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Parameter_Type) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Proc_Return_Type) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_proc_member_type(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Count) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_generic_record_count(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_generic_record_value(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul_Sat) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Div_Sat) {
		if count != 3 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 3)}
		return retained_builtin_fixed_point(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Eq) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Lt) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Le) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Gt) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ge) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Xor) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_Or) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Bit_And_Not) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		mask := id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ne) ||
			id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Eq) ||
			id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Lt) ||
			id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Le) ||
			id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Gt) ||
			id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Lanes_Ge)
		return retained_builtin_simd_binary(input, id, report, node, first, mask)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Or) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_And) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Xor) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Min) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Max) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Bisect) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Bisect) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Ordered) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Ordered) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Add_Pairs) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Reduce_Mul_Pairs) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_simd_reduce(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Sqrt) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_sqrt(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Indices) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_simd_indices(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Select) {
		if count != 3 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 3)}
		return retained_builtin_simd_select(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Elem_Type) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_type_element(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shl) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Shr) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_simd_shift(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Copy_Non_Overlapping) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile) {
		want := 2 if id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero) || id == Builtin_ID(Builtin_Kind.Intrinsic_Mem_Zero_Volatile) else 3
		if count != want {return retained_builtin_query_arity(input, id, report, node, callee, list, count, want)}
		return retained_builtin_memory(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Load) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Store) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Store) {
		want := 1 if id == Builtin_ID(Builtin_Kind.Intrinsic_Unaligned_Load) ||
		             id == Builtin_ID(Builtin_Kind.Intrinsic_Volatile_Load) else 2
		if count != want {return retained_builtin_query_arity(input, id, report, node, callee, list, count, want)}
		return retained_builtin_unaligned(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_atomic_pointee(input, id, report, node, first, "atomic_load")
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Load_Explicit) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_atomic_load_explicit(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Store_Explicit) {
		if count != 3 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 3)}
		return retained_builtin_atomic_store_explicit(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Thread_Fence) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Signal_Fence) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_atomic_fence(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Constant_Log2) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_constant_log2(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Constant_UTF16_CString) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_constant_utf16_cstring(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Specialization_Of) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_specialization_identity(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Superset_Of) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_type_superset(input, id, report, node, first)
	}
	if retained_builtin_is_atomic_arithmetic(id) {
		want := 3 if retained_builtin_is_atomic_arithmetic_explicit(id) else 2
		if count != want {return retained_builtin_query_arity(input, id, report, node, callee, list, count, want)}
		return retained_builtin_atomic_arithmetic(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Weak_Explicit) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Compare_Exchange_Strong_Explicit) {
		want := 3 if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit) else 5
		if count != want {return retained_builtin_query_arity(input, id, report, node, callee, list, count, want)}
		if id == Builtin_ID(Builtin_Kind.Intrinsic_Atomic_Exchange_Explicit) {
			return retained_builtin_atomic_exchange(input, id, report, node, first)
		}
		return retained_builtin_atomic_compare_exchange(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_target_feature(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_package_imported(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Add) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Sub) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Overflow_Mul) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Add) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Saturating_Sub) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_overflow(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type) {
		if count != 2 {return retained_builtin_query_arity(input, id, report, node, callee, list, count, 2)}
		return retained_builtin_type_field(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Compress_Values) {
		if count == 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_compress(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.SOA_Zip) {
		if count == 0 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_soa_zip(input, id, report, node, first, count)
	}
	if id == Builtin_ID(Builtin_Kind.SOA_Unzip) {
		if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
		return retained_builtin_soa_unzip(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Expand_Values) && !callee_checked {
		nested := input
		nested.node, nested.expected_type = callee, 0
		operand, callee_check_error := check_retained_expression(nested, report)
		if callee_check_error != .None {return {}, callee_check_error}
		if operand.mode != .Builtin || operand.builtin != id {return {}, retained_uncovered_builtin(input, id, report)}
		if callee_error := retained_check_builtin_callee(input, report, operand, list_id); callee_error != .None {
			return {}, callee_error
		}
	}
	if count != 1 {return retained_builtin_query_arity(input, id, report, node, callee, list, count)}
	arg_node, arg_error := syntax.node(input.tree, first)
	if arg_error != .None {return {}, .Invalid_Value}
	if arg_node.kind == .Named_Argument || arg_node.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if id == Builtin_ID(Builtin_Kind.Type_Info_Of) || id == Builtin_ID(Builtin_Kind.Typeid_Of) {
		return retained_builtin_reflection(input, id, report, node, first)
	}
	if id == Builtin_ID(Builtin_Kind.Size_Of) && arg_node.kind == .Unary_Expression {
		operator, operator_error := syntax.first_child(input.tree, first)
		if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator ||
		   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
			return {}, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		if token_error != .None {return {}, .Invalid_Value}
		if token.kind == .And {
			if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			notes := [1]string{"\tSuggestion: Use 'size_of(rawptr)' if you want the size of the pointer"}
			finding := diagnostic.Message{
				code = "SEM013", severity = .Warning, primary = arg_node.span,
				message = "'size_of(&x)' returns the size of a pointer, not the size of x",
				notes = notes[:],
			}
			if warning_error := retained_record_diagnostic(input.diagnostics, finding); warning_error != .None {
				return {}, warning_error
			}
		}
	}
	query_input := input
	if id == Builtin_ID(Builtin_Kind.Size_Of) || id == Builtin_ID(Builtin_Kind.Align_Of) ||
	   id == Builtin_ID(Builtin_Kind.Type_Of) {
		inner, _, inner_error := retained_builtin_unparen(input.tree, first)
		if inner_error != .None {return {}, inner_error}
		query_input.type_only_operand = inner
	}
	operand, operand_error := retained_builtin_expression_or_type(query_input, report, first)
	error = operand_error
	if error != .None {return {}, error}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Map_Cell_Info) {
		if operand.mode != .Type || operand.type == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		cell, cell_error := retained_runtime_type(input, .Map_Cell_Info)
		if cell_error == .Unresolved || cell_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if cell_error != .None {return {}, cell_error}
		pointer, pointer_error := artifact_pointer(data.artifact, cell)
		if pointer_error != .None {return {}, pointer_error}
		return {mode = .Value, type = pointer, provenance = {input.node, node.span}}, .None
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Underlying_Type) ||
	   id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Bit_Set_Elem_Type) {
		return retained_builtin_bit_set_type(input, id, report, node, operand)
	}
	if retained_builtin_is_type_query(id) {
		return retained_builtin_type_query(input, id, report, node, first, operand)
	}
	if operand.mode == .Invalid {
		if id == Builtin_ID(Builtin_Kind.Real) || id == Builtin_ID(Builtin_Kind.Imag) ||
		   id == Builtin_ID(Builtin_Kind.Jmag) || id == Builtin_ID(Builtin_Kind.Kmag) ||
		   id == Builtin_ID(Builtin_Kind.Abs) || id == Builtin_ID(Builtin_Kind.Conj) ||
		   id == Builtin_ID(Builtin_Kind.Expand_Values) ||
		   id == Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		operand.provenance = {input.node, node.span}
		return operand, .None
	}
	if operand.type == 0 || operand.mode == .Builtin || operand.mode == .No_Value {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	operand_info, info_error := type_info(data.artifact, operand.type)
	if info_error != .None {return {}, info_error}
	if operand_info.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	if id == Builtin_ID(Builtin_Kind.Len) || id == Builtin_ID(Builtin_Kind.Cap) {
		return retained_builtin_length(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Raw_Data) {
		return retained_builtin_raw_data(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Type_Of) {
		return retained_builtin_type_of(input, id, report, node, arg_node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Real) || id == Builtin_ID(Builtin_Kind.Imag) ||
	   id == Builtin_ID(Builtin_Kind.Jmag) || id == Builtin_ID(Builtin_Kind.Kmag) {
		return retained_builtin_component(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Abs) {
		return retained_builtin_abs(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Conj) {
		return retained_builtin_conj(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Expand_Values) {
		return retained_builtin_expand(input, id, report, node, operand)
	}
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Byte_Swap) {
		return retained_builtin_byte_swap(input, id, report, node, first)
	}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	type, default_error := retained_default_type(data.artifact, operand.type)
	if default_error != .None {return {}, default_error}
	size, alignment, extent_error := retained_type_extent(data.artifact, type, input.description)
	if extent_error == .Invalid_Kind || extent_error == .Unresolved {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if extent_error != .None {return {}, extent_error}
	value := size if id == Builtin_ID(Builtin_Kind.Size_Of) else alignment
	return retained_builtin_integer(input, node, value)
}

@(private="package")
retained_builtin_integer :: proc(input: Retained_Check_Input, node: syntax.Node, number: u64) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_untyped_basic(data.artifact, .Integer)
	if type_error != .None {return {}, type_error}
	digits: [32]u8
	text := render_u64(number, digits[:])
	value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
	exact, exact_error := retained_store_exact(data, 0, value)
	if exact_error != .None {return {}, exact_error}
	return Retained_Operand{mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_length :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	underlying, error := retained_underlying_type(data.artifact, operand.type)
	if error != .None {return {}, error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	if info.kind == .Pointer {
		underlying, error = retained_underlying_type(data.artifact, info.elem_a)
		if error != .None {return {}, error}
		info, info_error = type_info(data.artifact, underlying)
		if info_error != .None {return {}, info_error}
	}
	is_len := id == Builtin_ID(Builtin_Kind.Len)
	if info.kind == .Enum && operand.mode == .Type {
		return retained_builtin_enum_length(input, id, report, node, underlying, info)
	}
	if info.kind == .Array || info.kind == .SIMD ||
	   info.kind == .Enumerated_Array && is_len ||
	   info.kind == .Fixed_Dynamic_Array && !is_len ||
	   info.kind == .Struct && info.retained_soa && !info.retained_soa_slice && !info.retained_soa_dynamic {
		return retained_builtin_integer(input, node, info.count)
	}
	basic := retained_legacy_basic(info)
	is_string := info.kind == .Basic && info.basic.untyped == .String ||
		basic == .String || basic == .String16 || basic == .CString || basic == .CString16
	if is_len && is_string && operand.mode == .Constant {
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
		value := data.values[int(operand.exact) - 1].value
		length: int
		#partial switch value.kind {
		case .String: length = len(value.string_value)
		case .String16:
			length, error = exact_string16_len(value)
			if error != .None {return {}, error}
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		return retained_builtin_integer(input, node, u64(length))
	}
	runtime := is_len && (is_string || info.kind == .Slice || info.kind == .Fixed_Dynamic_Array ||
	                      info.kind == .Struct && info.retained_soa && info.retained_soa_slice) ||
		info.kind == .Dynamic_Array || info.kind == .Map ||
		info.kind == .Struct && info.retained_soa && info.retained_soa_dynamic
	if runtime && operand.mode != .Type {
		if is_len && (basic == .CString || basic == .CString16) {
			helper_kind := Retained_Runtime_Entity.CString_Len
			if basic == .CString16 {helper_kind = .CString16_Len}
			helper_error := retained_builtin_runtime_support(input, id, report, node, helper_kind)
			if helper_error != .None {return {}, helper_error}
		}
		result_type: Type_ID
		if input.expected_type != 0 {
			hint, hint_error := type_identity(data.artifact, input.expected_type)
			if hint_error != .None {return {}, hint_error}
			hint_info, hint_info_error := type_info(data.artifact, hint)
			if hint_info_error != .None {return {}, hint_info_error}
			hint_basic := retained_legacy_basic(hint_info)
			if hint_basic == .Int || hint_basic == .Uint {result_type = input.expected_type}
		}
		if result_type == 0 {
			result_type, error = retained_typed_basic(data.artifact, .Int)
			if error != .None {return {}, error}
		}
		return Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	if info.kind != .Basic && basic == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	original, original_error := retained_basic_info(data.artifact, operand.type)
	if original_error != .None {return {}, retained_uncovered_builtin(input, id, report)}
	domain := retained_basic_spelling(original)
	if domain == "" || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	name := "len" if is_len else "cap"
	text: [256]u8
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	_, diagnostic_error := check_builtin_unsupported(name, domain, false, node.span, messages[:], labels[:], text[:])
	if diagnostic_error != .None {return {}, diagnostic_error}
	if error = retained_record_diagnostic(input.diagnostics, messages[0]); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
