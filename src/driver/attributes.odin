package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"

// Attribute and procedure-tag checking over retained outline and body
// trees. Grammar retains ordered attribute chains and suffix tags
// without policy; this module resolves applicability, values,
// duplicates, visibility/linkage/result-use policy, optional-result
// tags, and required generic checking provenance. Written metadata
// never establishes roots, retention, purity, or removal permission.
//
// Spans follow the reference: entry problems locate the attribute
// entry name, declaration problems locate the declaration, duplicates
// locate the second entry, and call-site findings locate the call.

ATTR_SEM :: "SEM032"
TAG_SEM  :: "SEM033"

// One collected attribute entry in written order.
Attr_Entry :: struct {
	name:         string,
	name_span:    source.Span,
	entry_span:   source.Span,
	group:        int,
	has_value:    bool,
	value_region: syntax.Token_Range,
	value_node:   syntax.Node_ID,
	value_span:   source.Span,
}

// Attribute flags established by one validated declaration.
Attr_Flags :: struct {
	private:         bool,
	require_results: bool,
	export_attr:     bool,
	deprecated:      string,
	has_deprecated:  bool,
	disabled:        bool,
	link_name:       string,
	has_link:        bool,
	linkage:         string,
	has_linkage:     bool,
	test_attr:       bool,
	init_attr:       bool,
	fini_attr:       bool,
	thread_local:    bool,
	static_attr:     bool,
}

// Unwraps one file-outline node: an Attributed_Declaration answers
// its inner declaration (Value_Declaration, Import_Declaration, or
// foreign Region) with the wrapper id; anything else answers itself
// with zero.
@(private="package", require_results)
check_unwrap_file_attr :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (inner: syntax.Node_ID, wrapper: syntax.Node_ID) {
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return id, 0
	}
	if node.kind != .Attributed_Declaration {
		return id, 0
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok || child.kind == .Attribute_List {
			continue
		}
		return kids[i], id
	}
	return id, id
}

// Unwraps one body node: an Attributed_Declaration answers its inner
// Local_Declaration with the wrapper id; anything else answers
// itself with zero.
@(private="package", require_results)
body_unwrap_attr :: proc(active: []syntax.Node, id: syntax.Node_ID) -> (inner: syntax.Node_ID, wrapper: syntax.Node_ID) {
	node, node_ok := check_at(active, id)
	if !node_ok {
		return id, 0
	}
	if node.kind != .Attributed_Declaration {
		return id, 0
	}
	kids: [8]syntax.Node_ID
	count := body_child_ids(active, id, kids[:])
	for i in 0..<count {
		child, child_ok := check_at(active, kids[i])
		if !child_ok || child.kind == .Attribute_List {
			continue
		}
		return kids[i], id
	}
	return id, id
}

// Collects attribute entries from one wrapper's Attribute_List in
// written order. Answers false only when the list shape is broken,
// in which case the caller keeps the silent path (grammar owns the
// finding).
@(private="package")
check_collect_attr_entries :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID, is_outline: bool, out: []Attr_Entry) -> (count: int, ok: bool) {
	list: syntax.Node_ID
	{
		kids: [8]syntax.Node_ID
		n := check_children(nodes, wrapper, kids[:])
		for i in 0..<n {
			child, child_ok := check_at(nodes, kids[i])
			if child_ok && child.kind == .Attribute_List {
				list = kids[i]
				break
			}
		}
	}
	if list == 0 {
		return 0, true
	}
	groups: [64]syntax.Node_ID
	group_count := check_children(nodes, list, groups[:])
	if group_count < 0 {
		return 0, false
	}
	count = 0
	for i in 0..<group_count {
		group, group_ok := check_at(nodes, groups[i])
		if !group_ok || group.kind != .Attribute_Group {
			return 0, false
		}
		kids: [8]syntax.Node_ID
		n := check_children(nodes, groups[i], kids[:])
		if n < 0 {
			return 0, false
		}
		if n == 2 {
			op_found, name_found := false, false
			name_node: syntax.Node
			for j in 0..<n {
				child, child_ok := check_at(nodes, kids[j])
				if !child_ok {
					return 0, false
				}
				if child.kind == .Operator {
					op_found = true
				} else if child.kind == .Name {
					name_node, name_found = child, true
				} else {
					op_found, name_found = false, false
					break
				}
			}
			if op_found && name_found {
				text, text_ok := check_node_text(state, name_node)
				if !text_ok {
					return 0, false
				}
				if count >= len(out) {
					return 0, false
				}
				out[count] = Attr_Entry{name = text, name_span = name_node.span, entry_span = name_node.span, group = i}
				count += 1
				continue
			}
		}
		arg_list: syntax.Node_ID
		shape_ok := true
		for j in 0..<n {
			child, child_ok := check_at(nodes, kids[j])
			if !child_ok {
				return 0, false
			}
			if child.kind == .Attribute_Argument_List {
				if arg_list != 0 {
					shape_ok = false
				}
				arg_list = kids[j]
			} else if child.kind != .Operator {
				shape_ok = false
			}
		}
		if !shape_ok {
			return 0, false
		}
		if arg_list == 0 {
			continue
		}
		entries: [64]syntax.Node_ID
		entry_count := check_children(nodes, arg_list, entries[:])
		if entry_count < 0 {
			return 0, false
		}
		for j in 0..<entry_count {
			entry_node, entry_ok := check_at(nodes, entries[j])
			if !entry_ok || entry_node.kind != .Attribute_Entry {
				return 0, false
			}
			parts: [8]syntax.Node_ID
			part_count := check_children(nodes, entries[j], parts[:])
			if part_count < 0 {
				return 0, false
			}
			name: string
			name_span: source.Span
			has_value := false
			value_region: syntax.Token_Range
			value_node: syntax.Node_ID
			value_span: source.Span
			for k in 0..<part_count {
				part, part_ok := check_at(nodes, parts[k])
				if !part_ok {
					return 0, false
				}
				#partial switch part.kind {
				case .Name:
					if len(name) > 0 {
						return 0, false
					}
					text, text_ok := check_node_text(state, part)
					if !text_ok {
						return 0, false
					}
					name, name_span = text, part.span
				case .Value_Region:
					has_value = true
					value_region = part.tokens
					value_span = part.span
				case .Operator:
				case:
					if is_outline {
						return 0, false
					}
					if value_node != 0 {
						return 0, false
					}
					value_node = parts[k]
					has_value = true
					value_span = part.span
				}
			}
			if len(name) == 0 {
				return 0, false
			}
			if count >= len(out) {
				return 0, false
			}
			out[count] = Attr_Entry{name = name, name_span = name_span, entry_span = name_span, group = i, has_value = has_value, value_region = value_region, value_node = value_node, value_span = value_span}
			count += 1
		}
	}
	return count, true
}

// Evaluates one file-outline attribute value region in ordinary
// value context. Answers deferred when a dependency may still
// resolve; failures answer ok=false with no findings (the caller
// reports the value shape instead).
@(private="package")
check_attr_file_value :: proc(state: ^Check_State, region: syntax.Token_Range, scratch: mem.Allocator) -> (value: Check_Value, deferred: bool) {
	saved := state.active
	root, parse_ok := check_clean_parse(state, region)
	if !parse_ok || state.error != .None {
		state.active = saved
		return {ok = false}, false
	}
	value = check_eval(state, root, scratch)
	state.active = saved
	if state.error != .None {
		return {ok = false}, false
	}
	if !value.ok {
		return {ok = false}, false
	}
	if value.deferred {
		return value, true
	}
	if value.poisoned {
		return {ok = false}, false
	}
	return value, false
}

// Answers whether one evaluated attribute value is a string
// constant, with its text.
@(private="package", require_results)
check_attr_string_text :: proc(state: ^Check_State, value: Check_Value) -> (string, bool) {
	if !value.ok || value.deferred || value.poisoned || value.operand.constant == 0 {
		return "", false
	}
	info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
	if info_error != .None || info.kind != .String {
		return "", false
	}
	text, text_error := semantic.constant_text(state.artifact, value.operand.constant)
	if text_error != .None {
		return "", false
	}
	return text, true
}

