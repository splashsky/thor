package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_numeric_rank :: proc "contextless" (kind: Retained_Untyped_Kind) -> int {
	#partial switch kind {
	case .Integer: return 1
	case .Float: return 2
	case .Complex: return 3
	case .Quaternion: return 4
	case .Rune: return 5
	}
	return 0
}

@(private="package", require_results)
retained_integer_array_leaf :: proc(input: Retained_Check_Input, type: Type_ID) -> (Type_ID, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	current := type
	base, base_error := retained_underlying_type(data.artifact, current)
	if base_error != .None {return 0, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return 0, info_error}
	if info.kind != .Array {return 0, .None}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {return 0, .None}
	for info.kind == .Array {
		current = info.elem_a
		base, base_error = retained_underlying_type(data.artifact, current)
		if base_error != .None {return 0, base_error}
		info, info_error = type_info(data.artifact, base)
		if info_error != .None {return 0, info_error}
	}
	class, class_error := retained_value_class(data.artifact, current)
	if class_error == .Invalid_Kind {return 0, .None}
	if class_error != .None {return 0, class_error}
	if class != .Integer {return 0, .None}
	basic, basic_error := retained_underlying_basic(data.artifact, current)
	if basic_error != .None {return 0, basic_error}
	destination, destination_error := retained_exact_destination(input.description, basic.typed)
	if destination_error == .Invalid_Kind {return 0, .None}
	if destination_error != .None {return 0, destination_error}
	return current if destination.size_bytes <= 8 else 0, .None
}

@(private="package", require_results)
retained_binary_runtime_value :: proc(input: Retained_Check_Input, node: syntax.Node, left_id, right_id: syntax.Node_ID, left, right: Retained_Operand, type: Type_ID) -> (Retained_Operand, Error) {
	left_runtime, left_error := retained_operand_nonconstant(input, left, left_id)
	if left_error != .None {return {}, left_error}
	right_runtime, right_error := retained_operand_nonconstant(input, right, right_id)
	if right_error != .None {return {}, right_error}
	result := Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}
	if left_runtime || right_runtime {result.nonconstant_origin = input.node}
	return result, .None
}

@(private="package")
retained_binary_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, span: source.Span, message: string) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	finding := diagnostic.Message{code = "SEM009", severity = .Error, primary = span, message = message}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_binary_operator_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, operator: syntax.Token, op: Exact_Binary) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	suffix: string
	#partial switch op {
	case .Add, .Sub, .Mul, .Div: suffix = "' is only allowed with numeric expressions"
	case .Rem, .Modulo: suffix = "' is only allowed with integers"
	case .And, .Or, .Xor: suffix = "' is only allowed with integers, booleans, or bit sets"
	case .And_Not: suffix = "' is only allowed with integers and bit sets"
	case .Logical_And, .Logical_Or: suffix = "' is only allowed with boolean expressions"
	case: return retained_expr_uncovered(input, report)
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || operator.span.end < operator.span.start || operator.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	name := view.text[int(operator.span.start):int(operator.span.end)]
	prefix := "Operator '"
	message: [128]u8
	if len(name) > len(message) - len(prefix) - len(suffix) {return retained_expr_uncovered(input, report)}
	at := copy(message[:], prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	point := source.Span{operator.span.file, operator.span.start, operator.span.start}
	return retained_binary_error(input, report, node, point, string(message[:at]))
}

