package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"

@(private="package", require_results)
retained_union_variants_equal :: proc(artifact: Artifact, a, b: Type_ID) -> (bool, Error) {
	equal, error := types_equal(artifact, a, b)
	if error != .None || equal {return equal, error}
	left, left_error := retained_underlying_type(artifact, a)
	data := (^Artifact_Data)(artifact)
	if left_error != .None {
		identity, identity_error := type_identity(artifact, a)
		if identity_error == .None && data.types[int(identity) - 1].kind == .Distinct &&
		   data.types[int(identity) - 1].elem_a == 0 {
			right, right_error := retained_underlying_type(artifact, b)
			if right_error == .None && data.types[int(right) - 1].kind != .Proc {return false, .None}
		}
		return false, left_error
	}
	if data.types[int(left) - 1].kind != .Proc {return false, .None}
	right, right_error := retained_underlying_type(artifact, b)
	if right_error != .None {return false, right_error}
	if data.types[int(right) - 1].kind != .Proc {return false, .None}
	return types_equal(artifact, left, right)
}

@(private="package", require_results)
retained_union_recovery_variant :: proc "contextless" (checker: ^Retained_Checker_Data, data: ^Artifact_Data, variant, invalid: Type_ID) -> (Type_ID, string, bool) {
	current := variant
	for _ in 0..=len(data.types) {
		id, valid := canonical_id(data, current)
		if !valid {return 0, "", false}
		if invalid != 0 && id == invalid {return id, "", true}
		for declaration, index in checker.declarations {
			if declaration.named_type_owner == id && declaration.state == .Constructed &&
			   retained_type_cycle_includes(checker, index) {
				symbol := declaration.collected.symbol
				if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return 0, "", false}
				name := member_name(data, data.symbols[int(symbol) - 1])
				return id, name, name != ""
			}
		}
		info := data.types[int(id) - 1]
		if info.kind != .Array || !retained_array_count_proven(info.count) {return 0, "", false}
		if info.elem_a == 0 || u64(info.elem_a) >= u64(id) {return 0, "", false}
		current = info.elem_a
	}
	return 0, "", false
}

@(private="package", require_results)
retained_union_recovery_composite :: proc "contextless" (data: ^Artifact_Data, variant, invalid: Type_ID, depth: int) -> (valid, contains_invalid: bool) {
	if invalid == 0 || depth >= 65 {return false, false}
	id, ok := canonical_id(data, variant)
	if !ok {return false, false}
	if id == invalid {return true, true}
	path: [65]Type_ID
	if retained_type_proven(data, id, &path, 0) {return true, false}
	info := data.types[int(id) - 1]
	if info.kind == .Array && retained_array_count_proven(info.count) &&
	   info.elem_a != 0 && u64(info.elem_a) < u64(id) {
		return retained_union_recovery_composite(data, info.elem_a, invalid, depth + 1)
	}
	if info.kind != .Struct || !info.retained_struct || info.retained_soa || info.retained_aggregate_invalid ||
	   info.members == 0 || u64(info.members) > u64(len(data.scopes)) {return false, false}
	if _, found := find_policy(data, id); found {return false, false}
	found_invalid := false
	for field in data.symbols {
		if field.scope != info.members {continue}
		if field.kind != .Variable {return false, false}
		field_valid, nested_invalid := retained_union_recovery_composite(data, field.type, invalid, depth + 1)
		if !field_valid {return false, false}
		found_invalid = found_invalid || nested_invalid
	}
	return true, found_invalid
}

