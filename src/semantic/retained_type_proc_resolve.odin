package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
Retained_Proc_Part :: struct {
	type_node: syntax.Node_ID,
	variadic: bool,
	c_vararg: bool,
	invalid_c_vararg: bool,
	any_int: bool,
	no_alias: bool,
	no_broadcast: bool,
	using_param: bool,
	default_node: syntax.Node_ID,
}

@(private="package")
Retained_Proc_Checking_Tags :: struct {
	bounds_set, no_bounds_check: bool,
	assert_set, no_type_assert: bool,
}

@(private="package", require_results)
retained_proc_inferred_default :: proc(input: Retained_Check_Input, part: Retained_Proc_Part, report: ^Uncovered_Report, result := false) -> (Retained_Operand, Error) {
	if part.type_node != 0 || part.default_node == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = part.default_node, 0
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	value, is_nil, error := retained_checked_parameter_default(nested, 0, report, !result)
	if error != .None {return {}, error}
	if is_nil || value.type == 0 || input.diagnostics != nil && input.diagnostics.message_count != before {
		return {}, retained_uncovered_node(nested, report)
	}
	return value, .None
}

@(private="package", require_results)
retained_proc_parameters :: proc(tree: syntax.Tree, procedure: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	operator, operator_error := syntax.first_child(tree, procedure)
	if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
	list, list_error := syntax.next_sibling(tree, operator)
	if list_error != .None || list == 0 {return 0, .Invalid_Value}
	node, node_error := syntax.node(tree, list)
	if node_error != .None {return 0, .Invalid_Value}
	if node.kind == .Calling_Convention {
		list, list_error = syntax.next_sibling(tree, list)
		if list_error != .None || list == 0 {return 0, .Invalid_Value}
		node, node_error = syntax.node(tree, list)
		if node_error != .None {return 0, .Invalid_Value}
	}
	if node.kind != .Parameter_List {return 0, .Invalid_Value}
	return list, .None
}

