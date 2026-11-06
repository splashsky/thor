package semantic

import "core:mem"

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_optional_exit_expression :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Or_Return_Expression && node.kind != .Or_Branch_Expression ||
	   input.enclosing_procedure == 0 {return retained_expr_uncovered(input, report)}
	if node.parent != 0 && (^Retained_Checker_Data)(input.checker).program_obligations_enabled {
		parent, parent_error := syntax.node(input.tree, node.parent)
		if parent_error != .None {return {}, .Invalid_Value}
		if parent.kind == .Selector_Expression || parent.kind == .Index_Expression ||
		   parent.kind == .Slice_Expression || parent.kind == .Dereference_Expression ||
		   parent.kind == .Call_Expression {
			if obligation_error := retained_program_record_obligation(input.checker, "Postfix_Exit_Parentheses", node.span, node.kind); obligation_error != .None {
				return {}, obligation_error
			}
		}
	}
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node = child
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	if value.mode == .Type && (^Retained_Checker_Data)(input.checker).program_obligations_enabled {
		consumed, consumed_error := retained_required_call_consumed(input)
		if consumed_error != .None {return {}, consumed_error}
		if !consumed {
			if obligation_error := retained_program_record_obligation(input.checker, "Optional_Type_Statement", node.span, node.kind); obligation_error != .None {
				return {}, obligation_error
			}
		}
	}
	return retained_check_optional_exit(input, report, value)
}