@(private="package")
retained_unordered_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, operator: syntax.Token, type: Type_ID) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(data.artifact, type)
	if basic_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if basic_error != .None {return {}, basic_error}
	name := retained_basic_spelling(basic)
	if name == "" {return retained_expr_uncovered(input, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || operator.span.end < operator.span.start || operator.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	op := view.text[int(operator.span.start):int(operator.span.end)]
	if len(op) > 16 {return retained_expr_uncovered(input, report)}
	message: [256]u8
	at := copy(message[:], "Cannot compare expression. Operator '")
	at += copy(message[at:], op)
	at += copy(message[at:], "' not defined between the types '")
	at += copy(message[at:], name)
	at += copy(message[at:], "' and '")
	at += copy(message[at:], name)
	at += copy(message[at:], "'.")
	return retained_binary_error(input, report, node, node.span, string(message[:at]))
}

@(private="package")
retained_shift_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, amount: syntax.Node_ID, negative: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	amount_node, node_error := syntax.node(input.tree, amount)
	if node_error != .None || amount_node.span.end < amount_node.span.start ||
	   amount_node.span.end - amount_node.span.start > u64(max(int) - 64) {return {}, .Invalid_Value}
	buffer := make([]u8, max(1, int(amount_node.span.end - amount_node.span.start)), input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, amount, buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	suffix := "' cannot be negative" if negative else "' must be <= 1024"
	message := make([]u8, len(spelling) + len("Shift amount '") + len(suffix), input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Shift amount '")
	at += copy(message[at:], spelling)
	at += copy(message[at:], suffix)
	return retained_binary_error(input, report, node, amount_node.span, string(message[:at]))
}

@(private="package")
retained_expr_binary :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	left_id, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left_id == 0 {return {}, .Invalid_Value}
	operator_id, operator_error := syntax.next_sibling(input.tree, left_id)
	if operator_error != .None || operator_id == 0 {return {}, .Invalid_Value}
	right_id, right_error := syntax.next_sibling(input.tree, operator_id)
	if right_error != .None || right_id == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, right_id)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator_id)
	if node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || operator.span != operator_node.span {return {}, .Invalid_Value}
	op: Exact_Binary
	comparison: Exact_Comparison
	is_comparison := false
	#partial switch operator.kind {
	case .Add:         op = .Add
	case .Subtract:    op = .Sub
	case .Multiply:    op = .Mul
	case .Divide:      op = .Div
	case .Remainder:   op = .Rem
	case .Modulo:      op = .Modulo
	case .And:         op = .And
	case .Or:          op = .Or
	case .Xor:         op = .Xor
	case .And_Not:     op = .And_Not
	case .Shift_Left:  op = .Shl
	case .Shift_Right: op = .Shr
	case .Logical_And: op = .Logical_And
	case .Logical_Or:  op = .Logical_Or
	case .Equal:         is_comparison = true; comparison = .Equal
	case .Not_Equal:     is_comparison = true; comparison = .Not_Equal
	case .Less:          is_comparison = true; comparison = .Less
	case .Less_Equal:    is_comparison = true; comparison = .Less_Equal
	case .Greater:       is_comparison = true; comparison = .Greater
	case .Greater_Equal: is_comparison = true; comparison = .Greater_Equal
	case .Kw_In, .Kw_Not_In:
		return retained_membership(input, report, node, left_id, right_id, operator.kind == .Kw_Not_In)
	case: return retained_expr_uncovered(input, report)
	}
	left_implicit, left_implicit_error := retained_is_implicit_selector(input.tree, left_id)
	if left_implicit_error != .None {return {}, left_implicit_error}
	right_implicit, right_implicit_error := retained_is_implicit_selector(input.tree, right_id)
	if right_implicit_error != .None {return {}, right_implicit_error}
	data := (^Retained_Checker_Data)(input.checker)
	left, right: Retained_Operand
	if left_implicit || right_implicit {
		if !is_comparison || left_implicit && right_implicit {return retained_expr_uncovered(input, report)}
		other_input := input
		other_input.node = right_id if left_implicit else left_id
		if left_implicit || comparison == .Equal || comparison == .Not_Equal {other_input.expected_type = 0}
		other, other_error := check_retained_expression(other_input, report)
		if other_error != .None {return {}, other_error}
		is_enum, enum_error := retained_complete_enum_operand(data.artifact, other)
		if enum_error != .None {return {}, enum_error}
		union_members := Scope_ID(0)
		if !is_enum {
			if (comparison != .Equal && comparison != .Not_Equal) ||
			   (other.mode != .Value && other.mode != .Variable) || other.type == 0 {
				return retained_expr_uncovered(input, report)
			}
			base, base_error := retained_underlying_type(data.artifact, other.type)
			if base_error != .None {return {}, base_error}
			union_info, union_error := type_info(data.artifact, base)
			if union_error != .None {return {}, union_error}
			if union_info.kind != .Union || !union_info.retained_union || union_info.members == 0 {
				return retained_expr_uncovered(input, report)
			}
			comparable, comparable_error := retained_type_comparable(data.artifact, other.type)
			if comparable_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if comparable_error != .None {return {}, comparable_error}
			if !comparable {return retained_expr_uncovered(input, report)}
			union_members = union_info.members
		}
		implicit_input := input
		implicit_input.node = left_id if left_implicit else right_id
		implicit_input.expected_type = other.type
		implicit, implicit_error := check_retained_expression(implicit_input, report)
		if implicit_error != .None {return {}, implicit_error}
		if union_members != 0 {
			if implicit.mode != .Constant || implicit.type == 0 {return retained_expr_uncovered(input, report)}
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			matches := 0
			for variant in artifact.symbols {
				if variant.scope != union_members {continue}
				equal, equal_error := types_equal(data.artifact, variant.type, implicit.type)
				if equal_error != .None {return {}, equal_error}
				if equal {matches += 1}
			}
			if matches != 1 {return retained_expr_uncovered(input, report)}
			result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
			if type_error != .None {return {}, type_error}
			if left_implicit {
				return retained_binary_runtime_value(input, node, left_id, right_id, implicit, other, result_type)
			}
			return retained_binary_runtime_value(input, node, left_id, right_id, other, implicit, result_type)
		}
		if left_implicit {left, right = implicit, other} else {left, right = other, implicit}
	} else {
		left_input := input
		left_input.node = left_id
		left, error = check_retained_expression(left_input, report)
		if error != .None {return {}, error}
		right_input := input
		right_input.node = right_id
		if is_comparison {right_input.expected_type = 0}
		if left.mode != .Invalid && left.type != 0 {
			basic, basic_error := retained_basic_info(data.artifact, left.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
			if basic_error == .Invalid_Kind || basic.untyped == .Invalid {
				right_input.expected_type = left.type
			}
		}
		right, error = check_retained_expression(right_input, report)
		if error != .None {return {}, error}
	}
	left_tuple, left_tuple_error := retained_operand_is_tuple(data.artifact, left)
	right_tuple, right_tuple_error := retained_operand_is_tuple(data.artifact, right)
	if left_tuple_error != .None {return {}, left_tuple_error}
	if right_tuple_error != .None {return {}, right_tuple_error}
	if left_tuple || right_tuple {return retained_expr_uncovered(input, report)}
	if left.mode == .Invalid || right.mode == .Invalid {
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if left.mode == .Type && right.mode == .Type && is_comparison &&
	   (comparison == .Equal || comparison == .Not_Equal) {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, left.type, &path, 0) ||
		   !retained_type_proven(artifact, right.type, &path, 0) {
			return retained_expr_uncovered(input, report)
		}
		equal, equal_error := types_equal(data.artifact, left.type, right.type)
		if equal_error != .None {return {}, equal_error}
		result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
		if type_error != .None {return {}, type_error}
		value := equal if comparison == .Equal else !equal
		exact, exact_error := retained_store_exact(data, 0, exact_bool(value))
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	if left.mode == .Type || left.mode == .No_Value || left.mode == .Builtin || left.mode == .Procedure_Group || left.mode == .Generic_Record ||
	   right.mode == .Type || right.mode == .No_Value || right.mode == .Builtin || right.mode == .Procedure_Group || right.mode == .Generic_Record {
		return retained_expr_uncovered(input, report)
	}
	if data.program_obligations_enabled && data.program_loop_tree == input.tree &&
	   data.program_loop_node == input.node && is_comparison {
		if obligation_error := retained_program_unsigned_loop(input, node, comparison, left, right); obligation_error != .None {
			return {}, obligation_error
		}
	}
	left_basic, left_basic_error := retained_basic_info(data.artifact, left.type)
	right_basic, right_basic_error := retained_basic_info(data.artifact, right.type)
	if left_basic_error != .None && left_basic_error != .Invalid_Kind {return {}, left_basic_error}
	if right_basic_error != .None && right_basic_error != .Invalid_Kind {return {}, right_basic_error}
	if left_basic_error == .Invalid_Kind && right_basic_error == .Invalid_Kind {
		result, handled, set_error := retained_bit_set_binary(
			input, report, node, left_id, right_id, operator, op, is_comparison, comparison, left, right,
		)
		if handled || set_error != .None {return result, set_error}
	}
	left_untyped := left_basic_error == .None && left_basic.untyped != .Invalid
	right_untyped := right_basic_error == .None && right_basic.untyped != .Invalid
	left_nil := left_untyped && left_basic.untyped == .Nil && left.mode == .Value && left.exact == 0
	right_nil := right_untyped && right_basic.untyped == .Nil && right.mode == .Value && right.exact == 0
	if is_comparison && (comparison == .Equal || comparison == .Not_Equal) && left_nil != right_nil {
		other := right if left_nil else left
		if other.mode != .Value && other.mode != .Variable {return retained_expr_uncovered(input, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, other.type, &path, 0) {return retained_expr_uncovered(input, report)}
		nilable, nil_error := retained_nilable(data.artifact, other.type)
		if nil_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if nil_error != .None {return {}, nil_error}
		if !nilable {return retained_expr_uncovered(input, report)}
		result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
		if type_error != .None {return {}, type_error}
		return retained_binary_runtime_value(input, node, left_id, right_id, left, right, result_type)
	}
	if is_comparison {
		left_enum, left_enum_error := retained_complete_enum_operand(data.artifact, left)
		right_enum, right_enum_error := retained_complete_enum_operand(data.artifact, right)
		if left_enum_error != .None {return {}, left_enum_error}
		if right_enum_error != .None {return {}, right_enum_error}
		if left_enum || right_enum {
			if !left_enum || !right_enum {return retained_expr_uncovered(input, report)}
			equal, equal_error := types_equal(data.artifact, left.type, right.type)
			if equal_error != .None {return {}, equal_error}
			if !equal {return retained_expr_uncovered(input, report)}
			result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
			if type_error != .None {return {}, type_error}
			result := Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}
			if left.mode != .Constant || right.mode != .Constant {
				return retained_binary_runtime_value(input, node, left_id, right_id, left, right, result_type)
			}
			if left.exact == 0 || u64(left.exact) > u64(len(data.values)) ||
			   right.exact == 0 || u64(right.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
			left_value := data.values[int(left.exact) - 1].value
			right_value := data.values[int(right.exact) - 1].value
			value, compare_error := exact_compare(comparison, left_value, right_value, input.scratch)
			if compare_error != .None {return {}, compare_error}
			result.exact, error = retained_store_exact(data, 0, exact_bool(value))
			if error != .None {return {}, error}
			result.mode = .Constant
			return result, .None
		}
	}
	if is_comparison && (left.mode == .Value || left.mode == .Variable || left.mode == .Context) &&
	   (right.mode == .Value || right.mode == .Variable || right.mode == .Context) && !left_untyped && !right_untyped {
		left_base, left_error := retained_underlying_type(data.artifact, left.type)
		right_base, right_error := retained_underlying_type(data.artifact, right.type)
		if left_error != .None {return {}, left_error}
		if right_error != .None {return {}, right_error}
		left_info, left_info_error := type_info(data.artifact, left_base)
		right_info, right_info_error := type_info(data.artifact, right_base)
		if left_info_error != .None {return {}, left_info_error}
		if right_info_error != .None {return {}, right_info_error}
		left_pointer := left_info.kind == .Pointer || left_info.kind == .Multi_Pointer || retained_legacy_basic(left_info) == .Rawptr
		right_pointer := right_info.kind == .Pointer || right_info.kind == .Multi_Pointer || retained_legacy_basic(right_info) == .Rawptr
		if left_pointer && right_pointer {
			equal, equal_error := types_equal(data.artifact, left.type, right.type)
			if equal_error != .None {return {}, equal_error}
			compatible := equal
			if equal {
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return {}, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, left.type, &path, 0) {return retained_expr_uncovered(input, report)}
			} else {
				forward, forward_error := retained_type_assignment_relation(data.artifact, left.type, right.type)
				if forward_error != .None && forward_error != .Uncovered_Construct {return {}, forward_error}
				reverse, reverse_error := retained_type_assignment_relation(data.artifact, right.type, left.type)
				if reverse_error != .None && reverse_error != .Uncovered_Construct {return {}, reverse_error}
				compatible = forward.kind == .Cross_Pointer || forward.kind == .Pointer_To_Raw ||
				             reverse.kind == .Cross_Pointer || reverse.kind == .Pointer_To_Raw
			}
			if !compatible {return retained_expr_uncovered(input, report)}
			result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
			if type_error != .None {return {}, type_error}
			return retained_binary_runtime_value(input, node, left_id, right_id, left, right, result_type)
		}
	}
	if is_comparison && (comparison == .Equal || comparison == .Not_Equal) &&
	   (left.mode == .Value || left.mode == .Variable) &&
	   (right.mode == .Value || right.mode == .Variable) && !left_untyped && !right_untyped {
		equal, equal_error := types_equal(data.artifact, left.type, right.type)
		if equal_error != .None {return {}, equal_error}
		if equal {
			base, base_error := retained_underlying_type(data.artifact, left.type)
			if base_error != .None {return {}, base_error}
			info, info_error := type_info(data.artifact, base)
			if info_error != .None {return {}, info_error}
			helper_free := info.kind == .SOA_Pointer || info.kind == .Proc ||
			               info.kind == .Bit_Set || info.kind == .Bit_Field ||
			               retained_legacy_basic(info) == .Typeid
			if helper_free {
				comparable, comparable_error := retained_type_comparable(data.artifact, left.type)
				if comparable_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
				if comparable_error != .None {return {}, comparable_error}
				if !comparable {return retained_expr_uncovered(input, report)}
				result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
				if type_error != .None {return {}, type_error}
				return retained_binary_runtime_value(input, node, left_id, right_id, left, right, result_type)
			}
		}
	}
	if !is_comparison && (op == .Add || op == .Sub || op == .Mul || op == .And ||
	                      op == .Or || op == .Xor || op == .And_Not) &&
	   (left.mode == .Value || left.mode == .Variable || left.mode == .Constant) &&
	   (right.mode == .Value || right.mode == .Variable || right.mode == .Constant) {
		left_leaf, left_leaf_error := retained_integer_array_leaf(input, left.type)
		right_leaf, right_leaf_error := retained_integer_array_leaf(input, right.type)
		if left_leaf_error != .None {return {}, left_leaf_error}
		if right_leaf_error != .None {return {}, right_leaf_error}
		if left_leaf != 0 && right_leaf != 0 && left.mode != .Constant && right.mode != .Constant {
			equal, equal_error := types_equal(data.artifact, left.type, right.type)
			if equal_error != .None {return {}, equal_error}
			if equal {return retained_binary_runtime_value(input, node, left_id, right_id, left, right, left.type)}
		} else if (left_leaf != 0) != (right_leaf != 0) {
			array := left if left_leaf != 0 else right
			scalar := right if left_leaf != 0 else left
			leaf := left_leaf if left_leaf != 0 else right_leaf
			untyped := right_untyped if left_leaf != 0 else left_untyped
			if array.mode != .Constant {
				if untyped {
					if scalar.mode != .Constant {return retained_expr_uncovered(input, report)}
					scalar, error = retained_convert_to_typed(input, scalar, leaf)
					if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
						return retained_expr_uncovered(input, report)
					}
					if error != .None {return {}, error}
				}
				equal, equal_error := types_equal(data.artifact, scalar.type, leaf)
				if equal_error != .None {return {}, equal_error}
				if equal {
					if left_leaf != 0 {right = scalar} else {left = scalar}
					return retained_binary_runtime_value(input, node, left_id, right_id, left, right, array.type)
				}
			}
		}
	}
	left_class, left_class_error := retained_value_class(data.artifact, left.type)
	right_class, right_class_error := retained_value_class(data.artifact, right.type)
	if left_class_error == .Invalid_Kind || right_class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if left_class_error != .None {return {}, left_class_error}
	if right_class_error != .None {return {}, right_class_error}
	shift := !is_comparison && (op == .Shl || op == .Shr)
	logical := !is_comparison && (op == .Logical_And || op == .Logical_Or)
	if logical && left_class == .Bool && right_class == .Bool && data.program_obligations_enabled {
		for operand in ([2]Retained_Operand{left, right}) {
			base, base_error := retained_underlying_type(data.artifact, operand.type)
			if base_error != .None {return {}, base_error}
			equal, equal_error := types_equal(data.artifact, operand.type, base)
			if equal_error != .None {return {}, equal_error}
			if !equal {
				if obligation_error := retained_program_record_obligation(input.checker, "Logical_Distinct", node.span, node.kind); obligation_error != .None {
					return {}, obligation_error
				}
				break
			}
		}
	}
	if !is_comparison && (op == .Div || op == .Rem || op == .Modulo) &&
	   left_untyped && left_basic.untyped == .Float && !right_untyped && right_class == .Integer {
		return retained_expr_uncovered(input, report)
	}
	result_type := left.type
	if shift {
		if left_class != .Integer || right_class != .Integer ||
		   left_untyped && left.mode != .Constant ||
		   right_untyped && right.mode != .Constant {
			return retained_expr_uncovered(input, report)
		}
		if !right_untyped {
			right_base, base_error := retained_underlying_basic(data.artifact, right.type)
			if base_error != .None {return {}, base_error}
			destination, destination_error := retained_exact_destination(input.description, right_base.typed)
			if destination_error != .None {return {}, destination_error}
			if destination.kind != .Uint {return retained_expr_uncovered(input, report)}
		}
		if left_untyped && right.mode != .Constant {
			if input.expected_type == 0 {
				if left.exact == 0 || u64(left.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
				destination, destination_error := retained_exact_destination(input.description, .Int)
				if destination_error != .None {return {}, destination_error}
				_, conversion_error := retained_convert_exact(input, data.values[int(left.exact) - 1].value, destination, false)
				if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value ||
				   conversion_error == .Overflow || conversion_error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if conversion_error != .None {return {}, conversion_error}
			} else {
				hint_class, hint_error := retained_value_class(data.artifact, input.expected_type)
				if hint_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
				if hint_error != .None {return {}, hint_error}
				if hint_class != .Integer {return retained_expr_uncovered(input, report)}
				left, error = retained_convert_to_typed(input, left, input.expected_type)
				if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if error != .None {return {}, error}
				result_type = left.type
			}
		}
		if input.description.architecture == "wasm32" || input.description.architecture == "wasm64" {
			for operand in ([2]Retained_Operand{left, right}) {
				basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
				if basic_error != .None {return {}, basic_error}
				if basic.typed == .I128 || basic.typed == .U128 {return retained_expr_uncovered(input, report)}
			}
		}
	} else if logical && left_class == .Bool && right_class == .Bool {
		// Logical operands may have different boolean types.
	} else if left_untyped && right_untyped {
		left_rank, right_rank := retained_numeric_rank(left_basic.untyped), retained_numeric_rank(right_basic.untyped)
		if left_rank != 0 && right_rank != 0 {
			if right_rank > left_rank {result_type = right.type}
		} else if left_basic.untyped != right_basic.untyped {
			return retained_expr_uncovered(input, report)
		}
	} else if left_untyped != right_untyped {
		if left_untyped {
			left, error = retained_convert_to_typed(input, left, right.type)
			if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
				return retained_expr_uncovered(input, report)
			}
			if error != .None {return {}, error}
			result_type = right.type
		} else {
			right, error = retained_convert_to_typed(input, right, left.type)
			if error == .Invalid_Value || error == .Invalid_Kind || error == .Overflow || error == .Truncates {
				return retained_expr_uncovered(input, report)
			}
			if error != .None {return {}, error}
		}
	} else {
		equal, equal_error := types_equal(data.artifact, left.type, right.type)
		if equal_error != .None {return {}, equal_error}
		if !equal {return retained_expr_uncovered(input, report)}
	}
	class, class_error := retained_value_class(data.artifact, result_type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if is_comparison {
		allowed, allowed_error := retained_comparison_allowed(data.artifact, result_type, comparison)
		if allowed_error != .None {return {}, allowed_error}
		if !allowed {return retained_unordered_error(input, report, node, operator, result_type)}
	} else {
		allowed, allowed_error := retained_binary_allowed(data.artifact, result_type, op)
		if allowed_error != .None {return {}, allowed_error}
		if !allowed {return retained_binary_operator_error(input, report, node, operator, op)}
		if op == .Add && class == .String && (left.mode != .Constant || right.mode != .Constant) {
			span := node.span
			if left.mode != .Constant {span = {operator.span.file, operator.span.start, operator.span.start}}
			return retained_binary_error(input, report, node, span, "String concatenation is only allowed with constant strings")
		}
	}
	options: Exact_Integer_Options
	options.zero_policy, error = retained_integer_zero_policy(input.options)
	if error != .None {return {}, error}
	basic, basic_error := retained_underlying_basic(data.artifact, result_type)
	if basic_error != .None {return {}, basic_error}
	if basic.untyped == .Invalid && class == .Integer {
		destination, destination_error := retained_exact_destination(input.description, basic.typed)
		if destination_error != .None {return {}, destination_error}
		options.size_bytes, options.signed = destination.size_bytes, destination.signed
	}
	if right.mode == .Constant {
		if right.exact == 0 || u64(right.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		right_value := data.values[int(right.exact) - 1].value
		if shift {
			if right_value.kind != .Integer {return retained_expr_uncovered(input, report)}
			zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
			maximum := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1024"}, {}, {}, {}}}
			negative, negative_error := exact_compare(.Less, right_value, zero, input.scratch)
			over, over_error := exact_compare(.Greater, right_value, maximum, input.scratch)
			if negative_error != .None {return {}, negative_error}
			if over_error != .None {return {}, over_error}
			if negative || over {return retained_shift_error(input, report, node, right_id, negative)}
		}
		if !is_comparison && (op == .Div || op == .Rem || op == .Modulo) &&
		   (left.mode == .Constant || class == .Integer) &&
		   (right_value.kind == .Integer || right_value.kind == .Rational || right_value.kind == .Float) {
			zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
			is_zero, zero_error := exact_compare(.Equal, right_value, zero, input.scratch)
			if zero_error != .None {return {}, zero_error}
			integer_policy := class == .Integer
			if left.mode == .Constant {
				if left.exact == 0 || u64(left.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
				integer_policy = integer_policy || data.values[int(left.exact) - 1].value.kind == .Integer
			}
			if is_zero && integer_policy && options.zero_policy != .Trap && class != .Integer {
				return retained_expr_uncovered(input, report)
			}
			if is_zero && (!integer_policy || options.zero_policy == .Trap) {
				right_node, right_node_error := syntax.node(input.tree, right_id)
				if right_node_error != .None {return {}, .Invalid_Value}
				message := "Division by zero not allowed"
				if op == .Rem {message = "Division by zero through '%' not allowed"}
				if op == .Modulo {message = "Division by zero through '%%' not allowed"}
				return retained_binary_error(input, report, node, right_node.span, message)
			}
		}
	}
	result := Retained_Operand{mode = .Value, type = result_type, provenance = {input.node, node.span}}
	if is_comparison || logical {
		result.type, error = retained_untyped_basic(data.artifact, .Bool)
		if error != .None {return {}, error}
	}
	if left.mode != .Constant || right.mode != .Constant {
		return retained_binary_runtime_value(input, node, left_id, right_id, left, right, result.type)
	}
	if left.exact == 0 || u64(left.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	left_value := data.values[int(left.exact) - 1].value
	right_value := data.values[int(right.exact) - 1].value
	if shift && left_value.kind != .Integer {return retained_expr_uncovered(input, report)}
	if is_comparison {
		if basic.typed == .String16 || basic.typed == .CString16 {return retained_expr_uncovered(input, report)}
		value, compare_error := exact_compare(comparison, left_value, right_value, input.scratch)
		if compare_error == .Invalid_Value {return retained_expr_uncovered(input, report)}
		if compare_error != .None {return {}, compare_error}
		result.exact, error = retained_store_exact(data, 0, exact_bool(value))
		if error != .None {return {}, error}
		result.mode = .Constant
		return result, .None
	}
	capacity := 16
	for {
		output := make([]u8, capacity, input.scratch)
		if output == nil {return {}, .Allocation_Failed}
		value, fold_error := exact_binary(op, left_value, right_value, options, output, input.scratch)
		if fold_error == .Too_Small {
			delete(output, input.scratch)
			if capacity > max(int) / 2 {return {}, .Too_Large}
			capacity *= 2
			continue
		}
		if fold_error == .Invalid_Value || fold_error == .Division_By_Zero {
			delete(output, input.scratch)
			return retained_expr_uncovered(input, report)
		}
		if fold_error != .None {delete(output, input.scratch); return {}, fold_error}
		converted: [64]u8
		if basic.untyped == .Invalid {
			destination, destination_error := retained_exact_destination(input.description, basic.typed)
			if destination_error == .Invalid_Kind {delete(output, input.scratch); return retained_expr_uncovered(input, report)}
			if destination_error != .None {delete(output, input.scratch); return {}, destination_error}
			checked, represent_error := exact_convert(value, destination, converted[:], input.scratch)
			if represent_error == .Overflow || represent_error == .Truncates || represent_error == .Invalid_Value {
				delete(output, input.scratch)
				return retained_expr_uncovered(input, report)
			}
			if represent_error != .None {delete(output, input.scratch); return {}, represent_error}
			value = checked
		}
		result.exact, error = retained_store_exact(data, 0, value)
		delete(output, input.scratch)
		if error != .None {return {}, error}
		result.mode = .Constant
		return result, .None
	}
}