@(private="package", require_results)
retained_proc_using_name :: proc(input: Retained_Check_Input, part: syntax.Node_ID) -> (string, source.Span, Error) {
	prefix, prefix_error := syntax.first_child(input.tree, part)
	if prefix_error != .None || prefix == 0 {return "", {}, .Invalid_Value}
	list, list_error := syntax.next_sibling(input.tree, prefix)
	if list_error != .None || list == 0 {return "", {}, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	if list_node_error != .None || list_node.kind != .Name_List {return "", {}, .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, list)
	if name_error != .None || name == 0 {return "", {}, .Invalid_Value}
	node, node_error := syntax.node(input.tree, name)
	after, after_error := syntax.next_sibling(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if node_error != .None || after_error != .None || view_error != .None ||
	   node.kind != .Name || after != 0 || node.span.end < node.span.start ||
	   node.span.end > u64(len(view.text)) {return "", {}, .Invalid_Value}
	return view.text[int(node.span.start):int(node.span.end)], node.span, .None
}

@(private="package", require_results)
retained_proc_using_validate :: proc(input: Retained_Check_Input, procedure: syntax.Node_ID, params, results: Scope_ID, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	list, list_error := retained_proc_parameters(input.tree, procedure)
	if list_error != .None {return list_error}
	previous := make([dynamic]Symbol_ID, 0, 0, input.scratch)
	defer delete(previous)
	part, part_error := syntax.first_child(input.tree, list)
	if part_error != .None {return .Invalid_Value}
	for part != 0 {
		info, info_error := retained_proc_part_type(input, part, false, report)
		if info_error != .None {return info_error}
		if info.using_param {
			name, span, name_error := retained_proc_using_name(input, part)
			if name_error != .None {return name_error}
			carrier := scope_member(artifact, params, name, false)
			if carrier == 0 || artifact.symbols[int(carrier) - 1].span != span {
				uncovered := input
				uncovered.node = part
				return retained_uncovered_node(uncovered, report)
			}
			base, _, base_error := retained_field_base(artifact, artifact.symbols[int(carrier) - 1].type)
			if base_error != .None {return base_error}
			members := artifact.types[int(base) - 1].members
			conflicts := 0
			conflict_name := ""
			for field in artifact.symbols {
				if field.scope != members {continue}
				field_name := member_name(artifact, field)
				if field_name == "" || field_name == "_" {continue}
				conflict := scope_member(artifact, params, field_name, false) != 0 ||
				            scope_member(artifact, results, field_name, false) != 0
				for prior in previous {
					prior_base, _, prior_error := retained_field_base(artifact, artifact.symbols[int(prior) - 1].type)
					if prior_error != .None {return prior_error}
					if scope_member(artifact, artifact.types[int(prior_base) - 1].members, field_name, false) != 0 {
						conflict = true
					}
				}
				if conflict {
					conflicts += 1
					conflict_name = field_name
				}
			}
			if conflicts > 1 {
				uncovered := input
				uncovered.node = part
				return retained_uncovered_node(uncovered, report)
			}
			if conflicts == 1 {
				if input.diagnostics == nil {
					uncovered := input
					uncovered.node = part
					return retained_uncovered_node(uncovered, report)
				}
				if diagnostic_error := retained_proc_using_collision(input, name, conflict_name, span); diagnostic_error != .None {
					return diagnostic_error
				}
			}
			if append(&previous, carrier) != 1 {return .Allocation_Failed}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_proc_optional_count :: proc(input: Retained_Check_Input, procedure, params, results: syntax.Node_ID, optional: Retained_Proc_Optional, report: ^Uncovered_Report, suppress := false) -> (bool, Error) {
	if optional == .None {return false, .None}
	count := 0
	if results != 0 {
		part, part_error := syntax.first_child(input.tree, results)
		if part_error != .None {return false, .Invalid_Value}
		for part != 0 {
			node, node_error := syntax.node(input.tree, part)
			if node_error != .None {return false, .Invalid_Value}
			names := syntax.Node_ID(0)
			if node.kind == .Parameter_Declaration {
				first, first_error := syntax.first_child(input.tree, part)
				if first_error != .None || first == 0 {return false, .Invalid_Value}
				first_node, first_node_error := syntax.node(input.tree, first)
				if first_node_error != .None {return false, .Invalid_Value}
				if first_node.kind == .Name_List {names = first}
			}
			if names == 0 {
				if count == max(int) {return false, .Too_Large}
				count += 1
			} else {
				name, name_error := syntax.first_child(input.tree, names)
				if name_error != .None || name == 0 {return false, .Invalid_Value}
				for name != 0 {
					if count == max(int) {return false, .Too_Large}
					count += 1
					name, name_error = syntax.next_sibling(input.tree, name)
					if name_error != .None {return false, .Invalid_Value}
				}
			}
			part, part_error = syntax.next_sibling(input.tree, part)
			if part_error != .None {return false, .Invalid_Value}
		}
	}
	if count == 2 {return false, .None}
	if suppress {return true, .None}
	uncovered := input
	uncovered.node = procedure
	if input.diagnostics == nil {return false, retained_uncovered_node(uncovered, report)}
	procedure_node, procedure_error := syntax.node(input.tree, procedure)
	last_node, last_error := syntax.node(input.tree, results if results != 0 else params)
	if procedure_error != .None || last_error != .None || procedure_node.span.file != last_node.span.file ||
	   last_node.span.end < procedure_node.span.start {return false, .Invalid_Value}
	digits: [20]u8
	at := len(digits)
	number := count
	for {
		at -= 1
		digits[at] = u8('0') + u8(number % 10)
		number /= 10
		if number == 0 {break}
	}
	message: [160]u8
	length := copy(message[:], "A procedure type with the #optional_ok tag requires 2 return values, got ")
	if optional == .Allocator_Error {
		length = copy(message[:], "A procedure type with the #optional_allocator_error tag requires 2 return values, got ")
	}
	length += copy(message[length:], digits[at:])
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM082", severity = .Error,
		primary = {procedure_node.span.file, procedure_node.span.start, last_node.span.end},
		message = string(message[:length]),
	})
	if diagnostic_error != .None {return false, diagnostic_error}
	return true, .None
}

@(private="package", require_results)
retained_proc_optional_boolean :: proc(input: Retained_Check_Input, procedure: syntax.Node_ID, results: Scope_ID, report: ^Uncovered_Report) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	count := 0
	second: Symbol
	for symbol in data.symbols {
		if symbol.scope != results {continue}
		count += 1
		if count == 2 {second = symbol}
	}
	if count != 2 || second.kind != .Variable || second.type == 0 {return false, .Invalid_Value}
	uncovered := input
	uncovered.node = procedure
	path: [65]Type_ID
	if !retained_type_proven(data, second.type, &path, 0) {return false, retained_uncovered_node(uncovered, report)}
	base, base_error := retained_underlying_type(checker.artifact, second.type)
	if base_error != .None {return false, base_error}
	basic := retained_legacy_basic(data.types[int(base) - 1])
	#partial switch basic {
	case .Bool, .B8, .B16, .B32, .B64: return false, .None
	}
	if input.diagnostics == nil {return false, retained_uncovered_node(uncovered, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, second.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return false, retained_uncovered_node(uncovered, report)}
	prefix := "Second return value of an #optional_ok procedure must be a boolean, got "
	if len(spelling) > max(int) - len(prefix) {return false, .Too_Large}
	message := make([]u8, len(prefix) + len(spelling), input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	length := copy(message, prefix)
	length += copy(message[length:], spelling)
	point := source.Span{second.span.file, second.span.start, second.span.start}
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM083", severity = .Error, primary = point, message = string(message[:length]),
	})
	if diagnostic_error != .None {return false, diagnostic_error}
	return true, .None
}

@(private="package", require_results)
retained_proc_optional_allocator :: proc(input: Retained_Check_Input, procedure, result_list: syntax.Node_ID, results: Scope_ID, expected: Type_ID, report: ^Uncovered_Report) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	count := 0
	second: Symbol
	for symbol in data.symbols {
		if symbol.scope != results {continue}
		count += 1
		if count == 2 {second = symbol}
	}
	if count != 2 || second.kind != .Variable || second.type == 0 {return false, .Invalid_Value}
	uncovered := input
	uncovered.node = procedure
	path: [65]Type_ID
	if !retained_type_proven(data, second.type, &path, 0) || !retained_type_proven(data, expected, &path, 0) {
		return false, retained_uncovered_node(uncovered, report)
	}
	equal, equal_error := types_equal(checker.artifact, second.type, expected)
	if equal_error != .None {return false, equal_error}
	if equal {return false, .None}
	if input.diagnostics == nil {return false, retained_uncovered_node(uncovered, report)}
	procedure_node, procedure_error := syntax.node(input.tree, procedure)
	result_node, result_error := syntax.node(input.tree, result_list)
	if procedure_error != .None || result_error != .None || procedure_node.span.file != result_node.span.file ||
	   result_node.span.end < procedure_node.span.start {return false, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, second.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return false, retained_uncovered_node(uncovered, report)}
	prefix := "A procedure type with the #optional_allocator_error expects a `runtime.Allocator_Error`, got '"
	if len(spelling) > max(int) - len(prefix) - 1 {return false, .Too_Large}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	length := copy(message, prefix)
	length += copy(message[length:], spelling)
	message[length] = '\''
	length += 1
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM084", severity = .Error,
		primary = {procedure_node.span.file, procedure_node.span.start, result_node.span.end},
		message = string(message[:length]),
	})
	if diagnostic_error != .None {return false, diagnostic_error}
	return true, .None
}