@(private="package", require_results)
retained_union_duplicate_variant :: proc(input: Retained_Check_Input, members: Scope_ID, variant: Type_ID, report: ^Uncovered_Report, invalid: Type_ID = 0) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	index := 0
	for symbol in data.symbols {
		if symbol.scope != members {continue}
		if symbol.kind != .Variable || member_name(data, symbol) != "" {return false, .Invalid_Scope}
		equal, equal_error := retained_union_variants_equal(checker.artifact, symbol.type, variant)
		if equal_error != .None {return false, equal_error}
		if equal {
			path: [65]Type_ID
			recovery_leaf, recovery_name, recovery := retained_union_recovery_variant(checker, data, variant, invalid)
			composite_valid, composite_invalid := retained_union_recovery_composite(data, variant, invalid, 0)
			if input.diagnostics == nil || !retained_type_proven(data, variant, &path, 0) &&
			   !recovery && !(composite_valid && composite_invalid) {
				return false, retained_uncovered_node(input, report)
			}
			current, node_error := syntax.node(input.tree, input.node)
			if node_error != .None || current.parent == 0 {return false, .Invalid_Value}
			previous, previous_error := syntax.first_child(input.tree, current.parent)
			if previous_error != .None || previous == 0 {return false, .Invalid_Value}
			for _ in 0..<index {
				previous, previous_error = syntax.next_sibling(input.tree, previous)
				if previous_error != .None || previous == 0 {return false, .Invalid_Value}
			}
			previous_node, previous_node_error := syntax.node(input.tree, previous)
			if previous_node_error != .None {return false, .Invalid_Value}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
			defer mem.dynamic_arena_destroy(&arena)
			spelling, rendered := render_deref_type(checker.artifact, variant, input.description, mem.dynamic_arena_allocator(&arena))
			if !rendered && recovery_name != "" {
				if variant == recovery_leaf {
					spelling, rendered = recovery_name, true
				} else {
					spelling, rendered = retained_render_type_chain(checker.artifact, variant, input.description, mem.dynamic_arena_allocator(&arena), 0, recovery_leaf, recovery_name)
				}
			}
			if !rendered {return false, retained_uncovered_node(input, report)}
			prefix, suffix := "Duplicate variant type '", "'"
			if len(spelling) > max(int) - len(prefix) - len(suffix) {return false, .Too_Large}
			message := make([]u8, len(prefix) + len(spelling) + len(suffix), input.scratch)
			if message == nil {return false, .Allocation_Failed}
			defer delete(message, input.scratch)
			at := copy(message, prefix)
			at += copy(message[at:], spelling)
			at += copy(message[at:], suffix)
			labels := [?]diagnostic.Label{{span = previous_node.span, message = "Previous found"}}
			error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM005", severity = .Error, primary = current.span,
				message = string(message[:at]), labels = labels[:],
			})
			return true, error
		}
		index += 1
	}
	return false, .None
}

@(private="package", require_results)
retained_union_add :: proc(artifact: Artifact, members: Scope_ID, variant: Type_ID, span: source.Span) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if members == 0 || u64(members) > u64(len(data.scopes)) ||
	   data.scopes[int(members) - 1].kind != .Block {return .Invalid_Scope}
	if variant == 0 || u64(variant) > u64(len(data.types)) {return .Invalid_Type}
	for info in data.types {
		if info.members == members || info.params == members || info.results == members {return .Invalid_Scope}
	}
	for symbol in data.symbols {
		if symbol.scope != members {continue}
		if symbol.kind != .Variable || member_name(data, symbol) != "" {return .Invalid_Scope}
		equal, equal_error := retained_union_variants_equal(artifact, symbol.type, variant)
		if equal_error != .None {return equal_error}
		if equal {return .Invalid_Value}
	}
	_, symbol_error := artifact_symbol(artifact, "_", members, .Variable, variant, false, span)
	return symbol_error
}