// Answers whether one evaluated attribute value is a boolean
// constant.
@(private="package", require_results)
check_attr_bool_value :: proc(state: ^Check_State, value: Check_Value) -> (bool, bool) {
	if !value.ok || value.deferred || value.poisoned || value.operand.constant == 0 {
		return false, false
	}
	info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
	if info_error != .None || info.kind != .Boolean {
		return false, false
	}
	text, text_error := semantic.constant_text(state.artifact, value.operand.constant)
	if text_error != .None {
		return false, false
	}
	return text == "true", true
}

// Composes one quoted-name message in the pool.
@(private="package")
check_attr_message :: proc(state: ^Check_State, a, name, c: string) -> (string, bool) {
	return check_pool_compose(state, a, name, c)
}

// Finds the last attribute group's source span for a constant alias.
@(private="package", require_results)
check_alias_attribute_span :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID) -> (source.Span, bool) {
	kids: [8]syntax.Node_ID
	count := check_children(nodes, wrapper, kids[:])
	if count < 0 {return {}, false}
	for i in 0..<count {
		list, list_ok := check_at(nodes, kids[i])
		if !list_ok || list.kind != .Attribute_List {continue}
		groups: [64]syntax.Node_ID
		group_count := check_children(nodes, kids[i], groups[:])
		if group_count <= 0 {return {}, false}
		group, group_ok := check_at(nodes, groups[group_count - 1])
		if !group_ok || group.kind != .Attribute_Group {return {}, false}
		start, end := int(group.tokens.start), int(group.tokens.end)
		if start < 0 || start + 1 >= end || end > len(state.tokens) {return {}, false}
		if state.tokens[start + 1].kind == .Identifier {return state.tokens[start].span, true}
		return group.span, true
	}
	return {}, false
}

// Alias attributes accept only a directly written private string literal.
@(private="package")
check_alias_private_value :: proc(state: ^Check_State, nodes: []syntax.Node, entry: ^Attr_Entry, scratch: mem.Allocator) -> bool {
	if !entry.has_value {return false}
	region := entry.value_region
	if entry.value_node != 0 {
		if node, ok := check_at(nodes, entry.value_node); ok {region = node.tokens}
	}
	start, end := int(region.start), int(region.end)
	direct := start >= 0 && end == start + 1 && end <= len(state.tokens)
	if direct {
		kind := state.tokens[start].kind
		direct = kind == .String || kind == .Raw_String || kind == .Multiline_String || kind == .Multiline_Raw_String
	}
	valid := false
	if direct {
		value, _ := check_foreign_attr_value(state, nodes, entry, scratch)
		if text, ok := check_attr_string_text(state, value); ok {valid = text == "file" || text == "package"}
	}
	if !valid && state.error == .None {
		check_report(state, entry.value_span, ATTR_SEM, "'private' expects no parameter, or a string literal containing \"file\" or \"package\"")
		return true
	}
	return false
}

// Answers whether entries[i] repeats an earlier name, with the
// reference span: repeats inside one group locate the second
// entry; repeats across chained groups locate the first entry,
// matching the reference's inner-first duplicate processing.
@(private="package", require_results)
check_attr_dup_span :: proc(entries: []Attr_Entry, i: int) -> (source.Span, bool) {
	for j in 0..<i {
		if entries[j].name == entries[i].name {
			if entries[j].group == entries[i].group {
				return entries[i].entry_span, true
			}
			return entries[j].entry_span, true
		}
	}
	return {}, false
}

// Validates file-scope attributes on one declaration. is_proc marks
// procedure values, is_const marks `::` constants, decl_span is the
// declaration span for decl-level findings, and proc_span locates
// result-dependent findings. Answers flags for recorded policy,
// whether any finding reported, and whether evaluation deferred.
@(private="package")
check_file_attr_policy :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID, decl_span, proc_span: source.Span, is_proc, is_const: bool, scratch: mem.Allocator, alias_only := false) -> (flags: Attr_Flags, reported, deferred: bool) {
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, nodes, wrapper, true, entries[:])
	if !collect_ok {
		return {}, false, false
	}
	has_private, has_test := false, false
	private_span: source.Span
	for i in 0..<count {
		entry := entries[i]
		if alias_only && entry.name != "private" {continue}
		if dup_span, is_dup := check_attr_dup_span(entries[:], i); is_dup {
			if message, message_ok := check_attr_message(state, "Previous declaration of '", entry.name, "'"); message_ok {
				check_report(state, dup_span, ATTR_SEM, message)
				reported = true
			} else {
				return flags, reported, false
			}
			continue
		}
		switch entry.name {
		case "private":
			has_private = true
			private_span = decl_span
			if entry.has_value {
				if alias_only {
					if check_alias_private_value(state, nodes, &entry, scratch) {
						reported = true
					} else {
						flags.private = true
					}
					if state.error != .None {return flags, reported, false}
					continue
				}
				value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				text, text_ok := check_attr_string_text(state, value)
				if !text_ok || (text != "file" && text != "package") {
					check_report(state, entry.value_span, ATTR_SEM, "'private' expects no parameter, or a string literal containing \"file\" or \"package\"")
					reported = true
					continue
				}
			}
			flags.private = true
		case "require_results":
			if entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected no value for 'require_results'")
				reported = true
				continue
			}
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.require_results = true
		case "require":
			if is_const {
				check_report(state, entry.entry_span, ATTR_SEM, "@(require) is not supported for compile time constant value declarations")
				reported = true
				continue
			}
			if entry.has_value {
				value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					check_report(state, entry.value_span, ATTR_SEM, "Expected either a boolean or no parameter for 'require'")
					reported = true
					continue
				}
			}
		case "cold":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'cold' or no value whatsoever")
					reported = true
					continue
				}
			}
		case "export":
			if is_const {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
						check_report(state, entry.entry_span, ATTR_SEM, message)
						reported = true
					}
					continue
				}
			}
			flags.export_attr = true
		case "deprecated":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a string value for 'deprecated'")
				reported = true
				continue
			}
			value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
					flags.deprecated = pooled
					flags.has_deprecated = true
				}
			} else {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a string value for 'deprecated'")
				reported = true
			}
		case "disabled":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'disabled'")
				reported = true
				continue
			}
			value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'disabled'")
				reported = true
			} else {
				flags.disabled = true
			}
		case "link_name", "link_prefix", "link_section":
			if is_const {
				if message, message_ok := check_attr_message(state, "@(", entry.name, ") is not supported for compile time constant value declarations"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected a string value for '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if entry.name == "link_name" {
					if len(text) == 0 {
						check_report(state, entry.name_span, ATTR_SEM, "Invalid link name:")
						reported = true
						continue
					}
					if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
						flags.link_name = pooled
						flags.has_link = true
					}
				}
			} else {
				if message, message_ok := check_attr_message(state, "Expected a string value for '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
			}
		case "linkage":
			if is_const {
				if message, message_ok := check_attr_message(state, "@(", entry.name, ") is not supported for compile time constant value declarations"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if !check_linkage_kind(text) {
					if !check_report_bad_linkage(state, entry.name_span, text) {
						return flags, reported, false
					}
					reported = true
					continue
				}
				if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
					flags.linkage = pooled
					flags.has_linkage = true
				}
			} else {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
		case "thread_local":
			if is_proc || is_const {
				if is_const {
					if message, message_ok := check_attr_message(state, "@(", entry.name, ") is not supported for compile time constant value declarations"); message_ok {
						check_report(state, entry.entry_span, ATTR_SEM, message)
						reported = true
					}
				} else {
					if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
						check_report(state, entry.entry_span, ATTR_SEM, message)
						reported = true
					}
				}
				continue
			}
			if entry.has_value {
				value, value_wait := check_attr_file_value(state, entry.value_region, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if text, text_ok := check_attr_string_text(state, value); text_ok {
					if !check_thread_model(text) {
						if !check_report_thread_models(state, entry.entry_span, text) {
							return flags, reported, false
						}
						reported = true
						continue
					}
				} else {
					check_report(state, entry.entry_span, ATTR_SEM, "Expected either no value or a string for 'thread_local'")
					reported = true
					continue
				}
			}
			flags.thread_local = true
		case "static":
			if is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if is_const {
				if message, message_ok := check_attr_message(state, "@(", entry.name, ") is not supported for compile time constant value declarations"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "'static' does not have any parameters")
				reported = true
			}
			check_report(state, decl_span, ATTR_SEM, "@(static) is not supported for global variables, nor required")
			reported = true
		case "init", "fini":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected no value for '", entry.name, "'"); message_ok {
					check_report(state, entry.value_span, ATTR_SEM, message)
					reported = true
				}
			}
			if entry.name == "init" {
				flags.init_attr = true
			} else {
				flags.fini_attr = true
			}
		case "test":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected no value for '", entry.name, "'"); message_ok {
					check_report(state, entry.value_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.test_attr = true
		case "deferred":
			check_report(state, entry.entry_span, ATTR_SEM, "Expected a procedure entity for 'deferred'")
			reported = true
		case "deferred_in", "deferred_out", "deferred_none":
			// Deferred-procedure signature matching stays a
			// documented delta: accepted here without ABI proof.
			continue
		case:
			if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			}
		}
	}
	if has_private && has_test {
		check_report(state, private_span, ATTR_SEM, "Attribute 'private' is not allowed on a test case")
		reported = true
	}
	return flags, reported, deferred
}

