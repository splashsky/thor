package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_expr_type_assertion :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	operand_id, operand_error := syntax.first_child(input.tree, input.node)
	if operand_error != .None || operand_id == 0 {return {}, .Invalid_Value}
	dot_id, dot_error := syntax.next_sibling(input.tree, operand_id)
	if dot_error != .None || dot_id == 0 {return {}, .Invalid_Value}
	type_id, type_error := syntax.next_sibling(input.tree, dot_id)
	if type_error != .None || type_id == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, type_id)
	child, child_error := syntax.node(input.tree, operand_id)
	dot, dot_node_error := syntax.node(input.tree, dot_id)
	type_node, type_node_error := syntax.node(input.tree, type_id)
	if after_error != .None || after != 0 || child_error != .None || dot_node_error != .None ||
	   type_node_error != .None || dot.kind != .Operator ||
	   u64(dot.tokens.end) != u64(dot.tokens.start) + 1 ||
	   type_node.kind != .Operator && type_node.kind != .Type_Argument {
		return {}, .Invalid_Value
	}
	dot_token, dot_token_error := syntax.token(input.tree, dot.tokens.start)
	if dot_token_error != .None || dot_token.kind != .Dot || dot_token.span != dot.span {
		return {}, .Invalid_Value
	}
	if type_node.kind == .Operator {
		if u64(type_node.tokens.end) != u64(type_node.tokens.start) + 1 {return {}, .Invalid_Value}
		question, question_error := syntax.token(input.tree, type_node.tokens.start)
		if question_error != .None || question.kind != .Question || question.span != type_node.span {
			return {}, .Invalid_Value
		}
	} else {
		type_child, type_child_error := syntax.first_child(input.tree, type_id)
		if type_child_error != .None || type_child == 0 {return {}, .Invalid_Value}
		type_after, type_after_error := syntax.next_sibling(input.tree, type_child)
		if type_after_error != .None || type_after != 0 {return {}, .Invalid_Value}
	}
	child_input := input
	child_input.node, child_input.expected_type = operand_id, 0
	operand, check_error := check_retained_expression(child_input, report)
	if check_error != .None {return {}, check_error}
	if operand.mode == .Invalid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if operand.type == 0 {return retained_expr_uncovered(input, report)}
	prefix := ""
	if operand.mode == .Constant {
		prefix = "A type assertion cannot be applied to a constant expression: '"
	} else if operand.mode == .Value || operand.mode == .Variable {
		data := (^Retained_Checker_Data)(input.checker)
		basic, basic_error := retained_basic_info(data.artifact, operand.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
		if basic_error == .None && basic.untyped != .Invalid {
			prefix = "A type assertion cannot be applied to an untyped expression: '"
		}
	}
	if prefix == "" {
		if type_node.kind != .Type_Argument || input.options.no_rtti ||
		   operand.mode != .Value && operand.mode != .Variable && operand.mode != .Context {
			return retained_expr_uncovered(input, report)
		}
		data := (^Retained_Checker_Data)(input.checker)
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind == .Pointer {
			base, base_error = retained_underlying_type(data.artifact, info.elem_a)
			if base_error != .None {return {}, base_error}
			info, info_error = type_info(data.artifact, base)
			if info_error != .None {return {}, info_error}
		}
		is_union := info.kind == .Union
		if !is_union && retained_legacy_basic(info) != .Any {return retained_expr_uncovered(input, report)}
		type_child, type_child_error := syntax.first_child(input.tree, type_id)
		if type_child_error != .None || type_child == 0 {return {}, .Invalid_Value}
		type_input := input
		type_input.node, type_input.expected_type = type_child, 0
		destination, destination_error := retained_resolve_type(type_input, report)
		if destination_error != .None {return {}, destination_error}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) ||
		   !retained_type_proven(artifact, destination, &path, 0) {
			return retained_expr_uncovered(input, report)
		}
		if is_union {
			if !info.retained_union || info.members == 0 {return retained_expr_uncovered(input, report)}
			if _, attached := find_policy(artifact, base); attached {return retained_expr_uncovered(input, report)}
			found := false
			for variant in artifact.symbols {
				if variant.scope != info.members {continue}
				if variant.kind != .Variable || variant.type == 0 || member_name(artifact, variant) != "" {
					return retained_expr_uncovered(input, report)
				}
				equal, equal_error := types_equal(data.artifact, variant.type, destination)
				if equal_error != .None {return {}, equal_error}
				found = found || equal
			}
			if !found {return retained_expr_uncovered(input, report)}
		}
		helpers: [2]Symbol_ID
		if !input.checking_policy.no_type_assert {
			availability := retained_body_context(input)
			if availability == .Unknown {return retained_expr_uncovered(input, report)}
			identities := [2]Retained_Runtime_Entity{.Type_Assertion_Check_With_Context, .Type_Assertion_Check2_With_Context}
			if availability == .Unavailable {
				identities = {.Type_Assertion_Check_Contextless, .Type_Assertion_Check2_Contextless}
			}
			for identity, index in identities {
				helper, helper_error := retained_runtime_entity(input, identity)
				if helper_error == .Unresolved || helper_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
				if helper_error != .None {return {}, helper_error}
				helper_info, helper_info_error := symbol_info(data.artifact, helper)
				if helper_info_error != .None {return {}, helper_info_error}
				if helper_info.kind != .Procedure || helper_info.type == 0 {return retained_expr_uncovered(input, report)}
				helper_type, helper_type_error := type_info(data.artifact, helper_info.type)
				if helper_type_error != .None {return {}, helper_type_error}
				if helper_type.kind != .Proc {return retained_expr_uncovered(input, report)}
				helpers[index] = helper
			}
		}
		if input.retention_owner != 0 {
			if is_union {
				dependency_error := artifact_record_retention_dependency(data.artifact, {
					owner = input.retention_owner, type = operand.type, reason = .Type_Info, span = node.span,
				})
				if dependency_error != .None {return {}, dependency_error}
			}
			dependency_error := artifact_record_retention_dependency(data.artifact, {
				owner = input.retention_owner, type = destination, reason = .Type_Info, span = node.span,
			})
			if dependency_error != .None {return {}, dependency_error}
			for helper in helpers {
				if helper == 0 {continue}
				dependency_error = artifact_record_retention_dependency(data.artifact, {
					owner = input.retention_owner, symbol = helper, reason = .Runtime_Support, span = node.span,
				})
				if dependency_error != .None {return {}, dependency_error}
			}
		}
		return {mode = .Optional_Ok, type = destination, provenance = {input.node, node.span}}, .None
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if child.span.end < child.span.start || child.span.end - child.span.start > u64(max(int) - len(prefix) - 1) {
		return {}, .Invalid_Value
	}
	size := int(child.span.end - child.span.start)
	spelling_buffer := make([]u8, max(1, size), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, operand_id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = child.span, message = string(message[:at]),
	})
	if record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
