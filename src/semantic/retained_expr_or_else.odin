package semantic

import "core:mem"

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_or_else :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return {}, .Invalid_Value}
	operator, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	right, right_error := syntax.next_sibling(input.tree, operator)
	if right_error != .None || right == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, right)
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if after_error != .None || after != 0 || operator_node_error != .None ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Or_Else || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	left_input := input
	left_input.node = left
	value, value_error := check_retained_expression(left_input, report)
	if value_error != .None {return {}, value_error}
	if value.type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	result_type, status_type, split_error := retained_optional_split(input.checker, input.tree, value)
	if split_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if split_error != .None {return {}, split_error}
	valid_status, status_error := retained_optional_failure_valid(data.artifact, status_type)
	if status_error != .None {return {}, status_error}
	if !valid_status {
		_, nil_error := retained_nilable(data.artifact, status_type)
		if nil_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if nil_error != .None {return {}, nil_error}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		spelling, spelling_ok := render_member_type(data.artifact, status_type, input.description, scratch)
		if !spelling_ok {return retained_expr_uncovered(input, report)}
		messages: [1]diagnostic.Message
		labels: [1]diagnostic.Label
		text: [8192]u8
		count, report_error := check_or_optional("or_else", value.provenance.span, spelling, messages[:], labels[:], text[:])
		if report_error != .None {return {}, report_error}
		if count != 1 {return {}, .Invalid_Value}
		messages[0].help = ""
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, messages[0]); diagnostic_error != .None {
			return {}, diagnostic_error
		}
	}
	right_input := input
	right_input.node, right_input.expected_type = right, result_type
	right_input.conditional_call_tree, right_input.conditional_call_root = input.tree, right
	diagnostic_start := 0
	if input.diagnostics != nil {diagnostic_start = input.diagnostics.message_count}
	fallback, fallback_error := check_retained_expression(right_input, report)
	if fallback_error != .None {return {}, fallback_error}
	if fallback.mode == .Invalid {
		if retained_call_diagnostics_clean(input, diagnostic_start) {return retained_expr_uncovered(input, report)}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if fallback.mode == .Type {
		if diagnostic_error := retained_report_nonvalue(input, report, right, false); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if fallback.mode == .No_Value && !fallback.diverges && fallback.call_falls_through {
		_, call, call_error := retained_builtin_unparen(input.tree, right)
		if call_error != .None {return {}, call_error}
		if call.kind != .Call_Expression {return retained_expr_uncovered(input, report)}
		if diagnostic_error := retained_report_nonvalue(input, report, right, true); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if fallback.mode == .No_Value && fallback.diverges {
		if result_type == 0 {
			return {mode = .No_Value, provenance = {input.node, node.span}, optional_exit_statement = true}, .None
		}
		return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	if result_type == 0 {
		if input.diagnostics == nil || fallback.type == 0 ||
		   fallback.mode != .Value && fallback.mode != .Variable && fallback.mode != .Constant {
			return retained_expr_uncovered(input, report)
		}
		underlying, underlying_error := retained_underlying_type(data.artifact, value.type)
		if underlying_error != .None {return {}, underlying_error}
		info, info_error := type_info(data.artifact, underlying)
		if info_error != .None {return {}, info_error}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		scratch := mem.dynamic_arena_allocator(&arena)
		spelling, spelling_ok := render_member_type(data.artifact, value.type, input.description, scratch)
		if !spelling_ok {return retained_expr_uncovered(input, report)}
		messages: [1]diagnostic.Message
		labels: [1]diagnostic.Label
		text: [8192]u8
		count, report_error := check_or_no_value(value.provenance.span, spelling, messages[:], labels[:], text[:])
		if report_error != .None {return {}, report_error}
		if count != 1 {return {}, .Invalid_Value}
		messages[0].help = ""
		notes: [1]string
		if info.kind == .Union {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			hint := "T"
			if input.expected_type != 0 {
				for variant in artifact.symbols {
					if variant.scope != info.members {continue}
					equal, equal_error := types_equal(data.artifact, variant.type, input.expected_type)
					if equal_error != .None {return {}, equal_error}
					if !equal {continue}
					rendered, rendered_ok := render_member_type(data.artifact, input.expected_type, input.description, scratch)
					if !rendered_ok {return retained_expr_uncovered(input, report)}
					hint = rendered
					break
				}
			}
			left_node, left_node_error := syntax.node(input.tree, left)
			if left_node_error != .None || left_node.span.end < left_node.span.start ||
			   left_node.span.end - left_node.span.start > u64((max(int) - 64) / 3) {return {}, .Invalid_Value}
			expression_buffer := make([]u8, int(left_node.span.end - left_node.span.start) * 3 + 64, scratch)
			if expression_buffer == nil {return {}, .Allocation_Failed}
			expression, expression_error := retained_expression_diagnostic_text(input, left, expression_buffer)
			if expression_error == .Invalid_Kind || expression_error == .Too_Small {return retained_expr_uncovered(input, report)}
			if expression_error != .None {return {}, expression_error}
			prefix := "\tSuggestion: was a type assertion such as "
			middle, suffix := ".(", ".? wanted?"
			if len(expression) > (max(int) - len(prefix) - len(middle) - len(suffix) - len(hint) - 5) / 2 {
				return {}, .Too_Large
			}
			note := make([]u8, len(prefix) + 2 * len(expression) + len(hint) + len(middle) + len(suffix) + 5, scratch)
			if note == nil {return {}, .Allocation_Failed}
			at := copy(note, prefix)
			at += copy(note[at:], expression)
			at += copy(note[at:], middle)
			at += copy(note[at:], hint)
			at += copy(note[at:], ") or ")
			at += copy(note[at:], expression)
			at += copy(note[at:], suffix)
			notes[0] = string(note[:at])
			messages[0].notes = notes[:]
		}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, messages[0]); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if fallback.type == 0 || fallback.mode != .Value && fallback.mode != .Variable && fallback.mode != .Constant {
		return retained_expr_uncovered(input, report)
	}
	basic, basic_error := retained_basic_info(data.artifact, fallback.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped == .Uninit {return retained_expr_uncovered(input, report)}
	if basic_error == .None && basic.untyped != .Invalid &&
	   basic.untyped != .Nil {
		target_type := result_type
		for {
			underlying, underlying_error := retained_underlying_type(data.artifact, target_type)
			if underlying_error != .None {return {}, underlying_error}
			info, info_error := type_info(data.artifact, underlying)
			if info_error != .None {return {}, info_error}
			if info.kind == .Array || info.kind == .Matrix {
				target_type = info.elem_a
				continue
			}
			if info.kind != .Any && !(info.kind == .Basic && info.basic.typed == .Any) {
				converted, conversion_error := retained_convert_to_typed(input, fallback, target_type)
				if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value ||
				   conversion_error == .Overflow || conversion_error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if conversion_error != .None {return {}, conversion_error}
				fallback = converted
			}
			break
		}
	}
	assignable, assign_error := retained_is_assignable_to(input, fallback, result_type, true)
	if assign_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if assign_error != .None {return {}, assign_error}
	if !assignable {return retained_expr_uncovered(input, report)}
	if (input.retention_owner != 0 || input.options.no_rtti) &&
	   !(basic_error == .None && basic.untyped == .Nil) {
		target_type := result_type
		for {
			equal, equal_error := types_equal(data.artifact, fallback.type, target_type)
			if equal_error != .None {return {}, equal_error}
			if equal {break}
			underlying, underlying_error := retained_underlying_type(data.artifact, target_type)
			if underlying_error != .None {return {}, underlying_error}
			info, info_error := type_info(data.artifact, underlying)
			if info_error != .None {return {}, info_error}
			if info.kind == .Any || info.kind == .Basic && info.basic.typed == .Any {
				return retained_expr_uncovered(input, report)
			}
			if info.kind != .Array && info.kind != .Matrix {break}
			target_type = info.elem_a
		}
	}
	return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