// Validates attributes on an import declaration: any attribute is
// unknown on imports per the reference.
@(private="package")
check_import_attr_policy :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID) -> (reported: bool) {
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, nodes, wrapper, true, entries[:])
	if !collect_ok {
		return false
	}
	for i in 0..<count {
		if dup_span, is_dup := check_attr_dup_span(entries[:], i); is_dup {
			if message, message_ok := check_attr_message(state, "Previous declaration of '", entries[i].name, "'"); message_ok {
				check_report(state, dup_span, ATTR_SEM, message)
				reported = true
			}
			continue
		}
		if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entries[i].name, "'"); message_ok {
			check_report(state, entries[i].entry_span, ATTR_SEM, message)
			reported = true
		}
	}
	return reported
}

// Validates body attributes before declaration: reports findings
// and answers whether the statement must retry. Never records
// policy; the walker records require/deprecated flags after the
// declaration completes. Returns false when the caller must stop.
@(private="package")
body_check_attr_local :: proc(walker: ^Body_Walker, active: []syntax.Node, wrapper, inner, names: syntax.Node_ID) -> bool {
	state := walker.state
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_child_ids(active, names, name_kids[:])
	if name_count <= 0 {
		return true
	}
	first_name, first_ok := check_at(active, name_kids[0])
	if !first_ok {
		return true
	}
	name_span := first_name.span
	alias_only := false
	_, type_node, values, _, is_const, split_ok := body_classify_local(state, active, inner)
	if split_ok && is_const && type_node == 0 && name_count == 1 && values != 0 {
		probe: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(active, values, probe[:]) == 1 {
			alias_only = check_foreign_library_alias_target(state, walker.scope, active, probe[0], true)
			if !alias_only {
				_, alias_only = body_proc_alias_target(walker, active, probe[0])
			}
		}
	}
	if state.error != .None {return false}
	if alias_only {
		if span, ok := check_alias_attribute_span(state, active, wrapper); ok {
			check_report(state, span, ATTR_SEM, "Constant alias declarations cannot have attributes")
			walker.reported = true
		}
		if decl, ok := check_at(active, inner); ok {name_span = decl.span}
	}
	// Nested-procedure detection: values holding a lone
	// procedure literal share file value rules.
	is_proc := false
	proc_expr: syntax.Node_ID
	{
		if split_ok && values != 0 {
			probe: [BODY_KIDS]syntax.Node_ID
			if body_expr_ids(active, values, probe[:]) == 1 {
				if proc_node, proc_ok := check_at(active, probe[0]); proc_ok && proc_node.kind == .Procedure_Expression {
					is_proc = true
					proc_expr = probe[0]
				}
			}
		}
	}
	flags, reported, deferred := check_body_attr_policy(state, active, wrapper, name_span, is_proc, walker.scratch, alias_only = alias_only)
	if state.error != .None {
		return false
	}
	if deferred {
		walker.deferred = true
		return false
	}
	if reported {
		walker.reported = true
	}
	// Result-use arity for nested procedures reports at the
	// procedure-type span like file scope.
	if flags.require_results && is_proc && proc_expr != 0 {
		proc_type, body, _, parts_ok := body_proc_parts(state, active, proc_expr)
		if parts_ok && body != 0 {
			made := body_literal_proc_type(walker, active, proc_expr, "")
			if state.error != .None {
				return false
			}
			if made != 0 {
				if count, count_ok := check_call_result_count(state, made); count_ok && count == 0 {
					type_node, type_ok := check_at(active, proc_type)
					span := name_span
					if type_ok {
						span = type_node.span
					}
					check_report(state, span, ATTR_SEM, "'require_results' is not needed on a procedure with no results")
					if state.error == .None {
						walker.reported = true
					} else {
						return false
					}
				}
			}
		}
	}
	return true
}

