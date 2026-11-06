package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_compound_uncovered :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Retained_Operand, Error) {
	return {}, {}, retained_uncovered_node(input, report)
}

@(private="package")
retained_compound_binary :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, left: Retained_Operand, left_id, right_id: syntax.Node_ID, operator: syntax.Token) -> (Retained_Operand, Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, {}, error}
	left_node, left_error := syntax.node(input.tree, left_id)
	right_node, right_error := syntax.node(input.tree, right_id)
	if node.kind != .Assignment_Statement || left_error != .None || right_error != .None ||
	   left.provenance != (syntax.Node_Ref{left_id, left_node.span}) ||
	   left_node.span.file != node.span.file || right_node.span.file != node.span.file ||
	   operator.span.file != node.span.file || operator.span.start < node.span.start ||
	   operator.span.end > node.span.end {
		return {}, {}, .Invalid_Value
	}
	op: Exact_Binary
	#partial switch operator.kind {
	case .Add_Assign:       op = .Add
	case .Subtract_Assign:  op = .Sub
	case .Multiply_Assign:  op = .Mul
	case .Divide_Assign:    op = .Div
	case .Remainder_Assign: op = .Rem
	case .Modulo_Assign:    op = .Modulo
	case .And_Assign:       op = .And
	case .Or_Assign:        op = .Or
	case .Xor_Assign:       op = .Xor
	case .And_Not_Assign:   op = .And_Not
	case .Shift_Left_Assign: op = .Shl
	case .Shift_Right_Assign: op = .Shr
	case: return retained_compound_uncovered(input, report)
	}
	if left.mode != .Variable || left.type == 0 {
		return retained_compound_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	if !left.writable_indirect {
		if left.symbol == 0 {return retained_compound_uncovered(input, report)}
		registered, registered_error := retained_lexical_operand(input.checker, input.scope, left.symbol)
		if registered_error == .Unresolved {return retained_compound_uncovered(input, report)}
		if registered_error != .None {return {}, {}, registered_error}
		if registered.mode != .Variable || registered.type != left.type {return retained_compound_uncovered(input, report)}
	}
	base, base_error := retained_underlying_type(data.artifact, left.type)
	if base_error != .None {return {}, {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, {}, info_error}
	if info.kind == .Bit_Set && info.retained_bit_set {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, left.type, &path, 0) {
			return retained_compound_uncovered(input, report)
		}
		if op != .Add && op != .Sub && op != .And && op != .Or && op != .Xor && op != .And_Not {
			return retained_compound_uncovered(input, report)
		}
		right_input := input
		right_input.node, right_input.expected_type = right_id, left.type
		right, right_error := check_retained_expression(right_input, report)
		if right_error != .None {return {}, {}, right_error}
		if right.mode == .Invalid {return {mode = .Invalid}, right, .None}
		if right.type == 0 || right.mode != .Variable && right.mode != .Value && right.mode != .Constant {
			return retained_compound_uncovered(input, report)
		}
		equal, equal_error := types_equal(data.artifact, left.type, right.type)
		if equal_error != .None {return {}, {}, equal_error}
		if !equal {return retained_compound_uncovered(input, report)}
		if right.mode == .Constant && (right.exact == 0 || u64(right.exact) > u64(len(data.values))) {
			return {}, {}, .Invalid_Value
		}
		return {mode = .Value, type = left.type}, right, .None
	}
	basic, basic_error := retained_underlying_basic(data.artifact, left.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, {}, basic_error}
	if basic_error == .Invalid_Kind || basic.typed == .Invalid {
		return retained_compound_uncovered(input, report)
	}
	class, class_error := retained_value_class(data.artifact, left.type)
	if class_error != .None && class_error != .Invalid_Kind {return {}, {}, class_error}
	if class_error == .Invalid_Kind || class != .Integer && class != .Float {
		return retained_compound_uncovered(input, report)
	}
	allowed, allowed_error := retained_binary_allowed(data.artifact, left.type, op)
	if allowed_error != .None {return {}, {}, allowed_error}
	if !allowed {return retained_compound_uncovered(input, report)}
	destination, destination_error := retained_exact_destination(input.description, basic.typed)
	if destination_error != .None && destination_error != .Invalid_Kind {return {}, {}, destination_error}
	if destination_error == .Invalid_Kind {
		return retained_compound_uncovered(input, report)
	}
	right_input := input
	shift := op == .Shl || op == .Shr
	right_input.node, right_input.expected_type = right_id, 0 if shift else left.type
	right, right_check_error := check_retained_expression(right_input, report)
	if right_check_error != .None {return {}, {}, right_check_error}
	if right.mode == .Invalid {return {mode = .Invalid}, right, .None}
	if right.type == 0 || right.mode != .Variable && right.mode != .Value && right.mode != .Constant {
		return retained_compound_uncovered(input, report)
	}
	right_basic, right_basic_error := retained_basic_info(data.artifact, right.type)
	if right_basic_error != .None && right_basic_error != .Invalid_Kind {return {}, {}, right_basic_error}
	if shift {
		right_underlying, underlying_error := retained_underlying_basic(data.artifact, right.type)
		if underlying_error == .Invalid_Kind {return retained_compound_uncovered(input, report)}
		if underlying_error != .None {return {}, {}, underlying_error}
		if right_basic_error == .None && right_basic.untyped != .Invalid {
			if right.mode != .Constant || right_basic.untyped != .Integer && right_basic.untyped != .Rune {
				return retained_compound_uncovered(input, report)
			}
		} else {
			amount_type, amount_error := retained_exact_destination(input.description, right_underlying.typed)
			if amount_error == .Invalid_Kind {return retained_compound_uncovered(input, report)}
			if amount_error != .None {return {}, {}, amount_error}
			if amount_type.kind != .Uint {return retained_compound_uncovered(input, report)}
		}
		if input.description.architecture == "wasm32" || input.description.architecture == "wasm64" {
			if destination.size_bytes > 8 {return retained_compound_uncovered(input, report)}
			if right_underlying.typed != .Invalid {
				amount_type, amount_error := retained_exact_destination(input.description, right_underlying.typed)
				if amount_error != .None {return {}, {}, amount_error}
				if amount_type.size_bytes > 8 {return retained_compound_uncovered(input, report)}
			}
		}
		if right.mode == .Constant {
			if right.exact == 0 || u64(right.exact) > u64(len(data.values)) {return {}, {}, .Invalid_Value}
			value := data.values[int(right.exact) - 1].value
			if value.kind != .Integer {return retained_compound_uncovered(input, report)}
			zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
			maximum := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1024"}, {}, {}, {}}}
			negative, negative_error := exact_compare(.Less, value, zero, input.scratch)
			over, over_error := exact_compare(.Greater, value, maximum, input.scratch)
			if negative_error != .None {return {}, {}, negative_error}
			if over_error != .None {return {}, {}, over_error}
			if negative || over {
				result, shift_error := retained_shift_error(input, report, node, right_id, negative)
				return result, right, shift_error
			}
			if right_basic_error == .None && right_basic.untyped != .Invalid {
				unsigned, unsigned_error := retained_typed_basic(data.artifact, .Uint)
				if unsigned_error != .None {return {}, {}, unsigned_error}
				right, error = retained_convert_to_typed(input, right, unsigned)
				if error != .None {return {}, {}, error}
			}
		}
		return {mode = .Value, type = left.type}, right, .None
	}
	if right_basic_error == .None && right_basic.untyped != .Invalid {
		right, error = retained_convert_to_typed(input, right, left.type)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return retained_compound_uncovered(input, report)
		}
		if error != .None {return {}, {}, error}
	}
	equal, equal_error := types_equal(data.artifact, left.type, right.type)
	if equal_error != .None {return {}, {}, equal_error}
	if !equal {
		return retained_compound_uncovered(input, report)
	}
	helper_free := op == .Add || op == .Sub || op == .And || op == .Or || op == .Xor || op == .And_Not
	if op == .Mul && input.description.architecture != "wasm32" && input.description.architecture != "wasm64" {
		helper_free = true
	}
	if destination.size_bytes > 8 && !helper_free {
		return retained_compound_uncovered(input, report)
	}
	if right.mode == .Constant && (right.exact == 0 || u64(right.exact) > u64(len(data.values))) {
		return {}, {}, .Invalid_Value
	}
	if class == .Integer && right.mode == .Constant && (op == .Div || op == .Rem || op == .Modulo) {
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		is_zero, zero_error := exact_compare(.Equal, data.values[int(right.exact) - 1].value, zero, input.scratch)
		if zero_error != .None {return {}, {}, zero_error}
		if is_zero {
			child, child_error := syntax.first_child(input.tree, 1)
			if child_error != .None {return {}, {}, .Invalid_Value}
			for child != 0 {
				tag, tag_error := syntax.node(input.tree, child)
				if tag_error != .None {return {}, {}, .Invalid_Value}
				if tag.kind == .File_Tag {
					return retained_compound_uncovered(input, report)
				}
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return {}, {}, .Invalid_Value}
			}
			policy, policy_error := retained_integer_zero_policy(input.options)
			if policy_error != .None {return {}, {}, policy_error}
			if policy == .Trap {
				if input.diagnostics == nil {
					return retained_compound_uncovered(input, report)
				}
				message := "Division by zero not allowed"
				if op == .Rem {message = "Division by zero through '%' not allowed"}
				if op == .Modulo {message = "Division by zero through '%%' not allowed"}
				record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM009", severity = .Error, primary = right_node.span, message = message,
				})
				if record_error != .None {return {}, {}, record_error}
				return {mode = .Invalid}, right, .None
			}
		}
	}
	return {mode = .Value, type = left.type}, right, .None
}