@(private="package", require_results)
retained_union_type :: proc(artifact: Artifact, members: Scope_ID, nil_policy := Nil_Policy.Tagged, alignment: u64 = 0, description := target.Description{}, allow_invalid_nil := false) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if nil_policy != .Tagged && nil_policy != .No_Nil && nil_policy != .Shared_Nil {return 0, .Invalid_Value}
	if alignment > RETAINED_CUSTOM_ALIGN_LIMIT || alignment != 0 && alignment & (alignment - 1) != 0 {return 0, .Invalid_Value}
	if alignment != 0 && data.retained_layout_bound && data.retained_layout != description.layout {return 0, .Invalid_Kind}
	if members == 0 || u64(members) > u64(len(data.scopes)) ||
	   data.scopes[int(members) - 1].kind != .Block {return 0, .Invalid_Scope}
	for info in data.types {
		if info.members == members || info.params == members || info.results == members {return 0, .Invalid_Scope}
	}
	count := 0
	for symbol, index in data.symbols {
		if symbol.scope != members {continue}
		if symbol.kind != .Variable || member_name(data, symbol) != "" {
			return 0, .Invalid_Scope
		}
		for earlier in data.symbols[:index] {
			if earlier.scope != members {continue}
			equal, equal_error := retained_union_variants_equal(artifact, earlier.type, symbol.type)
			if equal_error != .None {return 0, equal_error}
			if equal {return 0, .Invalid_Value}
		}
		count += 1
		if nil_policy == .Shared_Nil {
			has_nil, nil_error := retained_union_has_nil(data, symbol.type)
			if nil_error != .None {return 0, nil_error}
			if !has_nil && !allow_invalid_nil {return 0, .Invalid_Value}
		}
	}
	if nil_policy == .No_Nil && count < 2 && !allow_invalid_nil {return 0, .Invalid_Value}
	if alignment != 0 && count == 0 {return 0, .Invalid_Value}
	natural_alignment: u64
	if alignment != 0 {
		_, natural, extent_error := union_payload(data, Type_Info{members = members}, description, 1)
		if extent_error != .None {return 0, extent_error}
		natural_alignment = natural
	}
	id, append_error := append_type(data, Type_Info{
		kind = .Union, members = members, retained_union = true, retained_union_nil = nil_policy, retained_union_invalid_nil = allow_invalid_nil,
		retained_union_align = alignment, retained_union_natural_align = natural_alignment,
	})
	if append_error != .None {return 0, append_error}
	if alignment != 0 {data.retained_layout, data.retained_layout_bound = description.layout, true}
	return id, .None
}

@(private="package", require_results)
retained_union_empty_alignment_diagnostic :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = argument
	if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	part, part_error := syntax.node(input.tree, argument)
	if part_error != .None {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM076", severity = .Error, primary = part.span,
		message = "An empty union cannot have a custom alignment",
	})
}

@(private="package", require_results)
retained_union_no_nil_diagnostic :: proc(input: Retained_Check_Input, node, operator: syntax.Node_ID, empty: bool, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = node
	if input.diagnostics == nil {return retained_uncovered_node(uncovered, report)}
	part, part_error := syntax.node(input.tree, operator if empty else node)
	if part_error != .None {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM072", severity = .Error, primary = part.span,
		message = "A union with #no_nil must have at least 2 variants",
	})
}

@(private="package", require_results)
retained_union_shared_nil_diagnostic :: proc(input: Retained_Check_Input, variant: Type_ID, span: source.Span, report: ^Uncovered_Report) -> Error {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	path: [65]Type_ID
	if input.diagnostics == nil || !retained_type_proven(data, variant, &path, 0) {
		return retained_uncovered_node(input, report)
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, variant, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return retained_uncovered_node(input, report)}
	prefix := "Each variant of a union with #shared_nil must have a 'nil' value, got "
	if len(spelling) > max(int) - len(prefix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(spelling), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM071", severity = .Error, primary = span, message = string(message[:at]),
	})
}