// Validates body-scope attributes on one local declaration. is_proc
// marks nested procedure values; name_span locates decl-level
// findings. Answers flags, whether any finding reported, and whether
// evaluation deferred.
@(private="package")
check_body_attr_policy :: proc(state: ^Check_State, active: []syntax.Node, wrapper: syntax.Node_ID, name_span: source.Span, is_proc: bool, scratch: mem.Allocator, foreign_var := false, alias_only := false) -> (flags: Attr_Flags, reported, deferred: bool) {
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, active, wrapper, false, entries[:])
	if !collect_ok {
		return {}, false, false
	}
	if foreign_var {
		for &entry in entries[:count] {
			if entry.has_value {entry.entry_span.end = entry.value_span.end}
		}
	}
	has_static, has_thread := false, false
	for i in 0..<count {
		entry := entries[i]
		if alias_only && entry.name != "private" {continue}
		if dup_span, is_dup := check_attr_dup_span(entries[:], i); is_dup {
			if message, message_ok := check_attr_message(state, "Previous declaration of '", entry.name, "'"); message_ok {
				check_report(state, dup_span, ATTR_SEM, message)
				reported = true
			}
			continue
		}
		switch entry.name {
		case "static":
			has_static = true
			if entry.has_value {
				if foreign_var {
					check_report(state, entry.entry_span, ATTR_SEM, "'static' does not have any parameters")
					reported = true
					continue
				}
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.static_attr = true
		case "thread_local":
			has_thread = true
			if foreign_var {
				check_report(state, entry.entry_span, ATTR_SEM, "A foreign block variable cannot be thread local")
				reported = true
				continue
			}
			if entry.has_value {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.thread_local = true
		case "private":
			if alias_only && check_alias_private_value(state, active, &entry, scratch) {reported = true}
			check_report(state, name_span, ATTR_SEM, "Attribute 'private' is not allowed on a non file scope entity")
			reported = true
		case "require_results":
			if is_proc {
				if entry.has_value {
					check_report(state, entry.entry_span, ATTR_SEM, "Expected no value for 'require_results'")
					reported = true
					continue
				}
				flags.require_results = true
			} else {
				if message, message_ok := check_attr_message(state, "Only a variable at file scope can have a '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
			}
		case "require", "cold", "link_name", "link_prefix", "link_section", "export", "disabled", "deprecated":
			if is_proc && (entry.name == "require" || entry.name == "cold" || entry.name == "link_name" || entry.name == "link_prefix" || entry.name == "link_section" || entry.name == "export" || entry.name == "disabled" || entry.name == "deprecated" || entry.name == "require_results") {
				// Nested procedures share file value rules;
				// validate values without scope rejection.
				if entry.name == "require_results" {
					if entry.has_value {
						check_report(state, entry.entry_span, ATTR_SEM, "Expected no value for 'require_results'")
						reported = true
					} else {
						flags.require_results = true
					}
					continue
				}
				if !check_body_proc_attr_value(state, active, &entry, scratch, &flags, &reported) {
					return flags, reported, false
				}
				if state.error != .None {
					return flags, reported, false
				}
				continue
			}
			if message, message_ok := check_attr_message(state, "Only a variable at file scope can have a '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			}
		case:
			if message, message_ok := check_attr_message(state, "Only a variable at file scope can have a '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			}
		}
		_ = scratch
	}
	if has_static && has_thread && !foreign_var {
		check_report(state, name_span, ATTR_SEM, "The 'static' attribute is not needed if 'thread_local' is applied")
		reported = true
	}
	return flags, reported, deferred
}

// Evaluates one foreign-region attribute value in its own tree:
// inline value nodes evaluate directly with the region tree
// swapped in, while value regions re-parse like file values.
// Deferred dependencies answer deferred; failures answer ok=false
// with no findings (the caller reports the value shape instead).
@(private="package")
check_foreign_attr_value :: proc(state: ^Check_State, nodes: []syntax.Node, entry: ^Attr_Entry, scratch: mem.Allocator) -> (value: Check_Value, deferred: bool) {
	if entry.value_node != 0 {
		saved := state.active
		state.active = nodes
		value = check_eval(state, entry.value_node, scratch)
		state.active = saved
		if state.error != .None {
			return {ok = false}, false
		}
		if !value.ok {
			return {ok = false}, false
		}
		if value.deferred {
			return value, true
		}
		if value.poisoned {
			return {ok = false}, false
		}
		return value, false
	}
	if !entry.has_value {
		return {ok = false}, false
	}
	return check_attr_file_value(state, entry.value_region, scratch)
}

// Validates attributes on one foreign declaration. is_proc marks
// foreign procedures (variables take the variable rules),
// recognized marks signatures, bodies, and variables (rejected
// shapes report every entry unknown), decl_span locates
// declaration-level findings, and proc_span the procedure type for
// signature-adjacent findings. Answers flags for recorded policy,
// whether any finding reported, and whether evaluation deferred.
// Foreign applicability mirrors the file rules except where the
// reference differs: `linkage` validates here, `export` and
// `internal` linkages are refused on foreign procedures, and
// procedure-only names report unknown on foreign variables.
@(private="package")
check_foreign_attr_policy :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID, decl_span, name_span, proc_span: source.Span, is_proc, recognized: bool, scratch: mem.Allocator) -> (flags: Attr_Flags, reported, deferred: bool) {
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, nodes, wrapper, false, entries[:])
	if !collect_ok {
		return {}, false, false
	}
	has_private, has_test := false, false
	private_span: source.Span
	for i in 0..<count {
		entry := entries[i]
		if dup_span, is_dup := check_attr_dup_span(entries[:], i); is_dup {
			if message, message_ok := check_attr_message(state, "Previous declaration of '", entry.name, "'"); message_ok {
				check_report(state, dup_span, ATTR_SEM, message)
				reported = true
			} else {
				return flags, reported, false
			}
			continue
		}
		if !recognized {
			if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			} else {
				return flags, reported, false
			}
			continue
		}
		switch entry.name {
		case "private":
			has_private = true
			private_span = decl_span
			if entry.has_value {
				value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				text, text_ok := check_attr_string_text(state, value)
				if !text_ok || (text != "file" && text != "package") {
					check_report(state, entry.value_span, ATTR_SEM, "'private' expects no parameter, or a string literal containing \"file\" or \"package\"")
					reported = true
					continue
				}
			}
			flags.private = true
		case "require":
			if entry.has_value {
				value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					check_report(state, entry.value_span, ATTR_SEM, "Expected either a boolean or no parameter for 'require'")
					reported = true
					continue
				}
			}
		case "require_results":
			if entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected no value for 'require_results'")
				reported = true
			}
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.require_results = true
		case "cold":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'cold' or no value whatsoever")
					reported = true
					continue
				}
			}
		case "disabled":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'disabled'")
				reported = true
				continue
			}
			value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'disabled'")
				reported = true
				continue
			}
			flags.disabled = true
		case "deprecated":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if !entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a string value for 'deprecated'")
				reported = true
				continue
			}
			value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
					flags.deprecated = pooled
					flags.has_deprecated = true
				}
			} else {
				check_report(state, entry.entry_span, ATTR_SEM, "Expected a string value for 'deprecated'")
				reported = true
				continue
			}
		case "test":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected no value for '", entry.name, "'"); message_ok {
					check_report(state, entry.value_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			flags.test_attr = true
			has_test = true
		case "deferred", "deferred_in", "deferred_out", "deferred_none":
			if message, message_ok := check_attr_message(state, "Expected a procedure entity for '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			}
		case "init", "fini":
			if !is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected no value for '", entry.name, "'"); message_ok {
					check_report(state, entry.value_span, ATTR_SEM, message)
					reported = true
				}
			}
			if entry.name == "init" {
				flags.init_attr = true
			} else {
				flags.fini_attr = true
			}
		case "static":
			if is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				check_report(state, entry.entry_span, ATTR_SEM, "'static' does not have any parameters")
				reported = true
			}
			check_report(state, decl_span, ATTR_SEM, "@(static) is not supported for global variables, nor required")
			reported = true
		case "thread_local":
			if is_proc {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			if entry.has_value {
				value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if text, text_ok := check_attr_string_text(state, value); text_ok {
					if !check_thread_model(text) {
						if !check_report_thread_models(state, entry.entry_span, text) {
							return flags, reported, false
						}
						reported = true
						continue
					}
				} else {
					check_report(state, entry.entry_span, ATTR_SEM, "Expected either no value or a string for 'thread_local'")
					reported = true
					continue
				}
			}
			flags.thread_local = true
		case "export":
			if is_proc {
				check_report(state, proc_span, ATTR_SEM, "A foreign procedure cannot have an 'export' tag")
				reported = true
				continue
			}
			if entry.has_value {
				value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
				if state.error != .None {
					return flags, reported, false
				}
				if value_wait {
					deferred = true
					continue
				}
				if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
					if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
						check_report(state, entry.entry_span, ATTR_SEM, message)
						reported = true
					}
					continue
				}
			}
			flags.export_attr = true
		case "link_name", "link_prefix", "link_section":
			if !entry.has_value {
				if message, message_ok := check_attr_message(state, "Expected a string value for '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if entry.name == "link_name" {
					if len(text) == 0 {
						check_report(state, entry.name_span, ATTR_SEM, "Invalid link name:")
						reported = true
						continue
					}
					if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
						flags.link_name = pooled
						flags.has_link = true
					}
				}
			} else {
				if message, message_ok := check_attr_message(state, "Expected a string value for '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
			}
		case "linkage":
			if !entry.has_value {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				}
				continue
			}
			value_before := state.msg_used
			value, value_wait := check_foreign_attr_value(state, nodes, &entry, scratch)
			if state.error != .None {
				return flags, reported, false
			}
			if value_wait {
				deferred = true
				continue
			}
			eval_quiet := state.msg_used == value_before
			if text, text_ok := check_attr_string_text(state, value); text_ok {
				if !check_linkage_kind(text) {
					if !check_report_bad_linkage(state, entry.name_span, text) {
						return flags, reported, false
					}
					reported = true
					continue
				}
				if is_proc && text == "internal" {
					if message, message_ok := check_pool_compose(state, "A foreign procedure may not have an \"internal\" linkage", "", ""); message_ok {
						check_report(state, name_span, ATTR_SEM, message)
						reported = true
					} else {
						return flags, reported, false
					}
					continue
				}
				if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
					flags.linkage = pooled
					flags.has_linkage = true
				}
			} else {
				if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
					check_report(state, entry.entry_span, ATTR_SEM, message)
					reported = true
				} else {
					return flags, reported, false
				}
				// The value-shape grumble fires only when evaluation
				// stayed quiet; reported values keep their own
				// findings instead.
				if eval_quiet {
					if grumble, grumble_ok := check_pool_compose(state, "Expected either a string 'linkage'", "", ""); grumble_ok {
						check_report(state, entry.value_span, ATTR_SEM, grumble)
						reported = true
					} else {
						return flags, reported, false
					}
				}
			}
		case:
			if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported = true
			}
		}
	}
	if has_private && has_test {
		check_report(state, private_span, ATTR_SEM, "Attribute 'private' is not allowed on a test case")
		reported = true
	}
	return flags, reported, deferred
}

// Reports whether one thread-local model name is valid: the five
// reference models match exactly.
@(private="package", require_results)
check_thread_model :: proc(name: string) -> bool {
	switch name {
	case "default", "globaldynamic", "localdynamic", "initialexec", "localexec":
		return true
	}
	return false
}