@(private="package", require_results)
retained_proc_using_collision :: proc(input: Retained_Check_Input, name, field: string, span: source.Span) -> Error {
	prefix, middle := "Namespace collision while 'using' procedure argument '", "' of: "
	if len(name) > max(int) - len(prefix) - len(middle) || len(field) > max(int) - len(prefix) - len(middle) - len(name) {
		return .Too_Large
	}
	message := make([]u8, len(prefix) + len(name) + len(middle) + len(field), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], middle)
	copy(message[at:], field)
	if len(field) > (max(int) - len(" != ")) / 2 {return .Too_Large}
	note := make([]u8, 2 * len(field) + len(" != "), input.scratch)
	if note == nil {return .Allocation_Failed}
	defer delete(note, input.scratch)
	at = copy(note, field)
	at += copy(note[at:], " != ")
	copy(note[at:], field)
	notes := [1]string{string(note)}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM001", severity = .Error, primary = {span.file, span.start, span.start},
		message = string(message), notes = notes[:],
	})
}

@(private="package", require_results)
retained_proc_optional_tag :: proc(input: Retained_Check_Input, list: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Proc_Optional, Retained_Proc_Checking_Tags, Error) {
	uncovered := input
	uncovered.node = list
	list_node, list_error := syntax.node(input.tree, list)
	if list_error != .None {return .None, {}, .Invalid_Value}
	if list_node.kind != .Procedure_Tag_List {return .None, {}, retained_uncovered_node(uncovered, report)}
	tag, tag_error := syntax.first_child(input.tree, list)
	if tag_error != .None {return .None, {}, .Invalid_Value}
	if tag == 0 {return .None, {}, retained_uncovered_node(uncovered, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .None, {}, .Invalid_Value}
	boolean, allocator := false, false
	checking: Retained_Proc_Checking_Tags
	for tag != 0 {
		tag_node, tag_node_error := syntax.node(input.tree, tag)
		if tag_node_error != .None {return .None, {}, .Invalid_Value}
		if tag_node.kind != .Procedure_Tag {return .None, {}, retained_uncovered_node(uncovered, report)}
		hash, hash_error := syntax.first_child(input.tree, tag)
		if hash_error != .None || hash == 0 {return .None, {}, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, hash)
		if name_error != .None {return .None, {}, .Invalid_Value}
		if name == 0 {return .None, {}, retained_uncovered_node(uncovered, report)}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name_node, name_node_error := syntax.node(input.tree, name)
		extra, extra_error := syntax.next_sibling(input.tree, name)
		if hash_node_error != .None || name_node_error != .None || extra_error != .None ||
		   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .None, {}, .Invalid_Value
		}
		if hash_node.kind != .Operator || name_node.kind != .Name || extra != 0 {
			return .None, {}, retained_uncovered_node(uncovered, report)
		}
		hash_token, token_error := syntax.token(input.tree, hash_node.tokens.start)
		if token_error != .None {return .None, {}, .Invalid_Value}
		if hash_token.kind != .Hash || u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 {
			return .None, {}, retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		switch spelling {
		case "optional_ok":
			if boolean {return .None, {}, retained_uncovered_node(uncovered, report)}
			boolean = true
		case "optional_allocator_error":
			if allocator {return .None, {}, retained_uncovered_node(uncovered, report)}
			allocator = true
		case "bounds_check", "no_bounds_check":
			if checking.bounds_set {return .None, {}, retained_uncovered_node(uncovered, report)}
			checking.bounds_set, checking.no_bounds_check = true, spelling == "no_bounds_check"
		case "type_assert", "no_type_assert":
			if checking.assert_set {return .None, {}, retained_uncovered_node(uncovered, report)}
			checking.assert_set, checking.no_type_assert = true, spelling == "no_type_assert"
		case: return .None, {}, retained_uncovered_node(uncovered, report)
		}
		tag, tag_error = syntax.next_sibling(input.tree, tag)
		if tag_error != .None {return .None, {}, .Invalid_Value}
	}
	if boolean && allocator {return .Both, checking, .None}
	if boolean {return .Boolean, checking, .None}
	if allocator {return .Allocator_Error, checking, .None}
	return .None, checking, .None
}

@(private="package", require_results)
retained_proc_optional_conflict :: proc(input: Retained_Check_Input, procedure, results: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = procedure
	if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	procedure_node, procedure_error := syntax.node(input.tree, procedure)
	result_node, result_error := syntax.node(input.tree, results)
	if procedure_error != .None || result_error != .None || procedure_node.span.file != result_node.span.file ||
	   result_node.span.end < procedure_node.span.start {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM085", severity = .Error,
		primary = {procedure_node.span.file, procedure_node.span.start, result_node.span.end},
		message = "A procedure type cannot have both an #optional_ok tag and #optional_allocator_error",
	})
}