@(private="package", require_results)
retained_union_has_nil :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> (bool, Error) {
	current := id
	for _ in 0..=len(data.types) {
		canonical, valid := canonical_id(data, current)
		if !valid {return false, .Invalid_Type}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Distinct:
			if info.elem_a == 0 {return false, .Invalid_Type}
			current = info.elem_a
		case .Basic:
			if info.basic.untyped != .Invalid || info.basic.typed == .Invalid {return false, .Invalid_Kind}
			return info.basic.typed == .Rawptr || info.basic.typed == .Any ||
			       info.basic.typed == .CString || info.basic.typed == .CString16 ||
			       info.basic.typed == .Typeid, .None
		case .Raw_Pointer, .Any, .CString, .Typeid, .Enum, .Bit_Set,
		     .Slice, .Proc, .Pointer, .Multi_Pointer, .SOA_Pointer, .Dynamic_Array, .Map:
			return true, .None
		case .Union:
			policy := Nil_Policy.Tagged
			if info.retained_union {
				policy = info.retained_union_nil
			} else if legacy, found := find_policy(data, canonical); found {
				policy = legacy.nil_policy
			}
			return policy != .No_Nil, .None
		case .Struct:
			if !info.retained_struct {return false, .Invalid_Kind}
			return info.retained_soa && (info.retained_soa_slice || info.retained_soa_dynamic), .None
		case .Boolean, .Integer, .Float, .String, .Array, .Enumerated_Array, .Fixed_Dynamic_Array, .Matrix:
			return false, .None
		case:
			return false, .Invalid_Kind
		}
	}
	return false, .Invalid_Type
}

@(private="package", require_results)
retained_union_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info, shape: bool) -> bool {
	if !a.retained_union || !b.retained_union || a.retained_union_nil != b.retained_union_nil {return false}
	if a.retained_union_align != b.retained_union_align {
		a_alignment, b_alignment := a.retained_union_align, b.retained_union_align
		if a_alignment == 0 {a_alignment = b.retained_union_natural_align}
		if b_alignment == 0 {b_alignment = a.retained_union_natural_align}
		if a_alignment != b_alignment {return false}
	}
	_, a_policy := find_policy(data, a_id)
	_, b_policy := find_policy(data, b_id)
	if a_policy || b_policy {return false}
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a.members {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b.members {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols)
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != .Variable || right.kind != .Variable ||
		   member_name(data, left) != "" || member_name(data, right) != "" {return false}
		if shape {
			if !shape_equal(data, left.type, right.type) {return false}
		} else if !operands_equal(data, left.type, right.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_union_pointer_like :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> bool {
	current := id
	for _ in 0..=len(data.types) {
		canonical, valid := canonical_id(data, current)
		if !valid {return false}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Distinct:
			current = info.elem_a
		case .Pointer, .Multi_Pointer, .Proc, .CString, .Raw_Pointer:
			return true
		case .Basic:
			return info.basic.typed == .CString || info.basic.typed == .CString16 || info.basic.typed == .Rawptr
		case:
			return false
		}
	}
	return false
}

@(private="package", require_results)
retained_union_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	size, alignment, error := union_payload(data, info, description, depth)
	if error != .None {return 0, 0, error}
	count := count_variants(data, info.members)
	if count == 0 {return 0, 1, .None}
	if info.retained_union_align != 0 {alignment = info.retained_union_align}
	if count == 1 {
		for symbol in data.symbols {
			if symbol.scope == info.members && symbol.kind == .Variable && member_name(data, symbol) == "" &&
			   retained_union_pointer_like(data, symbol.type) {
				rounded, round_error := align_up(size, alignment)
				return rounded, alignment, round_error
			}
		}
	}
	if description.layout.max_align == 0 {return 0, 0, .Invalid_Kind}
	tag := tag_width(count)
	if alignment > tag {tag = alignment}
	if tag > u64(description.layout.max_align) {tag = u64(description.layout.max_align)}
	if tag > 8 {tag = 8}
	at, at_error := align_up(size, tag)
	if at_error != .None {return 0, 0, at_error}
	if at > max(u64) - tag {return 0, 0, .Overflow}
	result, result_error := align_up(at + tag, alignment)
	if result_error != .None {return 0, 0, result_error}
	return result, alignment, .None
}