// Reports one invalid thread-local model with the valid models as
// notes. Answers false only on tool failure.
@(private="package")
check_report_thread_models :: proc(state: ^Check_State, span: source.Span, name: string) -> bool {
	message, message_ok := check_attr_message(state, "Invalid thread local model '", name, "'")
	if !message_ok {
		return false
	}
	full, full_ok := check_pool_compose(state, message, ". Valid models:", "")
	if !full_ok {
		return false
	}
	models := [5]string{"\tdefault", "\tglobaldynamic", "\tlocaldynamic", "\tinitialexec", "\tlocalexec"}
	return check_report_note_list(state, span, ATTR_SEM, full, models[:])
}

// Answers whether one linkage kind name is valid: the four
// reference kinds match exactly and case-sensitively.
@(private="package", require_results)
check_linkage_kind :: proc(name: string) -> bool {
	switch name {
	case "internal", "strong", "weak", "link_once":
		return true
	}
	return false
}

// Reports one invalid linkage kind with the valid kinds as notes.
// Answers false only on tool failure.
@(private="package")
check_report_bad_linkage :: proc(state: ^Check_State, span: source.Span, name: string) -> bool {
	message, message_ok := check_attr_message(state, "Invalid linkage '", name, "'")
	if !message_ok {
		return false
	}
	full, full_ok := check_pool_compose(state, message, ". Valid kinds:", "")
	if !full_ok {
		return false
	}
	kinds := [4]string{"\tinternal", "\tstrong", "\tweak", "\tlink_once"}
	return check_report_note_list(state, span, ATTR_SEM, full, kinds[:])
}

// Validates signature-dependent procedure attributes after the
// procedure type resolves: `init`/`fini` need empty signatures
// with contextless convention, and `require_results` needs
// results. skip_require keeps the file path's own void check
// (which runs earlier from syntactic parts) from reporting twice.
// Findings locate the name span for init/fini and the
// procedure span for require_results, matching the reference.
// Answers whether any finding reported and whether a void
// `require_results` must clear its phase-one flag. Tool failures
// latch on the state error.
@(private="package")
check_proc_sig_attrs :: proc(state: ^Check_State, nodes: []syntax.Node, wrapper: syntax.Node_ID, name_span, proc_span: source.Span, proc_type: semantic.Type_ID, scratch: mem.Allocator, skip_require: bool = false) -> (reported, void_require: bool) {
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, nodes, wrapper, false, entries[:])
	if !collect_ok {
		return false, false
	}
	seen_init, seen_fini, seen_require := false, false, false
	for i in 0..<count {
		entry := entries[i]
		if _, is_dup := check_attr_dup_span(entries[:], i); is_dup {
			continue
		}
		if entry.name == "require_results" && !skip_require {
			seen_require = true
		} else if entry.name == "init" {
			seen_init = true
		} else if entry.name == "fini" {
			seen_fini = true
		}
	}
	if !seen_init && !seen_fini && !seen_require {
		return false, false
	}
	params: [32]semantic.Type_ID
	param_count, param_error := semantic.proc_param_types(state.artifact, proc_type, params[:])
	if param_error != .None {
		state.error = .Artifact_Failure
		return false, false
	}
	results: [32]semantic.Type_ID
	result_count, result_error := semantic.proc_result_types(state.artifact, proc_type, results[:])
	if result_error != .None {
		state.error = .Artifact_Failure
		return false, false
	}
	if seen_require && result_count == 0 {
		check_report(state, proc_span, ATTR_SEM, "'require_results' is not needed on a procedure with no results")
		reported = true
		void_require = true
	}
	if !seen_init && !seen_fini {
		return reported, void_require
	}
	if param_count > 0 || result_count > 0 {
		head, head_ok := semantic.proc_calling_head(state.artifact, proc_type, scratch)
		if !head_ok {
			return reported, void_require
		}
		for len(head) > 0 && head[len(head) - 1] == ' ' {
			head = head[:len(head) - 1]
		}
		rendered_params: [32]string
		for p := 0; p < param_count; p += 1 {
			text, text_ok := semantic.render_member_type(state.artifact, params[p], state.description, scratch)
			if !text_ok || len(text) == 0 {
				return reported, void_require
			}
			rendered_params[p] = text
		}
		rendered_results: [32]string
		for r := 0; r < result_count; r += 1 {
			text, text_ok := semantic.render_member_type(state.artifact, results[r], state.description, scratch)
			if !text_ok || len(text) == 0 {
				return reported, void_require
			}
			rendered_results[r] = text
		}
		message, message_ok := check_sig_shape_message(state, seen_fini, head, rendered_params[:param_count], rendered_results[:result_count])
		if !message_ok {
			return reported, void_require
		}
		if !check_report_notes(state, name_span, ATTR_SEM, message, "\tSuggestion: this can be bypassed, for the time being, with '#+feature global-context'", "") {
			return reported, void_require
		}
		reported = true
		return reported, void_require
	}
	if !semantic.proc_is_contextless(state.artifact, proc_type) {
		attr := "init"
		if seen_fini && !seen_init {
			attr = "fini"
		}
		if message, message_ok := check_pool_compose(state, "@(", attr, ") procedures must be declared as \"contextless\""); message_ok {
			if !check_report_notes(state, name_span, ATTR_SEM, message, "\tSuggestion: this can be bypassed, for the time being, with '#+feature global-context'", "") {
				return reported, void_require
			}
			reported = true
		}
	}
	return reported, void_require
}

// Composes one init/fini signature finding: the attribute, the
// normalized head, parenthesized parameter types, and the result
// suffix (none, one bare type, or a parenthesized list).
@(private="package", require_results)
check_sig_shape_message :: proc(state: ^Check_State, fini: bool, head: string, params, results: []string) -> (string, bool) {
	before := "@(init) procedures must have a signature type with no parameters nor results, got "
	if fini {
		before = "@(fini) procedures must have a signature type with no parameters nor results, got "
	}
	message, message_ok := check_pool_compose(state, before, head, "")
	if !message_ok {
		return "", false
	}
	// Bare `proc` hugs its parameter list; headed conventions keep
	// the reference space.
	open := "("
	if head != "proc" {
		open = " ("
	}
	message, message_ok = check_pool_compose(state, message, open, "")
	if !message_ok {
		return "", false
	}
	for param, p in params {
		if p > 0 {
			message, message_ok = check_pool_compose(state, message, ", ", param)
		} else {
			message, message_ok = check_pool_compose(state, message, param, "")
		}
		if !message_ok {
			return "", false
		}
	}
	message, message_ok = check_pool_compose(state, message, ")", "")
	if !message_ok {
		return "", false
	}
	if len(results) == 1 {
		message, message_ok = check_pool_compose(state, message, " -> ", results[0])
		if !message_ok {
			return "", false
		}
	} else if len(results) > 1 {
		message, message_ok = check_pool_compose(state, message, " -> (", "")
		if !message_ok {
			return "", false
		}
		for result, r in results {
			if r > 0 {
				message, message_ok = check_pool_compose(state, message, ", ", result)
			} else {
				message, message_ok = check_pool_compose(state, message, result, "")
			}
			if !message_ok {
				return "", false
			}
		}
		message, message_ok = check_pool_compose(state, message, ")", "")
		if !message_ok {
			return "", false
		}
	}
	return message, true
}

// Validates one nested-procedure attribute value in a body,
// sharing file value rules. Answers false only on tool failure.
@(private="package")
check_body_proc_attr_value :: proc(state: ^Check_State, active: []syntax.Node, entry: ^Attr_Entry, scratch: mem.Allocator, flags: ^Attr_Flags, reported: ^bool) -> bool {
	saved := state.active
	state.active = active
	value := check_eval(state, entry.value_node, scratch)
	state.active = saved
	if state.error != .None {
		return false
	}
	if !value.ok {
		return true
	}
	if value.deferred {
		return true
	}
	if value.poisoned {
		return true
	}
	switch entry.name {
	case "require":
		if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
			check_report(state, entry.value_span, ATTR_SEM, "Expected either a boolean or no parameter for 'require'")
			reported^ = true
		}
	case "cold":
		if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
			check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'cold' or no value whatsoever")
			reported^ = true
		}
	case "link_name", "link_prefix", "link_section":
		if _, text_ok := check_attr_string_text(state, value); !text_ok {
			if message, message_ok := check_attr_message(state, "Expected a string value for '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported^ = true
			}
		}
	case "export":
		if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
			if message, message_ok := check_attr_message(state, "Unknown attribute element name '", entry.name, "'"); message_ok {
				check_report(state, entry.entry_span, ATTR_SEM, message)
				reported^ = true
			}
		} else {
			flags.export_attr = true
		}
	case "disabled":
		if _, bool_ok := check_attr_bool_value(state, value); !bool_ok {
			check_report(state, entry.entry_span, ATTR_SEM, "Expected a boolean value for 'disabled'")
			reported^ = true
		} else {
			flags.disabled = true
		}
	case "deprecated":
		if text, text_ok := check_attr_string_text(state, value); text_ok {
			if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
				flags.deprecated = pooled
				flags.has_deprecated = true
			}
		} else {
			check_report(state, entry.entry_span, ATTR_SEM, "Expected a string value for 'deprecated'")
			reported^ = true
		}
	}
	return true
}