@(private="package", require_results)
retained_check_optional_exit :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, value: Retained_Operand) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Or_Return_Expression && node.kind != .Or_Branch_Expression ||
	   input.enclosing_procedure == 0 {
		return retained_expr_uncovered(input, report)
	}
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	child_node, child_node_error := syntax.node(input.tree, child)
	if child_node_error != .None || value.provenance.id != child || value.provenance.span != child_node.span {
		return {}, .Invalid_Value
	}
	operator, operator_error := syntax.next_sibling(input.tree, child)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	next, next_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || next_error != .None ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	if next != 0 {
		if node.kind != .Or_Branch_Expression {return {}, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, next)
		if after_error != .None || after != 0 {return {}, .Invalid_Value}
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	if node.kind == .Or_Return_Expression && token.kind != .Kw_Or_Return ||
	   node.kind == .Or_Branch_Expression && token.kind != .Kw_Or_Break && token.kind != .Kw_Or_Continue {
		return {}, .Invalid_Value
	}
	if value.mode == .Invalid {
		result := value
		result.provenance = {input.node, node.span}
		return result, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	typeid_hint := false
	if value.mode == .Type && input.expected_type != 0 {
		underlying, underlying_error := retained_underlying_type(data.artifact, input.expected_type)
		if underlying_error != .None {return {}, underlying_error}
		info, info_error := type_info(data.artifact, underlying)
		if info_error != .None {return {}, info_error}
		if info.kind == .Poly {return retained_expr_uncovered(input, report)}
		if retained_legacy_basic(info) == .Typeid {
			if input.options.no_rtti {return retained_expr_uncovered(input, report)}
			typeid_hint = true
			if input.retention_owner != 0 {
				if dependency_error := artifact_record_retention_dependency(data.artifact, {
					owner = input.retention_owner, type = value.type, reason = .Type_Info, span = child_node.span,
				}); dependency_error != .None {return {}, dependency_error}
			}
		}
	}
	if value.mode == .No_Value || value.mode == .Type && !typeid_hint {
		if value.mode == .No_Value {
			call, unwrapped, unwrap_error := retained_builtin_unparen(input.tree, child)
			if unwrap_error != .None {return {}, unwrap_error}
			if unwrapped.kind != .Call_Expression {
				return retained_expr_uncovered(input, report)
			}
			callee, callee_error := syntax.first_child(input.tree, call)
			if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
			resolved_callee, callee_node, callee_node_error := retained_builtin_unparen(input.tree, callee)
			if callee_node_error != .None {return {}, callee_node_error}
			if callee_node.kind == .Basic_Directive {
				hash, hash_error := syntax.first_child(input.tree, resolved_callee)
				if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
				name, name_error := syntax.next_sibling(input.tree, hash)
				if name_error != .None || name == 0 {return {}, .Invalid_Value}
				name_node, name_node_error := syntax.node(input.tree, name)
				view, view_error := source.view(input.snapshot)
				if name_node_error != .None || view_error != .None || name_node.kind != .Name ||
				   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
				   name_node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
				directive := view.text[int(name_node.span.start):int(name_node.span.end)]
				if directive == "panic" || directive == "assert" {
					return {mode = .Invalid, provenance = {input.node, node.span}}, .None
				}
			}
			if !value.call_falls_through && !value.diverges {return retained_expr_uncovered(input, report)}
		}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		if child_node.span.end < child_node.span.start ||
		   child_node.span.end - child_node.span.start > u64((max(int) - 64) / 2) {
			return {}, .Invalid_Value
		}
		buffer := make([]u8, int(child_node.span.end - child_node.span.start) * 2 + 64, input.scratch)
		if buffer == nil {return {}, .Allocation_Failed}
		defer delete(buffer, input.scratch)
		spelling, spelling_error := retained_expression_diagnostic_text(input, child, buffer)
		if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {
			return retained_expr_uncovered(input, report)
		}
		if spelling_error != .None {return {}, spelling_error}
		suffix := "' is not an expression but a type"
		if value.mode == .No_Value {suffix = "' call does not return a value and cannot be used as a value"}
		if len(spelling) > max(int) - len(suffix) - 1 {return {}, .Too_Large}
		message := make([]u8, 1 + len(spelling) + len(suffix), input.scratch)
		if message == nil {return {}, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, "'")
		at += copy(message[at:], spelling)
		at += copy(message[at:], suffix)
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = child_node.span, message = string(message[:at]),
		}); diagnostic_error != .None {return {}, diagnostic_error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	resolution, resolution_error := retained_resolve_branch_target(
		input, node.kind == .Or_Branch_Expression, token.kind == .Kw_Or_Continue, false,
	)
	if resolution_error != .None {return {}, resolution_error}
	if !resolution.procedure_found || resolution.uncovered_context {return retained_expr_uncovered(input, report)}
	success, failure: Type_ID
	if typeid_hint {
		failure = value.type
	} else {
		split_success, split_failure, split_error := retained_optional_split(input.checker, input.tree, value)
		if split_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
		if split_error != .None {return {}, split_error}
		success, failure = split_success, split_failure
	}
	class, class_error := retained_value_class(data.artifact, failure)
	if class_error != .None && class_error != .Invalid_Kind {return {}, class_error}
	boolean_failure := class_error == .None && class == .Bool
	if !boolean_failure {
		valid, valid_error := retained_optional_failure_valid(data.artifact, failure)
		if valid_error != .None {return {}, valid_error}
		if !valid {
			_, nil_error := retained_nilable(data.artifact, failure)
			if nil_error == .Invalid_Kind {
				return retained_expr_uncovered(input, report)
			}
			if nil_error != .None {return {}, nil_error}
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
			defer mem.dynamic_arena_destroy(&arena)
			scratch := mem.dynamic_arena_allocator(&arena)
			spelling, spelling_ok := render_member_type(data.artifact, failure, input.description, scratch)
			if !spelling_ok {return retained_expr_uncovered(input, report)}
			messages: [1]diagnostic.Message
			labels: [1]diagnostic.Label
			text: [8192]u8
			name := "or_return"
			if token.kind == .Kw_Or_Break {name = "or_break"}
			if token.kind == .Kw_Or_Continue {name = "or_continue"}
			diagnostic_count, report_error := check_or_optional(name, value.provenance.span, spelling, messages[:], labels[:], text[:])
			if report_error != .None {return {}, report_error}
			if diagnostic_count != 1 {return {}, .Invalid_Value}
			messages[0].help = ""
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, messages[0]); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			if node.kind == .Or_Branch_Expression {
				prefix := "'or_break' requires a boolean or nil-able type, got "
				if token.kind == .Kw_Or_Continue {prefix = "'or_continue' requires a boolean or nil-able type, got "}
				if len(spelling) > max(int) - len(prefix) {return {}, .Too_Large}
				buffer := make([]u8, len(prefix) + len(spelling), scratch)
				if buffer == nil {return {}, .Allocation_Failed}
				at := copy(buffer, prefix)
				at += copy(buffer[at:], spelling)
				if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM034", severity = .Error, primary = node.span, message = string(buffer[:at]),
				}); diagnostic_error != .None {return {}, diagnostic_error}
			}
		}
	}
	result := Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}, optional_exit_statement = true}
	if success != 0 {result.mode, result.type = .Value, success}
	if node.kind == .Or_Branch_Expression {
		if token.kind == .Kw_Or_Break {
			if flow_error := retained_optional_break_flow(input, resolution.termination_target); flow_error != .None {return {}, flow_error}
		}
		if next != 0 {
			label_error := retained_stmt_labeled_branch(input, next, token.kind == .Kw_Or_Continue, report, true)
			return result, label_error
		}
		if resolution.target == 0 {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			message := "'or_break' only allowed in non-inline loops or 'switch' statements"
			if token.kind == .Kw_Or_Continue {message = "'or_continue' only allowed in non-inline loops"}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = {token.span.file, token.span.start, token.span.start},
				message = message,
			}); diagnostic_error != .None {return {}, diagnostic_error}
		}
		if resolution.in_defer {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			message := "'or_break' cannot be used within a 'defer'"
			if token.kind == .Kw_Or_Continue {message = "'or_continue' cannot be used within a 'defer'"}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span, message = message,
			}); diagnostic_error != .None {return {}, diagnostic_error}
		}
		return result, .None
	}
	count, count_error := proc_result_count(data.artifact, input.enclosing_procedure)
	if count_error != .None {return {}, count_error}
	if count != 0 {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		signature := artifact.types[int(input.enclosing_procedure) - 1]
		last := Type_ID(0)
		named := false
		for result in artifact.symbols {
			if result.scope != signature.results {continue}
			if last == 0 {named = result.name_len != 0}
			last = result.type
		}
		if last == 0 {return retained_expr_uncovered(input, report)}
		if count > 1 && !named {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return",
			}); diagnostic_error != .None {return {}, diagnostic_error}
		}
		last_class, last_error := retained_value_class(data.artifact, last)
		if last_error != .None && last_error != .Invalid_Kind {return {}, last_error}
		if !boolean_failure || last_error == .Invalid_Kind || last_class != .Bool {
			assignable, assign_error := retained_is_assignable_to(input, {mode = .Value, type = failure}, last, false)
			if assign_error == .Invalid_Kind || assign_error == .Uncovered_Construct {
				return retained_expr_uncovered(input, report)
			}
			if assign_error != .None {return {}, assign_error}
			if !assignable {
				if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
				arena: mem.Dynamic_Arena
				mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
				defer mem.dynamic_arena_destroy(&arena)
				scratch := mem.dynamic_arena_allocator(&arena)
				actual, actual_ok := render_member_type(data.artifact, failure, input.description, scratch)
				expected, expected_ok := render_member_type(data.artifact, last, input.description, scratch)
				if !actual_ok || !expected_ok {return retained_expr_uncovered(input, report)}
				messages: [1]diagnostic.Message
				labels: [1]diagnostic.Label
				text: [8192]u8
				diagnostic_count, report_error := check_or_return_end(node.span, actual, expected, messages[:], labels[:], text[:], scratch)
				if report_error != .None {return {}, report_error}
				if diagnostic_count != 1 {return {}, .Invalid_Value}
				if count > 1 {
					parts := make([]string, count, scratch)
					if parts == nil {return {}, .Allocation_Failed}
					part_count := 0
					note_prefix := "\tProcedure return value types: ("
					size := len(note_prefix) + 1
					for member in artifact.symbols {
						if member.scope != signature.results {continue}
						if part_count >= count {return {}, .Invalid_Value}
						part, part_ok := render_member_type(data.artifact, member.type, input.description, scratch)
						if !part_ok {return retained_expr_uncovered(input, report)}
						if len(part) > max(int) - size - 2 {return {}, .Too_Large}
						size += len(part)
						if part_count != 0 {size += 2}
						parts[part_count] = part
						part_count += 1
					}
					if part_count != count {return {}, .Invalid_Value}
					buffer := make([]u8, size, scratch)
					if buffer == nil {return {}, .Allocation_Failed}
					at := copy(buffer, note_prefix)
					for part, index in parts {
						if index != 0 {at += copy(buffer[at:], ", ")}
						at += copy(buffer[at:], part)
					}
					at += copy(buffer[at:], ")")
					notes := [1]string{string(buffer[:at])}
					messages[0].notes = notes[:]
					if record_error := retained_record_diagnostic(input.diagnostics, messages[0]); record_error != .None {
						return {}, record_error
					}
				} else {
					if record_error := retained_record_diagnostic(input.diagnostics, messages[0]); record_error != .None {
						return {}, record_error
					}
				}
			} else if input.retention_owner != 0 || input.options.no_rtti {
				equal, equal_error := types_equal(data.artifact, failure, last)
				if equal_error != .None {return {}, equal_error}
				if !equal {
					underlying, underlying_error := retained_underlying_type(data.artifact, last)
					if underlying_error != .None {return {}, underlying_error}
					info, info_error := type_info(data.artifact, underlying)
					if info_error != .None {return {}, info_error}
					if info.kind == .Any || info.kind == .Basic && info.basic.typed == .Any {
						return retained_expr_uncovered(input, report)
					}
				}
			}
		}
	} else {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = node.span,
			message = "'or_return' requires the current procedure to have at least one return value",
		}); diagnostic_error != .None {return {}, diagnostic_error}
	}
	if resolution.in_defer {
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = node.span,
			message = "'or_return' cannot be used within a defer statement",
		}); diagnostic_error != .None {return {}, diagnostic_error}
	}
	return result, .None
}