@(private="package", require_results)
retained_proc_part_type :: proc(input: Retained_Check_Input, part: syntax.Node_ID, result: bool, report: ^Uncovered_Report) -> (Retained_Proc_Part, Error) {
	node, error := syntax.node(input.tree, part)
	if error != .None {return {}, .Invalid_Value}
	uncovered := input
	uncovered.node = part
	if node.kind != .Parameter_Declaration {
		if !result || node.kind == .Operator {return {}, retained_uncovered_node(uncovered, report)}
		return {type_node = part}, .None
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return {}, .Invalid_Value}
	c_vararg := false
	any_int := false
	no_alias := false
	no_broadcast := false
	using_param := false
	if first_node.kind == .Parameter_Prefix_List {
		prefix, prefix_error := syntax.first_child(input.tree, first)
		if prefix_error != .None || prefix == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, prefix)
		prefix_node, prefix_node_error := syntax.node(input.tree, prefix)
		if next_error != .None || prefix_node_error != .None {return {}, .Invalid_Value}
		if next != 0 || prefix_node.kind != .Parameter_Prefix {return {}, retained_uncovered_node(uncovered, report)}
		hash, hash_error := syntax.first_child(input.tree, prefix)
		if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, hash)
		if name_error != .None {return {}, .Invalid_Value}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		if hash_node_error != .None || hash_node.kind != .Operator ||
		   u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 {return {}, .Invalid_Value}
		hash_token, hash_token_error := syntax.token(input.tree, hash_node.tokens.start)
		if hash_token_error != .None {return {}, .Invalid_Value}
		if name == 0 {
			enabled, supported, policy_error := retained_body_using_policy(input)
			if policy_error != .None {return {}, policy_error}
			if result || hash_token.kind != .Kw_Using || hash_token.span != hash_node.span ||
			   !supported || !enabled {return {}, retained_uncovered_node(uncovered, report)}
			list_node, list_node_error := syntax.node(input.tree, node.parent)
			if list_node_error != .None || list_node.kind != .Parameter_List {return {}, .Invalid_Value}
			type_node, type_node_error := syntax.node(input.tree, list_node.parent)
			if type_node_error != .None || type_node.kind != .Procedure_Type {return {}, .Invalid_Value}
			parent, parent_error := syntax.node(input.tree, type_node.parent)
			if parent_error != .None || parent.kind != .Procedure_Expression {
				return {}, retained_uncovered_node(uncovered, report)
			}
			using_param = true
		} else {
		name_node, name_node_error := syntax.node(input.tree, name)
		extra, extra_error := syntax.next_sibling(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if hash_node_error != .None || name_node_error != .None || extra_error != .None || view_error != .None ||
		   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return {}, .Invalid_Value
		}
		if hash_node.kind != .Operator || name_node.kind != .Name || extra != 0 {
			return {}, retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if spelling == "c_vararg" {
			c_vararg = true
		} else if spelling == "any_int" && !result {
			any_int = true
		} else if spelling == "no_alias" && !result {
			no_alias = true
		} else if spelling == "no_broadcast" && !result {
			no_broadcast = true
		} else {
			return {}, retained_uncovered_node(uncovered, report)
		}
		if hash_token.kind != .Hash || u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 {
			return {}, retained_uncovered_node(uncovered, report)
		}
		}
		first, first_error = syntax.next_sibling(input.tree, first)
		if first_error != .None || first == 0 {return {}, .Invalid_Value}
		first_node, first_node_error = syntax.node(input.tree, first)
		if first_node_error != .None {return {}, .Invalid_Value}
	}
	type_node := first
	if first_node.kind == .Name_List {
		colon, colon_error := syntax.next_sibling(input.tree, first)
		if colon_error != .None || colon == 0 {return {}, .Invalid_Value}
		colon_node, colon_node_error := syntax.node(input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator {return {}, .Invalid_Value}
		type_node, error = syntax.next_sibling(input.tree, colon)
		if error != .None || type_node == 0 {return {}, retained_uncovered_node(uncovered, report)}
		candidate, candidate_error := syntax.node(input.tree, type_node)
		if candidate_error != .None {return {}, .Invalid_Value}
		if candidate.kind == .Operator && candidate.tokens.end == candidate.tokens.start + 1 {
			token, token_error := syntax.token(input.tree, candidate.tokens.start)
			if token_error != .None || token.span != candidate.span {return {}, .Invalid_Value}
			if token.kind == .Assign {
				default_node, default_error := syntax.next_sibling(input.tree, type_node)
				if default_error != .None || default_node == 0 {return {}, .Invalid_Value}
				after, after_error := syntax.next_sibling(input.tree, default_node)
				if after_error != .None || after != 0 {return {}, .Invalid_Value}
				return {any_int = any_int, no_alias = no_alias, no_broadcast = no_broadcast, using_param = using_param, default_node = default_node, invalid_c_vararg = c_vararg}, .None
			}
		}
	}
	next, next_error := syntax.next_sibling(input.tree, type_node)
	if next_error != .None {return {}, .Invalid_Value}
	default_node := syntax.Node_ID(0)
	if next != 0 {
		operator, operator_error := syntax.node(input.tree, next)
		if operator_error != .None {return {}, .Invalid_Value}
		if operator.kind != .Operator || operator.tokens.end != operator.tokens.start + 1 {
			return {}, retained_uncovered_node(uncovered, report)
		}
		token, token_error := syntax.token(input.tree, operator.tokens.start)
		if token_error != .None {return {}, .Invalid_Value}
		if token.kind != .Assign || token.span != operator.span {return {}, retained_uncovered_node(uncovered, report)}
		default_node, next_error = syntax.next_sibling(input.tree, next)
		if next_error != .None || default_node == 0 {return {}, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, default_node)
		if after_error != .None {return {}, .Invalid_Value}
		if after != 0 {return {}, retained_uncovered_node(uncovered, report)}
	}
	type_info, type_error := syntax.node(input.tree, type_node)
	if type_error != .None {return {}, .Invalid_Value}
	if type_info.kind != .Variadic_Type {
		return {type_node = type_node, any_int = any_int, no_alias = no_alias, no_broadcast = no_broadcast, using_param = using_param, default_node = default_node, invalid_c_vararg = c_vararg}, .None
	}
	if result || any_int || no_alias || using_param {return {}, retained_uncovered_node(uncovered, report)}
	if first_node.kind == .Name_List {
		name, name_error := syntax.first_child(input.tree, first)
		if name_error != .None || name == 0 {return {}, .Invalid_Value}
		after_name, after_error := syntax.next_sibling(input.tree, name)
		if after_error != .None {return {}, .Invalid_Value}
		if after_name != 0 {return {}, retained_uncovered_node(uncovered, report)}
	}
	operator, operator_error := syntax.first_child(input.tree, type_node)
	element, element_error := syntax.next_sibling(input.tree, operator)
	if operator_error != .None || operator == 0 || element_error != .None || element == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	extra, extra_error := syntax.next_sibling(input.tree, element)
	if operator_node_error != .None || operator_node.kind != .Operator || extra_error != .None || extra != 0 {
		return {}, .Invalid_Value
	}
	operator_token, operator_token_error := syntax.token(input.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.kind != .Range ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	return {type_node = element, variadic = true, c_vararg = c_vararg, no_broadcast = no_broadcast, default_node = default_node}, .None
}

@(private="package", require_results)
retained_proc_c_vararg_diagnostic :: proc(input: Retained_Check_Input, part: syntax.Node_ID, nonfinal: bool, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = part
	if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return .Invalid_Value}
	first_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return .Invalid_Value}
	if first_node.kind == .Parameter_Prefix_List {
		first, first_error = syntax.next_sibling(input.tree, first)
		if first_error != .None || first == 0 {return .Invalid_Value}
		first_node, node_error = syntax.node(input.tree, first)
		if node_error != .None {return .Invalid_Value}
	}
	point := source.Span{first_node.span.file, first_node.span.start, first_node.span.start}
	if nonfinal {
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM079", severity = .Error, primary = point,
			message = "#c_vararg can only be applied to the last parameter",
		})
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM078", severity = .Error, primary = point,
		message = "Calling convention does not support #c_vararg",
	})
}