// Validates procedure suffix tags for optional results on one
// procedure type. Grammar owns unknown/duplicate/conflict
// findings; this resolves arity, second-result types, and mutual
// exclusion with reference spans: arity/exclusion/allocator at the
// procedure-type span, boolean at the second result type span.
// Poly-dependent types skip type checks; counts still check.
@(private="package")
check_proc_tag_policy :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, scope: semantic.Scope_ID, scratch: mem.Allocator) -> (reported: bool) {
	type_node, type_ok := check_at(nodes, proc_type)
	if !type_ok {
		return false
	}
	type_span := type_node.span
	tag_list: syntax.Node_ID
	{
		kids: [10]syntax.Node_ID
		n := check_children(nodes, proc_type, kids[:])
		for i in 0..<n {
			child, child_ok := check_at(nodes, kids[i])
			if child_ok && child.kind == .Procedure_Tag_List {
				tag_list = kids[i]
				break
			}
		}
	}
	if tag_list == 0 {
		return false
	}
	tags: [10]syntax.Node_ID
	tag_count := check_children(nodes, tag_list, tags[:])
	if tag_count < 0 {
		return false
	}
	has_ok, has_alloc := false, false
	for i in 0..<tag_count {
		tag, tag_ok := check_at(nodes, tags[i])
		if !tag_ok || tag.kind != .Procedure_Tag {
			continue
		}
		kids: [4]syntax.Node_ID
		n := check_children(nodes, tags[i], kids[:])
		for j in 0..<n {
			child, child_ok := check_at(nodes, kids[j])
			if !child_ok || child.kind != .Name {
				continue
			}
			if text, text_ok := check_node_text(state, child); text_ok {
				if text == "optional_ok" {
					has_ok = true
				} else if text == "optional_allocator_error" {
					has_alloc = true
				}
			}
		}
	}
	if !has_ok && !has_alloc {
		return false
	}
	if has_ok && has_alloc {
		check_report(state, type_span, TAG_SEM, "A procedure type cannot have both an #optional_ok tag and #optional_allocator_error")
		return true
	}
	// Expanded result count and second-result type node via the
	// shared signature reader (tags tolerated there).
	info: Sig_Info
	if !generic_read_signature(state, nodes, proc_type, &info) {
		return false
	}
	total := 0
	for i in 0..<info.result_count {
		if info.results[i].name_count > 0 {
			total += info.results[i].name_count
		} else {
			total += 1
		}
	}
	tag_name := "optional_ok"
	if has_alloc {
		tag_name = "optional_allocator_error"
	}
	if total != 2 {
		if message, message_ok := check_pool_compose(state, "A procedure type with the #", tag_name, ""); message_ok {
			digits: [20]u8
			got := ""
			remaining := total
			at := len(digits)
			if remaining == 0 {
				at -= 1
				digits[at] = '0'
			} else {
				for remaining > 0 && at > 0 {
					at -= 1
					digits[at] = u8(remaining % 10) + '0'
					remaining /= 10
				}
			}
			got = string(digits[at:])
			full, full_ok := check_pool_compose(state, string(message), " tag requires 2 return values, got ", got)
			if full_ok {
				check_report(state, type_span, TAG_SEM, full)
				return true
			}
		}
		return true
	}
	second := info.results[1].types
	if second == 0 {
		return false
	}
	if resolve_has_poly(nodes, second, 0) {
		return false
	}
	check_type_conventions(state, nodes, second)
	resolved, resolve_error := resolve_type(state.artifact, scope, state.snapshot, nodes, second, state.description, scratch, &state.matrix_dims)
	if resolve_error == .Undeclared_Name {
		return false
	}
	if resolve_error != .None || resolved.spec != 0 || resolved.pattern == 0 {
		return false
	}
	if has_ok {
		type_info, type_error := semantic.type_info(state.artifact, resolved.pattern)
		if type_error != .None {
			return false
		}
		if type_info.kind != .Boolean {
			second_node, second_ok := check_at(nodes, second)
			span := type_span
			spelling := "int"
			if second_ok {
				span = second_node.span
				if text, text_ok := check_node_text(state, second_node); text_ok {
					spelling = text
				}
			}
			if message, message_ok := check_pool_compose(state, "Second return value of an #optional_ok procedure must be a boolean, got ", spelling, ""); message_ok {
				check_report(state, span, TAG_SEM, message)
				return true
			}
			return true
		}
		return false
	}
	// Allocator-error goal: accept spellings ending in
	// Allocator_Error (runtime/mem); anything else reports the
	// reference wording with the written second-result spelling.
	second_node, second_ok := check_at(nodes, second)
	spelling := ""
	if second_ok {
		if text, text_ok := check_node_text(state, second_node); text_ok {
			spelling = text
		}
	}
	trimmed := spelling
	for len(trimmed) > 0 && (trimmed[0] == ' ' || trimmed[0] == '\t') {
		trimmed = trimmed[1:]
	}
	accepted := false
	if len(trimmed) >= len("Allocator_Error") && trimmed[len(trimmed) - len("Allocator_Error"):] == "Allocator_Error" {
		accepted = true
	}
	if !accepted {
		got := spelling
		if len(got) == 0 {
			got = "int"
		}
		if message, message_ok := check_pool_compose(state, "A procedure type with the #optional_allocator_error expects a `runtime.Allocator_Error`, got '", got, "'"); message_ok {
			check_report(state, type_span, TAG_SEM, message)
			return true
		}
		return true
	}
	return false
}