@(private="package", require_results)
retained_proc_binding_name :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node, Error) {
	node, error := syntax.node(tree, id)
	if error != .None {return 0, {}, .Invalid_Value}
	if node.kind != .Prefixed_Name {return id, node, .None}
	prefix, prefix_error := syntax.first_child(tree, id)
	if prefix_error != .None || prefix == 0 {return 0, {}, .Invalid_Value}
	prefix_node, prefix_node_error := syntax.node(tree, prefix)
	binding, binding_error := syntax.next_sibling(tree, prefix)
	if prefix_node_error != .None || prefix_node.kind != .Parameter_Prefix_List ||
	   binding_error != .None || binding == 0 {return 0, {}, .Invalid_Value}
	binding_node, node_error := syntax.node(tree, binding)
	after, after_error := syntax.next_sibling(tree, binding)
	if node_error != .None || after_error != .None || after != 0 {return 0, {}, .Invalid_Value}
	return binding, binding_node, .None
}

@(private="package", require_results)
retained_proc_result_name_diagnostics :: proc(input: Retained_Check_Input, part: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	node, error := syntax.node(input.tree, part)
	if error != .None {return .Invalid_Value}
	if node.kind != .Parameter_Declaration {return .None}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return .Invalid_Value}
	first_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return .Invalid_Value}
	if first_node.kind != .Name_List {return .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, first)
	if name_error != .None || name == 0 {return .Invalid_Value}
	for name != 0 {
		binding, name_node, name_node_error := retained_proc_binding_name(input.tree, name)
		if name_node_error != .None || name_node.kind != .Name || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) {return .Invalid_Value}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if is_blank(spelling) {
			uncovered := input
			uncovered.node = binding
			if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
			diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM081", severity = .Error, primary = name_node.span,
				message = "Result value cannot be a blank identifer `_`",
			})
			if diagnostic_error != .None {return diagnostic_error}
		}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_proc_part_add :: proc(input: Retained_Check_Input, params, results: Scope_ID, part: syntax.Node_ID, result: bool, value_type: Type_ID, any_int: bool, report: ^Uncovered_Report, inferred_default: Retained_Operand = {}) -> Error {
	checker := (^Retained_Checker_Data)(input.checker)
	part_info, part_error := retained_proc_part_type(input, part, result, report)
	if part_error != .None {return part_error}
	if part_info.no_broadcast {
		uncovered := input
		uncovered.node = part
		return retained_uncovered_node(uncovered, report)
	}
	if part_info.variadic && part_info.default_node != 0 {
		uncovered := input
		uncovered.node = part
		if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
		element, element_error := syntax.node(input.tree, part_info.type_node)
		if element_error != .None {return .Invalid_Value}
		diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM080", severity = .Error, primary = element.span,
			message = "A variadic parameter may not have a default value",
		})
		if diagnostic_error != .None {return diagnostic_error}
	}
	default_value := Retained_Operand{}
	default_is_nil := false
	if part_info.default_node != 0 {
		if !result {
			if obligation_error := retained_program_typeid_default(input, value_type, part_info.type_node); obligation_error != .None {
				return obligation_error
			}
		}
		if part_info.type_node == 0 {
			if inferred_default.type != value_type || inferred_default.mode == .Invalid {return .Invalid_Value}
			default_value = inferred_default
		} else {
			default_input := input
			default_input.node, default_input.expected_type = part_info.default_node, value_type
			before := 0
			if input.diagnostics != nil {before = input.diagnostics.message_count}
			default_value, default_is_nil, part_error = retained_checked_parameter_default(default_input, value_type, report, !result)
			if part_error != .None {return part_error}
			if input.diagnostics != nil && input.diagnostics.message_count != before {
				return retained_uncovered_node(default_input, report)
			}
		}
	}
	valid_no_alias := part_info.no_alias
	if part_info.no_alias {
		valid, valid_error := is_no_alias_parameter_type(checker.artifact, value_type)
		if valid_error != .None {return valid_error}
		valid_no_alias = valid
	}
	valid_any_int := any_int
	if any_int {
		valid, valid_error := is_any_int_parameter_type(checker.artifact, value_type)
		if valid_error != .None {return valid_error}
		valid_any_int = valid
	}
	node, error := syntax.node(input.tree, part)
	if error != .None {return .Invalid_Value}
	if node.kind != .Parameter_Declaration {
		if any_int && !valid_any_int {
			diagnostic_error := retained_any_int_diagnostic(input, part, value_type, node.span, report)
			if diagnostic_error != .None {return diagnostic_error}
		}
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span, valid_any_int, part_info.no_alias)
	}
	first, first_error := syntax.first_child(input.tree, part)
	if first_error != .None || first == 0 {return .Invalid_Value}
	first_node, first_node_error := syntax.node(input.tree, first)
	if first_node_error != .None {return .Invalid_Value}
	if first_node.kind == .Parameter_Prefix_List {
		first, first_error = syntax.next_sibling(input.tree, first)
		if first_error != .None || first == 0 {return .Invalid_Value}
		first_node, first_node_error = syntax.node(input.tree, first)
		if first_node_error != .None {return .Invalid_Value}
	}
	if part_info.invalid_c_vararg {
		uncovered := input
		uncovered.node = part
		if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
		if first_node.span.file != node.span.file || first_node.span.start > node.span.end {return .Invalid_Value}
		diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM077", severity = .Error,
			primary = {node.span.file, first_node.span.start, node.span.end},
			message = "'#c_vararg' can only be applied to variadic type fields",
		})
		if diagnostic_error != .None {return diagnostic_error}
	}
	if first_node.kind != .Name_List {
		if part_info.using_param {return retained_uncovered_node(input, report)}
		if part_info.default_node != 0 {return retained_uncovered_node(input, report)}
		if part_info.no_alias && !valid_no_alias {
			diagnostic_error := retained_no_alias_diagnostic(input, part, first_node.span, false, report)
			if diagnostic_error != .None {return diagnostic_error}
		}
		if any_int && !valid_any_int {
			diagnostic_error := retained_any_int_diagnostic(input, part, value_type, first_node.span, report)
			if diagnostic_error != .None {return diagnostic_error}
		}
		return retained_proc_add(checker.artifact, params, results, result, "", value_type, node.span, valid_any_int, valid_no_alias)
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, first)
	if name_error != .None || name == 0 {return .Invalid_Value}
	if part_info.using_param {
		after_name, after_error := syntax.next_sibling(input.tree, name)
		name_node, name_node_error := syntax.node(input.tree, name)
		if after_error != .None || name_node_error != .None || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) {return .Invalid_Value}
		if after_name != 0 || name_node.kind != .Name ||
		   view.text[int(name_node.span.start):int(name_node.span.end)] == "_" {
			return retained_uncovered_node(input, report)
		}
		artifact, artifact_error := artifact_data(checker.artifact)
		if artifact_error != .None {return artifact_error}
		base, _, base_error := retained_field_base(artifact, value_type)
		if base_error != .None {return base_error}
		info := artifact.types[int(base) - 1]
		path: [65]Type_ID
		if info.kind != .Struct || info.retained_soa || !retained_type_proven(artifact, base, &path, 0) {
			return retained_uncovered_node(input, report)
		}
		for edge in artifact.usings {
			if edge.scope == info.members {return retained_uncovered_node(input, report)}
		}
	}
	if part_info.default_node != 0 {
		after_name, after_error := syntax.next_sibling(input.tree, name)
		if after_error != .None {return .Invalid_Value}
		if after_name != 0 {return retained_uncovered_node(input, report)}
	}
	no_alias_reported := false
	for name != 0 {
		binding, name_node, name_node_error := retained_proc_binding_name(input.tree, name)
		if name_node_error != .None || name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		uncovered := input
		uncovered.node = binding
		if name_node.kind == .Polymorphic_Name && !result {
			if part_info.default_node != 0 || part_info.using_param || part_info.no_alias || any_int {return retained_uncovered_node(uncovered, report)}
			spelling, span, poly_error := retained_polymorphic_name(input, binding)
			if poly_error == .Uncovered_Construct {return retained_uncovered_node(uncovered, report)}
			if poly_error != .None {return poly_error}
			artifact, artifact_error := artifact_data(checker.artifact)
			if artifact_error != .None {return artifact_error}
			if params == 0 || u64(params) > u64(len(artifact.scopes)) {return .Invalid_Scope}
			generic := scope_member(artifact, artifact.scopes[int(params) - 1].parent, spelling, false)
			if generic == 0 {return retained_uncovered_node(uncovered, report)}
			entry := artifact.symbols[int(generic) - 1]
			value, value_error := retained_generic_parameter_operand(checker, generic)
			if value_error == .Unresolved {return retained_uncovered_node(uncovered, report)}
			if value_error != .None {return value_error}
			if value.mode == .Type {
				basic, basic_error := retained_underlying_basic(checker.artifact, value_type)
				if basic_error == .Invalid_Kind {return retained_uncovered_node(uncovered, report)}
				if basic_error != .None {return basic_error}
				if basic.typed != .Typeid || entry.kind != .Type_Name || entry.span != span {
					return retained_uncovered_node(uncovered, report)
				}
				authenticated := false
				for binding in input.polymorphic_bindings {
					if binding.name != spelling || binding.value.mode != .Type {continue}
					equal, equal_error := types_equal(checker.artifact, binding.value.type, value.type)
					if equal_error != .None {return equal_error}
					if equal {authenticated = true}
				}
				if !authenticated {return retained_uncovered_node(uncovered, report)}
				add_error := retained_proc_add(checker.artifact, params, results, false, spelling, value_type, span, valid_any_int)
				if add_error != .None {return add_error}
				name, name_error = syntax.next_sibling(input.tree, name)
				if name_error != .None {return .Invalid_Value}
				continue
			}
			equal, equal_error := types_equal(checker.artifact, value.type, value_type)
			if equal_error != .None {return equal_error}
			if entry.span != span || entry.kind != .Constant || value.mode != .Constant || !equal {
				return retained_uncovered_node(uncovered, report)
			}
			authenticated := false
			for binding in input.polymorphic_bindings {
				if binding.name == spelling && binding.value.mode == .Constant &&
				   binding.value.type == value.type && binding.value.exact == value.exact {
					authenticated = true
				}
			}
			if !authenticated {return retained_uncovered_node(uncovered, report)}
			add_error := retained_proc_add(checker.artifact, params, results, false, spelling, value_type, span, valid_any_int)
			if add_error != .None {return add_error}
			alias := Symbol_ID(len(artifact.symbols))
			if len(checker.generic_parameters) == max(int) {return .Too_Large}
			if reserve(&checker.generic_parameters, len(checker.generic_parameters) + 1) != nil {return .Allocation_Failed}
			value.symbol = alias
			append(&checker.generic_parameters, Retained_Generic_Parameter_Binding{alias, value})
			name, name_error = syntax.next_sibling(input.tree, name)
			if name_error != .None {return .Invalid_Value}
			continue
		}
		if name_node.kind != .Name {return retained_uncovered_node(uncovered, report)}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if part_info.no_alias && !valid_no_alias && !no_alias_reported {
			diagnostic_error := retained_no_alias_diagnostic(input, part, name_node.span, true, report)
			if diagnostic_error != .None {return diagnostic_error}
			no_alias_reported = true
		}
		if any_int && !valid_any_int {
			diagnostic_error := retained_any_int_diagnostic(input, binding, value_type, name_node.span, report)
			if diagnostic_error != .None {return diagnostic_error}
		}
		add_error := retained_proc_add(checker.artifact, params, results, result, spelling, value_type, name_node.span, valid_any_int, valid_no_alias)
		if add_error == .Invalid_Value {return retained_uncovered_node(uncovered, report)}
		if add_error != .None {return add_error}
		if part_info.default_node != 0 {
			artifact, artifact_error := artifact_data(checker.artifact)
			if artifact_error != .None {return artifact_error}
			symbol := Symbol_ID(len(artifact.symbols))
			default_input := input
			default_input.node = part_info.default_node
			if default_error := retained_record_parameter_default(default_input, symbol, default_value, default_is_nil, report); default_error != .None {
				return default_error
			}
		}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_no_alias_diagnostic :: proc(input: Retained_Check_Input, part: syntax.Node_ID, span: source.Span, named: bool, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {
		uncovered := input
		uncovered.node = part
		return retained_uncovered_node(uncovered, report)
	}
	if span.end <= span.start {return .Invalid_Value}
	primary := span
	if !named {primary.end = primary.start + 1}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM017", severity = .Error, primary = primary,
		message = "'#no_alias' can only be applied to pointer-like type parameters",
		help = "Use a pointer-like parameter type or remove the prefix.",
	})
}

@(private="package", require_results)
retained_any_int_diagnostic :: proc(input: Retained_Check_Input, node: syntax.Node_ID, type: Type_ID, span: source.Span, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = node
	if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	spelling, ok := render_deref_type(checker.artifact, type, input.description, input.scratch)
	if !ok {return retained_uncovered_node(uncovered, report)}
	prefix := "A parameter with '#any_int' must be an integer, got "
	if len(spelling) > max(int) - len(prefix) {return .Too_Large}
	text := make([]u8, len(prefix) + len(spelling), input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], spelling)
	if span.end <= span.start {return .Invalid_Value}
	syntax_node, node_error := syntax.node(input.tree, node)
	if node_error != .None {return .Invalid_Value}
	primary := span
	if syntax_node.kind != .Name {primary.end = primary.start + 1}
	message := diagnostic.Message{"SEM017", .Error, primary, string(text[:at]), nil, nil, "Use an integer parameter type or remove the prefix."}
	return retained_record_diagnostic(input.diagnostics, message)
}