// Validates file attributes on one procedure declaration with its
// signature available for result-dependent checks (require_results
// arity, init/fini convention and arity). Records policy flags on
// the declaration and symbol maps. Answers deferred when an
// attribute value awaits typing; ok=false only on tool failure.
// Reported findings never stop the caller: signature and body
// checking still proceed.
@(private="package")
check_file_proc_attrs :: proc(state: ^Check_State, index: int, nodes: []syntax.Node, proc_type: syntax.Node_ID, scratch: mem.Allocator) -> (deferred: bool, ok: bool) {
	decl := state.decls[index]
	proc_node, proc_ok := check_at(nodes, proc_type)
	proc_span := decl.value_span
	if proc_ok {
		proc_span = proc_node.span
	}
	flags, attr_reported, attr_wait := check_file_attr_policy(state, state.outline, decl.attr_wrapper, decl.decl_span, proc_span, true, false, scratch)
	if state.error != .None {
		return false, false
	}
	if attr_wait {
		return true, true
	}
	_ = attr_reported
	// Result-dependent checks share one signature read.
	info: Sig_Info
	info_ok := generic_read_signature(state, nodes, proc_type, &info)
	if flags.require_results && info_ok {
		total := 0
		for i in 0..<info.result_count {
			if info.results[i].name_count > 0 {
				total += info.results[i].name_count
			} else {
				total += 1
			}
		}
		if total == 0 {
			check_report(state, proc_span, ATTR_SEM, "'require_results' is not needed on a procedure with no results")
			flags.require_results = false
		}
	}
	if (flags.init_attr || flags.fini_attr) && info_ok && resolve_has_poly(nodes, proc_type, 0) {
		// Generic signatures validate here from syntactic parts:
		// non-generic signatures validate after their type builds
		// in procedure completion, where resolved spellings render.
		attr_name := "init"
		if flags.fini_attr {
			attr_name = "fini"
		}
		// Shape before convention, matching the reference: any
		// parameter or result reports the normalized signature,
		// and only empty signatures reach the contextless rule.
		param_texts: [32]string
		param_count := 0
		for i in 0..<info.param_count {
			n := 1 if info.params[i].name_count == 0 else info.params[i].name_count
			text := ""
			if tnode, tn_ok := check_at(nodes, info.params[i].types); tn_ok {
				if t, t_ok := check_node_text(state, tnode); t_ok {
					text = t
				}
			}
			for _ in 0..<n {
				if param_count < len(param_texts) {
					param_texts[param_count] = text
					param_count += 1
				}
			}
		}
		result_texts: [32]string
		result_count := 0
		for i in 0..<info.result_count {
			n := 1 if info.results[i].name_count == 0 else info.results[i].name_count
			text := ""
			if tnode, tn_ok := check_at(nodes, info.results[i].types); tn_ok {
				if t, t_ok := check_node_text(state, tnode); t_ok {
					text = t
				}
			}
			// Results naming a polymorphic parameter render
			// with its `$`, matching the reference.
			for ptext in param_texts[:param_count] {
				if len(ptext) > 1 && ptext[0] == '$' && text == ptext[1:] {
					if prefixed, prefixed_ok := check_pool_compose(state, "$", text, ""); prefixed_ok {
						text = prefixed
					}
					break
				}
			}
			for _ in 0..<n {
				if result_count < len(result_texts) {
					result_texts[result_count] = text
					result_count += 1
				}
			}
		}
		// The convention decodes like a string literal for the
		// contextless rule and the message head, so escaped
		// spellings behave; undecodable spellings keep the
		// stripped raw text.
		convention := check_strip_convention(info.convention)
		type_kids: [10]syntax.Node_ID
		if type_count := check_children(nodes, proc_type, type_kids[:]); type_count >= 0 {
			for i in 0..<type_count {
				child, child_ok := check_at(nodes, type_kids[i])
				if !child_ok || child.kind != .Calling_Convention {
					continue
				}
				if decoded, decode_ok := check_convention_text(state, nodes, type_kids[i]); decode_ok {
					convention = decoded
				}
				break
			}
		}
		if param_count > 0 || result_count > 0 {
			if message, message_ok := check_init_sig_message(state, attr_name == "fini", convention, param_texts[:param_count], result_texts[:result_count]); message_ok {
				check_report_notes(state, decl.decl_span, ATTR_SEM, message, "\tSuggestion: this can be bypassed, for the time being, with '#+feature global-context'", "")
			}
		} else if convention != "contextless" {
			if message, message_ok := check_pool_compose(state, "@(", attr_name, ") procedures must be declared as \"contextless\""); message_ok {
				check_report_notes(state, decl.decl_span, ATTR_SEM, message, "\tSuggestion: this can be bypassed, for the time being, with '#+feature global-context'", "")
			}
		}
	}
	state.decls[index].attr_flags = flags
	state.decls[index].has_attr = true
	check_record_attr_symbol(state, state.symbols[index], flags)
	if state.error != .None {
		return false, false
	}
	// Private symbols keep their recorded kind; visibility through
	// `using` already skips private members per lookup, so no
	// symbol rewrite is needed for single-file checks.
	return false, true
}

// Strips one raw convention literal to its bare name: quoted or
// backticked spellings unwrap, anything else passes through.
// The empty convention answers empty, never a default name.
@(private="package", require_results)
check_strip_convention :: proc(text: string) -> string {
	inner := text
	if len(inner) >= 2 {
		if (inner[0] == '"' && inner[len(inner) - 1] == '"') || (inner[0] == '`' && inner[len(inner) - 1] == '`') {
			inner = inner[1:len(inner) - 1]
		}
	}
	return inner
}

// Composes one plain init/fini signature finding from a bare
// convention name and syntactic signature parts: the normalized
// head (empty/`odin` omitted, `c` as `cdecl`), parenthesized
// parameter type texts, and the result suffix (none, one bare type,
// or a parenthesized list). Written spellings render verbatim, so
// named aliases keep their source text where the reference resolves
// them.
@(private="package", require_results)
check_init_sig_message :: proc(state: ^Check_State, fini: bool, convention: string, params, results: []string) -> (string, bool) {
	before := "@(init) procedures must have a signature type with no parameters nor results, got "
	if fini {
		before = "@(fini) procedures must have a signature type with no parameters nor results, got "
	}
	head := "proc"
	switch check_strip_convention(convention) {
	case "", "odin":
	case "c":
		head = "proc \"cdecl\""
	case:
		if conv, conv_ok := check_pool_compose(state, "proc \"", check_strip_convention(convention), "\""); conv_ok {
			head = conv
		} else {
			return "", false
		}
	}
	message, message_ok := check_pool_compose(state, before, head, "")
	if !message_ok {
		return "", false
	}
	if len(head) > len("proc") {
		message, message_ok = check_pool_compose(state, message, " (", "")
	} else {
		message, message_ok = check_pool_compose(state, message, "(", "")
	}
	if !message_ok {
		return "", false
	}
	for param, p in params {
		if p > 0 {
			message, message_ok = check_pool_compose(state, message, ", ", param)
		} else {
			message, message_ok = check_pool_compose(state, message, param, "")
		}
		if !message_ok {
			return "", false
		}
	}
	message, message_ok = check_pool_compose(state, message, ")", "")
	if !message_ok {
		return "", false
	}
	if len(results) == 1 {
		message, message_ok = check_pool_compose(state, message, " -> ", results[0])
	} else if len(results) > 1 {
		message, message_ok = check_pool_compose(state, message, " -> (", "")
		if !message_ok {
			return "", false
		}
		for result, r in results {
			if r > 0 {
				message, message_ok = check_pool_compose(state, message, ", ", result)
			} else {
				message, message_ok = check_pool_compose(state, message, result, "")
			}
			if !message_ok {
				return "", false
			}
		}
		message, message_ok = check_pool_compose(state, message, ")", "")
	}
	if !message_ok {
		return "", false
	}
	return message, true
}

// Records result-use and deprecation policy for one file symbol.
@(private="package")
check_record_attr_symbol :: proc(state: ^Check_State, symbol: semantic.Symbol_ID, flags: Attr_Flags) {
	if symbol == 0 {
		return
	}
	if flags.require_results {
		if state.require_results == nil {
			state.require_results = make(map[semantic.Symbol_ID]bool, 64, state.allocator)
			if state.require_results == nil {
				state.error = .Capacity
				return
			}
		}
		state.require_results[symbol] = true
	}
	if flags.has_deprecated {
		if state.deprecated == nil {
			state.deprecated = make(map[semantic.Symbol_ID]string, 64, state.allocator)
			if state.deprecated == nil {
				state.error = .Capacity
				return
			}
		}
		state.deprecated[symbol] = flags.deprecated
	}
}

// Digs through checking-statement and attribute layers to the
// attached local declaration, if any. Bounds checking wrappers
// keep their policy around the declaration; nested attribute
// wrappers keep their own validation at their own walk.
@(private="package", require_results)
body_ultimate_local :: proc(active: []syntax.Node, id: syntax.Node_ID) -> (syntax.Node_ID, bool) {
	current := id
	for _ in 0..<8 {
		node, node_ok := check_at(active, current)
		if !node_ok {
			return 0, false
		}
		#partial switch node.kind {
		case .Local_Declaration:
			return current, true
		case .Attributed_Declaration:
			inner, _ := body_unwrap_attr(active, current)
			if inner == current {
				return 0, false
			}
			current = inner
		case .Checking_Statement:
			kids: [64]syntax.Node_ID
			n := body_child_ids(active, current, kids[:])
			found: syntax.Node_ID
			for i in 0..<n {
				child, child_ok := check_at(active, kids[i])
				if !child_ok {
					return 0, false
				}
				if child.kind == .Operator || child.kind == .Name {
					continue
				}
				if found != 0 {
					return 0, false
				}
				found = kids[i]
			}
			if found == 0 {
				return 0, false
			}
			current = found
		case:
			return 0, false
		}
	}
	return 0, false
}

// Records body require/deprecated policy after the declaration
// completes. Silent collection only: validation already reported.
// Looks up each declared name in the walk scope and marks the
// state maps so later call sites enforce result-use and
// deprecation.
@(private="package")
body_record_attr_flags :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	inner, wrapper := body_unwrap_attr(active, id)
	if wrapper == 0 {
		return
	}
	ultimate, ultimate_ok := body_ultimate_local(active, inner)
	if !ultimate_ok {
		return
	}
	inner_node, inner_ok := check_at(active, ultimate)
	if !inner_ok || inner_node.kind != .Local_Declaration {
		return
	}
	names, _, values, _, _, split_ok := body_classify_local(state, active, ultimate)
	if !split_ok || names == 0 {
		return
	}
	is_proc := false
	proc_expr: syntax.Node_ID
	if values != 0 {
		probe: [BODY_KIDS]syntax.Node_ID
		if body_expr_ids(active, values, probe[:]) == 1 {
			if proc_node, proc_ok := check_at(active, probe[0]); proc_ok && proc_node.kind == .Procedure_Expression {
				is_proc = true
				proc_expr = probe[0]
			}
		}
	}
	if !is_proc {
		return
	}
	entries: [64]Attr_Entry
	count, collect_ok := check_collect_attr_entries(state, active, wrapper, false, entries[:])
	if !collect_ok {
		return
	}
	seen_require, seen_deprecated := false, false
	deprecated_text := ""
	for i in 0..<count {
		if entries[i].name == "require_results" && !seen_require {
			seen_require = true
		}
		if entries[i].name == "deprecated" && !seen_deprecated {
			seen_deprecated = true
			if entries[i].has_value && entries[i].value_node != 0 {
				saved := state.active
				state.active = active
				value := check_eval(state, entries[i].value_node, walker.scratch)
				state.active = saved
				if state.error != .None || !value.ok || value.deferred || value.poisoned {
					continue
				}
				if text, text_ok := check_attr_string_text(state, value); text_ok {
					if pooled, pooled_ok := check_pool_copy(state, text); pooled_ok {
						deprecated_text = pooled
					} else {
						return
					}
				} else {
					continue
				}
			}
		}
	}
	if !seen_require && !seen_deprecated {
		return
	}
	// Result-less procedures never record require_results: the
	// validation pass already reported the arity finding.
	if seen_require && proc_expr != 0 {
		made := body_literal_proc_type(walker, active, proc_expr, "")
		if state.error != .None {
			return
		}
		if made != 0 {
			if result_count, count_ok := check_call_result_count(state, made); count_ok && result_count == 0 {
				seen_require = false
			}
		} else {
			// Unresolvable signatures keep the unchecked path.
			seen_require = false
		}
	}
	name_kids: [BODY_KIDS]syntax.Node_ID
	name_count := body_child_ids(active, names, name_kids[:])
	for i in 0..<name_count {
		name_node, name_ok := check_at(active, name_kids[i])
		if !name_ok || name_node.kind != .Name {
			continue
		}
		text, text_ok := check_node_text(state, name_node)
		if !text_ok || len(text) == 0 || text == "_" {
			continue
		}
		found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, text)
		if lookup_error != .None || found == 0 {
			continue
		}
		own, scope_error := semantic.symbol_scope(state.artifact, found)
		if scope_error != .None || own != walker.scope {
			continue
		}
		if seen_require {
			if state.require_results == nil {
				state.require_results = make(map[semantic.Symbol_ID]bool, 64, state.allocator)
				if state.require_results == nil {
					state.error = .Capacity
					return
				}
			}
			state.require_results[found] = true
		}
		if seen_deprecated && len(deprecated_text) > 0 {
			if state.deprecated == nil {
				state.deprecated = make(map[semantic.Symbol_ID]string, 64, state.allocator)
				if state.deprecated == nil {
					state.error = .Capacity
					return
				}
			}
			state.deprecated[found] = deprecated_text
		}
	}
}

// Answers the directly named symbol of one call, if the callee
// is a bare identifier resolving to a declared symbol. Callers
// filter by their own policy maps (require_results, deprecated),
// so no kind check happens here: nested procedures declare as
// constants while file procedures declare as procedures, and
// procedure-valued variables must never match their initializer.
@(private="package")
check_call_proc_symbol :: proc(state: ^Check_State, nodes: []syntax.Node, call: syntax.Node_ID) -> (semantic.Symbol_ID, bool) {
	call_node, call_ok := check_at(nodes, call)
	if !call_ok || call_node.kind != .Call_Expression {
		return 0, false
	}
	kids: [8]syntax.Node_ID
	n := check_children(nodes, call, kids[:])
	for i in 0..<n {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok || child.kind != .Identifier_Expression {
			continue
		}
		text, text_ok := check_node_text(state, child)
		if !text_ok || len(text) == 0 {
			return 0, false
		}
		found, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
		if lookup_error != .None || found == 0 {
			return 0, false
		}
		return found, true
	}
	return 0, false
}

// Enforces require_results and deprecated policy at one call site:
// bare or deferred calls to flagged procedures report at the call
// span (errors for result-use, warnings for deprecation).
@(private="package")
check_attr_call_site :: proc(state: ^Check_State, nodes: []syntax.Node, call: syntax.Node_ID, span: source.Span) {
	symbol, symbol_ok := check_call_proc_symbol(state, nodes, call)
	if !symbol_ok {
		return
	}
	if state.require_results != nil {
		if _, marked := state.require_results[symbol]; marked {
			name := "procedure"
			if text, text_error := semantic.symbol_name(state.artifact, symbol); text_error == .None && len(text) > 0 {
				name = text
			}
			if message, message_ok := check_pool_compose(state, "'", name, "' requires that its results must be handled"); message_ok {
				check_report(state, span, ATTR_SEM, message)
			}
			return
		}
	}
	if state.deprecated != nil {
		if message_text, marked := state.deprecated[symbol]; marked {
			name := "procedure"
			if text, text_error := semantic.symbol_name(state.artifact, symbol); text_error == .None && len(text) > 0 {
				name = text
			}
			prefix, prefix_ok := check_pool_compose(state, name, " is deprecated: ", message_text)
			if prefix_ok {
				check_report_warning(state, span, ATTR_SEM, prefix)
			}
		}
	}
}

// Answers whether one call value targets an optional-result
// procedure with two results. Single-value positions take the
// first result instead of the multi-result shapes; multi-value
// positions fan out normally.
@(private="package", require_results)
check_optional_call :: proc(state: ^Check_State, value: Check_Value) -> bool {
	if value.call_proc == 0 || value.gated {
		return false
	}
	if state.optional_procs == nil {
		return false
	}
	if _, marked := state.optional_procs[value.call_proc]; !marked {
		return false
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	return count_ok && count == 2
}

// Answers the first result operand of one optional two-result
// call for single-value positions.
@(private="package")
check_optional_first :: proc(state: ^Check_State, value: Check_Value) -> (semantic.Operand, bool) {
	types: [2]semantic.Type_ID
	filled, fill_error := semantic.proc_result_types(state.artifact, value.call_proc, types[:])
	if fill_error != .None || filled != 2 || types[0] == 0 {
		return {}, false
	}
	return semantic.Operand{type = types[0]}, true
}

// Records one procedure type carrying an optional-result suffix
// tag for single-value call mapping. Anything else leaves the
// set alone.
@(private="package")
check_note_optional_tag :: proc(state: ^Check_State, nodes: []syntax.Node, proc_type: syntax.Node_ID, made: semantic.Type_ID) {
	if made == 0 {
		return
	}
	kids: [10]syntax.Node_ID
	n := check_children(nodes, proc_type, kids[:])
	for i in 0..<n {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok || child.kind != .Procedure_Tag_List {
			continue
		}
		tags: [10]syntax.Node_ID
		tag_count := check_children(nodes, kids[i], tags[:])
		for j in 0..<tag_count {
			tag, tag_ok := check_at(nodes, tags[j])
			if !tag_ok || tag.kind != .Procedure_Tag {
				continue
			}
			parts: [4]syntax.Node_ID
			part_count := check_children(nodes, tags[j], parts[:])
			for k in 0..<part_count {
				part, part_ok := check_at(nodes, parts[k])
				if !part_ok || part.kind != .Name {
					continue
				}
				if text, text_ok := check_node_text(state, part); text_ok && (text == "optional_ok" || text == "optional_allocator_error") {
					if state.optional_procs == nil {
						state.optional_procs = make(map[semantic.Type_ID]bool, 64, state.allocator)
						if state.optional_procs == nil {
							state.error = .Capacity
							return
						}
					}
					state.optional_procs[made] = true
					return
				}
			}
		}
	}
}
