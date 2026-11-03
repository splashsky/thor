package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Field selection and indexing over resolved operands (see
// select-checking.md). Selection resolves struct fields through one
// pointer dereference and `using` promotion; indexing covers arrays,
// slices, strings, pointers to arrays, and maps with constant bounds
// checking. Construction failures return Errors; language violations
// report SEM011 (selection) and SEM012 (index) into caller buffers.
// Result types without names render as builtin spellings where known
// and "the operand type" otherwise: there is no type printer yet.

// Selects a named field from a struct value, or swizzles an array by
// `x`/`y`/`z`/`w` and `r`/`g`/`b`/`a` letters bounded by its length.
// One pointer level dereferences automatically; deeper pointers,
// unions, and every other type report the missing field. Procedure
// bases take the declared-by shape instead. `using`
// members promote in edge order, and direct members win over promoted
// ones. The external flag marks bases from another package, where
// private fields stay hidden.
@(require_results)
check_select :: proc(artifact: Artifact, base: Operand, field: string, external: bool, span, base_span: source.Span, base_spelling, base_type_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, base, description)
	if side_error != .None {
		return {}, state.diagnostics, side_error
	}
	if side.type != 0 {
		base_info, base_error := type_info(artifact, side.type)
		if base_error != .None {
			return {}, state.diagnostics, base_error
		}
		// Procedure bases take the declared-by shape at the whole
		// selector: procedures carry no selectable fields.
		if base_info.kind == .Proc {
			emit_not_declared_by(&state, span, field, base_spelling)
			return {}, drained(&state)
		}
	}
	base_domain := type_spelling_or(base_type_spelling, artifact, side.type, description)
	// Close direct-field spellings suggest, through pointers and
	// anything non-struct staying head-only, matching the
	// reference. Missing fields locate at the base expression
	// while the declared-by shape above keeps the whole span.
	suggest_notes, suggest_ok := compose_offset_suggest_notes(&state, artifact, side.type, field, scratch)
	if !suggest_ok {
		state.exhausted = true
		return {}, state.diagnostics, .None
	}
	info, found := select_target(artifact, side)
	if !found {
		array, array_ok := swizzle_target(artifact, side)
		if array_ok {
			return check_swizzle_letters(artifact, array, field, base_span, base_spelling, base_domain, scratch, &state)
		}
		emit_has_no_field(&state, base_span, base_spelling, base_domain, field, suggest_notes)
		return {}, drained(&state)
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, state.diagnostics, data_error
	}
	member := find_field(data, info.members, field, external)
	if member == 0 {
		emit_has_no_field(&state, base_span, base_spelling, base_domain, field, suggest_notes)
		return {}, drained(&state)
	}
	return Operand{type = data.symbols[int(member) - 1].type}, drained(&state)
}

// Selects through a named type: enum members answer the member's
// enum type with its recorded integer constant, while any other
// type, or an unknown member, reports the type-position shape under
// `SEM011`. Type-position selection never answers struct or union
// members, matching the reference.
@(require_results)
check_select_type :: proc(artifact: Artifact, type: Type_ID, type_spelling, field: string, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	_ = scratch
	canonical, canonical_error := type_identity(artifact, type)
	if canonical_error != .None {
		return {}, state.diagnostics, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, state.diagnostics, info_error
	}
	if info.kind == .Enum {
		data, data_error := artifact_data(artifact)
		if data_error != .None {
			return {}, state.diagnostics, data_error
		}
		member := find_field(data, info.members, field, false)
		if member != 0 {
			answer := Operand{type = data.symbols[int(member) - 1].type}
			for row in data.enum_values {
				if row.owner == canonical && row.symbol == member {
					answer.constant = row.value
					break
				}
			}
			return answer, drained(&state)
		}
	}
	emit_has_no_type_field(&state, span, type_spelling, field)
	return {}, drained(&state)
}

// Resolves a contextual enum selector, retaining the requested type's identity.
// Missing members report their name and close-member suggestions.
@(require_results)
check_implicit_enum_selector :: proc(artifact: Artifact, type: Type_ID, type_spelling, field: string, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	base, base_ok := unwrap_distinct(artifact, type)
	if !base_ok || base == 0 {return {}, 0, .Dangling_Reference}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return {}, 0, info_error}
	if info.kind != .Enum {return {}, 0, .Invalid_Type}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return {}, 0, data_error}
	member := find_field(data, info.members, field, false)
	if member != 0 {
		answer := Operand{type = type}
		for row in data.enum_values {
			if row.owner == base && row.symbol == member {answer.constant = row.value; break}
		}
		return answer, drained(&state)
	}
	message, message_ok := compose_message(&state, "Undeclared name '", field, "' for type '")
	if message_ok {message, message_ok = compose_message(&state, message, type_spelling, "'")}
	if !message_ok {return {}, 0, .Exhausted}
	notes, notes_ok := compose_offset_suggest_notes(&state, artifact, base, field, scratch, true)
	if !notes_ok {return {}, 0, .Exhausted}
	append_message(&state, diagnostic.Message{"SEM011", .Error, span, message, nil, notes, "Select a declared enum member."})
	return {}, drained(&state)
}

// Finds enum variants of a union that declare one implicit selector member.
// Only a unique match returns its typed constant; a tie or no match stays empty.
@(require_results)
implicit_union_enum_member :: proc(artifact: Artifact, type: Type_ID, field: string) -> (result: Operand, matches: int, error: Error) {
	base, base_ok := unwrap_distinct(artifact, type)
	if !base_ok || base == 0 {return {}, 0, .Invalid_Type}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return {}, 0, info_error}
	if info.kind != .Union {return {}, 0, .Invalid_Type}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return {}, 0, data_error}
	for variant in data.symbols {
		if variant.scope != info.members || variant.kind != .Variable || member_name(data, variant) != "" {continue}
		enum_id, enum_ok := unwrap_distinct(artifact, variant.type)
		if !enum_ok || enum_id == 0 {return {}, 0, .Invalid_Type}
		enum_info, enum_error := type_info(artifact, enum_id)
		if enum_error != .None {return {}, 0, enum_error}
		if enum_info.kind != .Enum {continue}
		member := find_field(data, enum_info.members, field, false)
		if member == 0 {continue}
		matches += 1
		result = Operand{type = variant.type}
		for row in data.enum_values {
			if row.owner == enum_id && row.symbol == member {result.constant = row.value; break}
		}
	}
	if matches != 1 {result = {}}
	return result, matches, .None
}

// Resolves an array base for swizzles with the same one-pointer
// dereference as struct selection. Anything else is not a swizzle.
@(private="package", require_results)
swizzle_target :: proc(artifact: Artifact, side: Side) -> (Type_Info, bool) {
	if side.type == 0 {
		return {}, false
	}
	canonical, canonical_error := type_identity(artifact, side.type)
	if canonical_error != .None {
		return {}, false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, false
	}
	if info.kind == .Pointer {
		element, element_error := type_identity(artifact, info.elem_a)
		if element_error != .None {
			return {}, false
		}
		pointed, pointed_error := type_info(artifact, element)
		if pointed_error != .None {
			return {}, false
		}
		if pointed.kind != .Array {
			return {}, false
		}
		return pointed, true
	}
	if info.kind != .Array {
		return {}, false
	}
	return info, true
}

// Checks swizzle letters against an array: `x`/`r` read element 0
// through `w`/`a` at element 3, each bounded by the array length.
// One letter answers the element type; more answer a fresh array of
// the letter count. Anything else reports the missing field with the
// whole selector quoted.
@(private="package", require_results)
check_swizzle_letters :: proc(artifact: Artifact, array: Type_Info, field: string, span: source.Span, base_spelling, base_domain: string, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = scratch
	if len(field) == 0 {
		emit_has_no_field(state, span, base_spelling, base_domain, field)
		return {}, drained(state)
	}
	for i in 0..<len(field) {
		index, index_ok := swizzle_index(field[i])
		if !index_ok || index >= array.count {
			emit_has_no_field(state, span, base_spelling, base_domain, field)
			return {}, drained(state)
		}
	}
	if len(field) == 1 {
		return Operand{type = array.elem_a}, drained(state)
	}
	swizzled, swizzled_error := artifact_array(artifact, array.elem_a, u64(len(field)))
	if swizzled_error != .None {
		return {}, state.diagnostics, swizzled_error
	}
	return Operand{type = swizzled}, drained(state)
}

// Maps one swizzle letter to its element index, case-sensitively.
@(private="package", require_results)
swizzle_index :: proc "contextless" (letter: u8) -> (u64, bool) {
	switch letter {
	case 'x', 'r':
		return 0, true
	case 'y', 'g':
		return 1, true
	case 'z', 'b':
		return 2, true
	case 'w', 'a':
		return 3, true
	}
	return 0, false
}

// Indexes an array, slice, string, pointer to array, or map. Constant
// indices convert toward `int` and check negativity always and bounds
// against known array lengths; strings and slices defer bounds to the
// runtime the way the reference does. Map keys convert toward the key
// type when untyped and must equal it when typed. The spellings are
// driver-rendered source texts: the index expression, the base
// expression, the base type, and the map key type. Findings locate
// at the index expression except base-target failures, which locate
// at the base expression; the whole span anchors callers only.
// Bounds checking (negativity and array limits) answers the
// enclosing `#bounds_check` policy, which the driver resolves
// through nested wrappers; every other finding reports regardless.
@(require_results)
check_index :: proc(artifact: Artifact, base, index: Operand, span, index_span, base_span: source.Span, index_spelling, base_spelling, base_type_spelling, key_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, check_bounds := true, index_is_nil := false, index_is_type := false) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	base_side, base_error := classify(artifact, base, description)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	index_side: Side
	if index_is_nil && !index_is_type {
		index_side = Side{class = .Untyped_Nil}
	} else if !index_is_type {
		index_error: Error
		index_side, index_error = classify(artifact, index, description)
		if index_error != .None {
			return {}, state.diagnostics, index_error
		}
	}
	indexed, target_error := index_target(artifact, base_side)
	if target_error != .None {
		return {}, state.diagnostics, target_error
	}
	base_domain := assert_base_domain(artifact, base_side, type_spelling_or(base_type_spelling, artifact, base_side.type, description), description, scratch)
	if matrix_ok := assert_is_matrix(artifact, base_side.type); matrix_ok {
		return check_matrix_row(artifact, base_side, index_side, index_span, index_spelling, base_span, base_spelling, base_domain, description, scratch, check_bounds, &state, index_is_type)
	}
	if indexed.kind == .Invalid {
		emit_cannot_index(&state, base_span, base_spelling, base_domain)
		return {}, drained(&state)
	}
	if index_is_type {
		emit_compound_type_value(&state, index_span, index_spelling)
		return Operand{type = indexed.elem}, drained(&state)
	}
	if indexed.kind == .Map {
		return check_map_index(artifact, indexed, index_side, index_span, index_spelling, key_spelling, description, scratch, &state)
	}
	constant_array := false
	if base.constant != 0 {
		info, info_error := constant_info(artifact, base.constant)
		if info_error != .None { return {}, state.diagnostics, info_error }
		constant_array = info.kind == .Array
	}
	if !check_index_value(artifact, indexed, index_side, index_span, index_spelling, description, scratch, check_bounds || constant_array, &state) {
		// Bounds and conversion failures keep the element type:
		// the element stays known even when the index does not.
		return Operand{type = indexed.elem}, drained(&state)
	}
	if base.constant != 0 {
		constant, constant_error := constant_info(artifact, base.constant)
		if constant_error != .None { return {}, state.diagnostics, constant_error }
		if constant.kind == .Array {
			if index.constant == 0 {
				message, ok := compose_message(&state, "Cannot index a constant '", base_spelling, "' with a variable index")
				if !ok { return {}, state.diagnostics, .Exhausted }
				notes, note_ok := own_note("\tSuggestion: store the constant into a variable or index it with a constant index", scratch)
				if !note_ok { return {}, state.diagnostics, .Exhausted }
				append_message(&state, diagnostic.Message{"SEM012", .Error, base_span, message, nil, notes, "Use a constant index."})
				return Operand{type = indexed.elem}, drained(&state)
			}
			if !index_side.has_text { return Operand{type = indexed.elem}, drained(&state) }
			position, position_error := const_to_integer(index_side.text, false, 64, description, scratch)
			if position_error != .None { return Operand{type = indexed.elem}, drained(&state) }
			value, found, element_error := array_constant_element(artifact, base.constant, position)
			if element_error != .None { return {}, state.diagnostics, element_error }
			if !found {
				digits: [24]u8
				index_text := render_u64(position, digits[:])
				message, ok := compose_offset_message(&state, "Cannot index a constant '", base_spelling, "' with index ", index_text, "")
				if !ok { return {}, state.diagnostics, .Exhausted }
				notes, note_ok := own_note("\tSuggestion: store the constant into a variable in order to index it with a variable index", scratch)
				if !note_ok { return {}, state.diagnostics, .Exhausted }
				append_message(&state, diagnostic.Message{"SEM012", .Error, base_span, message, nil, notes, "Use an explicitly initialized index."})
				return Operand{type = indexed.elem}, drained(&state)
			}
			info, info_error := constant_info(artifact, value)
			if info_error != .None { return {}, state.diagnostics, info_error }
			return Operand{type = indexed.elem, constant = value, known_nil = info.kind == .Nil}, drained(&state)
		}
	}
	return Operand{type = indexed.elem}, drained(&state)
}

// Whether one type is a matrix through one transparent alias.
@(private="package", require_results)
assert_is_matrix :: proc(artifact: Artifact, id: Type_ID) -> bool {
	_, _, _, ok := matrix_shape(artifact, id)
	return ok
}

// Diagnostic domain for assertion and index bases: matrices and
// pointer chains render structurally through nominals (`^^U`,
// `matrix[2, 2]f32`) where the flat fallback would print the
// operand-type shape. Anything else keeps the caller's spelling.
@(private="package", require_results)
assert_base_domain :: proc(artifact: Artifact, side: Side, spelling: string, description: target.Description, scratch: mem.Allocator) -> string {
	if side.type == 0 {
		return spelling
	}
	canonical, canonical_error := type_identity(artifact, side.type)
	if canonical_error != .None || canonical == 0 {
		return spelling
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return spelling
	}
	if info.kind != .Matrix && info.kind != .Pointer && info.kind != .Multi_Pointer {
		return spelling
	}
	if rendered, rendered_ok := assert_nominal_chain(artifact, side.type, description, scratch); rendered_ok {
		return rendered
	}
	return spelling
}

// Renders one pointer/matrix chain with nominal leaves: pointer
// layers spell `^`/`[^]` around the leaf, which renders
// nominally where one exists and structurally otherwise.
@(private="package", require_results)
assert_nominal_chain :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	heads: [8]string
	depth := 0
	current := id
	for _ in 0..=8 {
		canonical, canonical_error := type_identity(artifact, current)
		if canonical_error != .None || canonical == 0 {
			return "", false
		}
		if named, named_ok := render_member_nominal(artifact, canonical, scratch); named_ok && len(named) > 0 {
			return assert_chain_prefix(heads[:depth], named, scratch)
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return "", false
		}
		if info.kind == .Pointer {
			if depth >= len(heads) {
				return "", false
			}
			heads[depth] = "^"
			depth += 1
			current = info.elem_a
			continue
		}
		if info.kind == .Multi_Pointer {
			if depth >= len(heads) {
				return "", false
			}
			heads[depth] = "[^]"
			depth += 1
			current = info.elem_a
			continue
		}
		if info.kind == .Alias {
			current = info.elem_a
			continue
		}
		if rendered, rendered_ok := render_member_type(artifact, canonical, description, scratch); rendered_ok {
			return assert_chain_prefix(heads[:depth], rendered, scratch)
		}
		return "", false
	}
	return "", false
}

@(private="package", require_results)
assert_chain_prefix :: proc(heads: []string, leaf: string, scratch: mem.Allocator) -> (string, bool) {
	need := len(leaf)
	for head in heads {
		need += len(head)
	}
	out := make([]u8, need, scratch)
	if out == nil && need > 0 {
		return "", false
	}
	at := 0
	for head in heads {
		copy(out[at:], head)
		at += len(head)
	}
	copy(out[at:], leaf)
	return string(out[:]), true
}

// Indexes one matrix row with a single index: the row converts
// like an array index against the row count, answering a fresh
// array of one row (`[cols]elem`). Findings locate at the index
// expression, matching array bounds shapes.
@(require_results)
check_matrix_row :: proc(artifact: Artifact, base_side: Side, index_side: Side, index_span: source.Span, index_spelling: string, base_span: source.Span, base_spelling, base_domain: string, description: target.Description, scratch: mem.Allocator, check_bounds: bool, state: ^name_check_state, index_is_type: bool) -> (result: Operand, diagnostics: int, error: Error) {
	rows, cols, elem, ok := matrix_shape(artifact, base_side.type)
	if !ok {
		emit_cannot_index(state, base_span, base_spelling, base_domain)
		return {}, drained(state)
	}
	row_target := Index_Target{kind = .Array, elem = elem, length = rows, has_length = true}
	row, row_error := artifact_array(artifact, elem, cols)
	if row_error != .None || row == 0 {
		return {}, state.diagnostics, row_error
	}
	if index_is_type {
		emit_compound_type_value(state, index_span, index_spelling)
		return Operand{type = row}, drained(state)
	}
	if !check_index_value(artifact, row_target, index_side, index_span, index_spelling, description, scratch, check_bounds, state) {
		// Bounds failures keep the row type for the same reason
		// scalar indices keep their element type.
		return Operand{type = row}, drained(state)
	}
	return Operand{type = row}, drained(state)
}

// Reports a type used as the base of matrix indexing.
@(require_results)
check_matrix_type_base :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "'", spelling, "' is not an expression but a type")
	if !ok { return state.diagnostics, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use a matrix value instead of a type."})
	return drained(&state)
}

// Reports untyped nil used as the base of matrix indexing.
@(require_results)
check_matrix_nil_base :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_index_target(&state, "Cannot use matrix indexing on '", spelling, "untyped nil")
	if !ok { return state.diagnostics, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use a matrix value instead of nil."})
	return drained(&state)
}

// Reports a scalar constant used as the base of matrix indexing.
@(require_results)
check_matrix_constant_base :: proc(artifact: Artifact, base: Operand, spelling: string, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, err := classify(artifact, base, description)
	if err != .None { return state.diagnostics, err }
	domain := assign_source_name(artifact, side, description, scratch)
	message, ok := compose_index_target(&state, "Cannot use matrix indexing on constant '", spelling, domain)
	if !ok { return state.diagnostics, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use a matrix value instead of a scalar constant."})
	return drained(&state)
}

// Resolves matrix shape through distinct types and at most one pointer.
@(private="package", require_results)
matrix_cell_shape :: proc(artifact: Artifact, id: Type_ID) -> (rows, cols: u64, elem: Type_ID, through_pointer: bool, error: Error) {
	current, err := type_identity(artifact, id)
	if err != .None || current == 0 { return 0, 0, 0, false, err }
	through := false
	for _ in 0..=16 {
		info, info_error := type_info(artifact, current)
		if info_error != .None { return 0, 0, 0, through, info_error }
		if info.kind == .Alias || info.kind == .Distinct {
			current = info.elem_a
			continue
		}
		if info.kind == .Pointer && !through {
			through = true
			current = info.elem_a
			continue
		}
		if info.kind == .Matrix { return info.rows, info.cols, info.elem_a, through, .None }
		return 0, 0, 0, through, .None
	}
	return 0, 0, 0, through, .None
}

// Resolves a matrix cell's element type and whether indexing crosses a pointer.
@(require_results)
matrix_index_base_type :: proc(artifact: Artifact, id: Type_ID) -> (elem: Type_ID, through_pointer: bool, error: Error) {
	_, _, elem, through_pointer, error = matrix_cell_shape(artifact, id)
	return
}

// Indexes one matrix cell with row and column indices: each bound
// converts like an array index against its own dimension, with
// negativity and out-of-bounds findings at its own span. Clean
// cells answer the element type.
@(require_results)
check_matrix_index :: proc(artifact: Artifact, base, row, col: Operand, span, row_span, col_span, base_span: source.Span, row_spelling, col_spelling, base_spelling, base_type_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, check_bounds := true, row_is_nil := false, col_is_nil := false, row_is_type := false, col_is_type := false) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	base_side, base_error := classify(artifact, base, description)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	rows, cols: u64
	elem: Type_ID
	if base_side.type != 0 {
		shape_error: Error
		rows, cols, elem, _, shape_error = matrix_cell_shape(artifact, base_side.type)
		if shape_error != .None { return {}, state.diagnostics, shape_error }
	}
	if elem == 0 {
		base_domain := type_spelling_or(base_type_spelling, artifact, base_side.type, description)
		message, message_ok := compose_index_target(&state, "Cannot use matrix indexing on '", base_spelling, base_domain)
		if !message_ok { return {}, state.diagnostics, .Exhausted }
		append_message(&state, diagnostic.Message{"SEM012", .Error, base_span, message, nil, nil, "Use a matrix for matrix indexing."})
		return {}, drained(&state)
	}
	row_side: Side
	if row_is_nil && !row_is_type {
		row_side = Side{class = .Untyped_Nil}
	} else if !row_is_type {
		row_error: Error
		row_side, row_error = classify(artifact, row, description)
		if row_error != .None { return {}, state.diagnostics, row_error }
	}
	col_side: Side
	if col_is_nil && !col_is_type {
		col_side = Side{class = .Untyped_Nil}
	} else if !col_is_type {
		col_error: Error
		col_side, col_error = classify(artifact, col, description)
		if col_error != .None { return {}, state.diagnostics, col_error }
	}
	row_target := Index_Target{kind = .Array, elem = elem, length = rows, has_length = true}
	if row_is_type {
		emit_compound_type_value(&state, row_span, row_spelling)
	} else {
		_ = check_index_value(artifact, row_target, row_side, row_span, row_spelling, description, scratch, check_bounds, &state)
	}
	col_target := Index_Target{kind = .Array, elem = elem, length = cols, has_length = true}
	if col_is_type {
		emit_compound_type_value(&state, col_span, col_spelling)
	} else {
		_ = check_index_value(artifact, col_target, col_side, col_span, col_spelling, description, scratch, check_bounds, &state)
	}
	return Operand{type = elem}, drained(&state)
}

// Slices an array, slice, string, or pointer to array between optional
// bounds. Present bounds convert like indices with inclusive upper
// limits against known array lengths; missing bounds default outward.
// Each failing bound reports independently, and constant bounds check
// order only when both convert. Slicing an array or a pointer to one
// answers a fresh slice of the element type, slicing a slice or string
// keeps the base type, and constant strings fold bytes in range. The
// spellings render the base expression and its type. Bound findings
// locate at their bound and order findings at the closing bracket;
// base-target failures locate at the base expression. Bounds checking
// (limits and bound order) answers the enclosing `#bounds_check`
// policy, which the driver resolves through nested wrappers; every
// other finding reports regardless.
// Answers the slice result type for findings after bound
// failures: arrays slice their element while slices and strings
// keep the base type. Anything else answers none, keeping the
// unchecked shape for unrepresentable bases.
@(private="package", require_results)
slice_failed_type :: proc(artifact: Artifact, indexed: Index_Target, base: Type_ID) -> (Type_ID, Error) {
	#partial switch indexed.kind {
	case .Array:
		sliced, sliced_error := artifact_slice(artifact, indexed.elem)
		if sliced_error != .None || sliced == 0 {
			return 0, sliced_error
		}
		return sliced, .None
	case .Slice, .String:
		return base, .None
	}
	return 0, .None
}

@(require_results)
check_slice :: proc(artifact: Artifact, base: Operand, low, high: Maybe(Operand), span, low_span, high_span, base_span: source.Span, low_spelling, high_spelling, base_spelling, base_type_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, check_bounds := true, low_is_nil := false, high_is_nil := false, low_is_type := false, high_is_type := false) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	base_side, base_error := classify(artifact, base, description)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	indexed, indexed_error := index_target(artifact, base_side)
	if indexed_error != .None {
		return {}, state.diagnostics, indexed_error
	}
	base_domain := type_spelling_or(base_type_spelling, artifact, base_side.type, description)
	if indexed.kind == .Invalid || indexed.kind == .Map {
		if _, _, _, mok := matrix_shape(artifact, base_side.type); mok {
			if rendered, rendered_ok := render_member_type(artifact, base_side.type, description, scratch); rendered_ok {
				base_domain = rendered
			}
		}
		emit_cannot_slice(&state, base_span, base_spelling, base_domain)
		return {}, drained(&state)
	}
	low_text, low_ok := check_slice_bound(artifact, indexed, low, low_span, low_spelling, description, scratch, check_bounds, &state, low_is_nil, low_is_type)
	high_text, high_ok := check_slice_bound(artifact, indexed, high, high_span, high_spelling, description, scratch, check_bounds, &state, high_is_nil, high_is_type)
	if !low_ok || !high_ok {
		failed_type, failed_error := slice_failed_type(artifact, indexed, base_side.type)
		if failed_error != .None {
			return {}, state.diagnostics, failed_error
		}
		return Operand{type = failed_type}, drained(&state)
	}
	if check_bounds && low_text != "" && high_text != "" {
		order, order_error := const_cmp(low_text, high_text, scratch)
		if order_error != .None {
			return {}, state.diagnostics, order_error
		}
		if order > 0 {
			// Slice spans run past the closing bracket, so one
			// before the end points the order finding there.
			bracket := span.end - 1
			close := source.Span{file = span.file, start = bracket, end = bracket}
			emit_bad_slice_order(&state, close, low_text, high_text)
			failed_type, failed_error := slice_failed_type(artifact, indexed, base_side.type)
			if failed_error != .None {
				return {}, state.diagnostics, failed_error
			}
			return Operand{type = failed_type}, drained(&state)
		}
	}
	switch indexed.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return {}, state.diagnostics, .Invalid_Kind
	case .Array:
		sliced, sliced_error := artifact_slice(artifact, indexed.elem)
		if sliced_error != .None {
			return {}, state.diagnostics, sliced_error
		}
		return Operand{type = sliced}, drained(&state)
	case .Slice, .String:
		if base_side.has_text && low_text != "" && high_text != "" {
			if folded, folded_ok := fold_string_slice(artifact, base_side, low_text, high_text, description, scratch); folded_ok {
				return folded, drained(&state)
			}
		}
		return Operand{type = base_side.type}, drained(&state)
	case .Invalid, .Map, .Pointer, .Multi_Pointer, .Integer, .Float, .Boolean, .Enum, .Bit_Set, .Struct, .Union, .Proc, .Void, .Alias, .Distinct, .Poly, .Any, .CString, .Typeid, .Raw_Pointer:
		emit_cannot_slice(&state, span, base_spelling, base_domain)
		return {}, drained(&state)
	case .Matrix:
		if rendered, rendered_ok := render_member_type(artifact, base_side.type, description, scratch); rendered_ok {
			base_domain = rendered
		}
		emit_cannot_slice(&state, base_span, base_spelling, base_domain)
		return {}, drained(&state)
	}
	return {}, drained(&state)
}

// Checks one optional slice bound: absent bounds default outward,
// present bounds convert like indices with inclusive limits against
// known array lengths. Returns the canonical text of constant bounds
// and "" for runtime bounds.
@(private="package", require_results)
check_slice_bound :: proc(artifact: Artifact, indexed: Index_Target, bound: Maybe(Operand), span: source.Span, bound_spelling: string, description: target.Description, scratch: mem.Allocator, check_bounds: bool, state: ^name_check_state, bound_is_nil, bound_is_type: bool) -> (string, bool) {
	if bound_is_type {
		emit_compound_type_value(state, span, bound_spelling)
		return "0", true
	}
	if bound_is_nil {
		return check_bound_value(Side{class = .Untyped_Nil}, span, bound_spelling, description, scratch, check_bounds, state)
	}
	operand, present := bound.?
	if !present {
		return "", true
	}
	side, side_error := classify(artifact, operand, description)
	if side_error != .None {
		return "", false
	}
	spelling := bound_spelling
	if spelling == "" {
		spelling = side.text
	}
	text, bound_ok := check_bound_value(side, span, spelling, description, scratch, check_bounds, state)
	if !bound_ok || text == "" {
		return "", bound_ok
	}
	if indexed.has_length && check_bounds {
		digits: [32]u8
		length_text := render_u64(indexed.length, digits[:])
		order, order_error := const_cmp(text, length_text, scratch)
		if order_error != .None {
			return "", false
		}
		if order > 0 {
			emit_out_of_bounds(state, span, text, length_text, true, text)
			return "", false
		}
	}
	return text, true
}

// Folds a constant string slice within range; out-of-range bounds stay
// for the runtime trap the reference performs.
@(private="package", require_results)
fold_string_slice :: proc(artifact: Artifact, base: Side, low_text, high_text: string, description: target.Description, scratch: mem.Allocator) -> (Operand, bool) {
	low, low_error := const_to_integer(low_text, true, 64, description, scratch)
	if low_error != .None {
		return {}, false
	}
	high, high_error := const_to_integer(high_text, true, 64, description, scratch)
	if high_error != .None {
		return {}, false
	}
	if low > high || high > u64(len(base.text)) {
		return {}, false
	}
	recorded, recorded_error := artifact_constant_string(artifact, base.type, base.text[low:high])
	if recorded_error != .None {
		return {}, false
	}
	return Operand{type = base.type, constant = recorded}, true
}

// Selectable struct behind one optional pointer dereference. Anything
// else, including a pointer to a pointer, is not selectable.
@(private="package", require_results)
select_target :: proc(artifact: Artifact, side: Side) -> (Type_Info, bool) {
	if side.type == 0 {
		return {}, false
	}
	canonical, canonical_error := type_identity(artifact, side.type)
	if canonical_error != .None {
		return {}, false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, false
	}
	if info.kind == .Pointer {
		element, element_error := type_identity(artifact, info.elem_a)
		if element_error != .None {
			return {}, false
		}
		pointed, pointed_error := type_info(artifact, element)
		if pointed_error != .None {
			return {}, false
		}
		if pointed.kind != .Struct {
			return {}, false
		}
		return pointed, true
	}
	if info.kind != .Struct {
		return {}, false
	}
	return info, true
}

// First field with the name in a member scope, promoting through
// `using` edges in order when no direct member matches. Edges point
// to earlier scopes, so the recursion always terminates. External
// selection skips private members the way scope lookup does.
@(private="package", require_results)
find_field :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID, name: string, external: bool) -> Symbol_ID {
	if scope == 0 {
		return 0
	}
	if direct := scope_member(data, scope, name, external); direct != 0 {
		return direct
	}
	for edge in data.usings {
		if edge.scope != scope {
			continue
		}
		if promoted := find_field(data, edge.target, name, external); promoted != 0 {
			return promoted
		}
	}
	return 0
}

// Indexable base behind one optional pointer-to-array dereference:
// arrays carry their length, slices and strings do not, and maps
// check keys separately. Distinct array bindings unwrap to
// their base; anything else invalid stays invalid.
Index_Target :: struct {
	kind:   Type_Kind,
	elem:   Type_ID,
	key:    Type_ID,
	length: u64,
	has_length: bool,
}

@(private="package", require_results)
index_target :: proc(artifact: Artifact, side: Side) -> (Index_Target, Error) {
	if side.type == 0 {
		if side.class == .Untyped_String && side.has_text {
			eight, eight_error := artifact_integer(artifact, false, 8)
			if eight_error != .None {
				return {}, eight_error
			}
			return Index_Target{kind = .String, elem = eight}, .None
		}
		return Index_Target{kind = .Invalid}, .None
	}
	canonical, canonical_error := type_identity(artifact, side.type)
	if canonical_error != .None {
		return {}, canonical_error
	}
	// Distinct arrays use their underlying shape for indexing.
	unwrapped := canonical
	for {
		held, held_error := type_info(artifact, unwrapped)
		if held_error != .None { return {}, held_error }
		if held.kind != .Distinct { break }
		unwrapped, held_error = type_identity(artifact, held.elem_a)
		if held_error != .None { return {}, held_error }
	}
	resolved := canonical
	unwrapped_info, unwrapped_error := type_info(artifact, unwrapped)
	if unwrapped_error != .None { return {}, unwrapped_error }
	if unwrapped_info.kind == .Array { resolved = unwrapped }
	info, info_error := type_info(artifact, resolved)
	if info_error != .None {
		return {}, info_error
	}
	if info.kind == .Pointer {
		element, element_error := type_identity(artifact, info.elem_a)
		if element_error != .None {
			return {}, element_error
		}
		pointed, pointed_error := type_info(artifact, element)
		if pointed_error != .None {
			return {}, pointed_error
		}
		if pointed.kind != .Array {
			return Index_Target{kind = .Invalid}, .None
		}
		return Index_Target{kind = .Array, elem = pointed.elem_a, length = pointed.count, has_length = true}, .None
	}
	#partial switch info.kind {
	case .Array:
		return Index_Target{kind = .Array, elem = info.elem_a, length = info.count, has_length = true}, .None
	case .Slice:
		return Index_Target{kind = .Slice, elem = info.elem_a}, .None
	case .Multi_Pointer:
		return Index_Target{kind = .Slice, elem = info.elem_a}, .None
	case .String:
		eight, eight_error := artifact_integer(artifact, false, 8)
		if eight_error != .None {
			return {}, eight_error
		}
		return Index_Target{kind = .String, elem = eight}, .None
	case .Map:
		return Index_Target{kind = .Map, elem = info.elem_b, key = info.elem_a}, .None
	}
	return Index_Target{kind = .Invalid}, .None
}

// Converts an index toward pointer-sized `int` and checks it against a
// known length. Untyped floats truncate, every other non-integer fails
// as non-integer, and huge untyped values fail conversion. Non-constant
// indices check without bounds. Negativity and limit findings answer
// the caller's bounds policy; conversion findings report regardless.
@(private="package", require_results)
check_index_value :: proc(artifact: Artifact, indexed: Index_Target, side: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, check_bounds: bool, state: ^name_check_state) -> bool {
	text, bound_ok := check_bound_value(side, span, spelling, description, scratch, check_bounds, state)
	if !bound_ok || text == "" {
		return bound_ok
	}
	if !check_bounds {
		return true
	}
	return check_index_bounds(text, spelling, indexed, state, span, scratch)
}

// Converts one bound toward pointer-sized `int` with negativity
// rejected up front. Returns the canonical text of constant bounds
// and "" for runtime bounds; limits apply at the call site.
// Conversion findings report regardless of the caller's bounds
// policy; only negativity answers it.
@(private="package", require_results)
check_bound_value :: proc(side: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, check_bounds: bool, state: ^name_check_state) -> (string, bool) {
	if side.class == .Untyped_Bool || side.boolean_result {
		message, message_ok := compose_convert(state, spelling, "int", "untyped bool")
		if !message_ok { state.exhausted = true; return "", false }
		if side.has_text && side.text == "false" {
			message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")
			if !message_ok { state.exhausted = true; return "", false }
		}
		append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an integer index."})
		return "", false
	}
	switch side.class {
	case .Untyped_Int:
		if !side.has_text {
			return "", true
		}
		_, value_error := const_to_integer(side.text, true, 0, description, scratch)
		if value_error == .Overflow {
			emit_bound_numeric(state, span, spelling, side.text, scratch)
			return "", false
		}
		if value_error != .None {
			return "", false
		}
	case .Untyped_Float:
		if !side.has_text {
			return "", true
		}
		_, whole_error := const_to_integer(side.text, true, 0, description, scratch)
		if whole_error == .Overflow {
			emit_bound_numeric(state, span, spelling, side.text, scratch)
			return "", false
		}
		if whole_error == .Truncates {
			rendered := make([]u8, len(side.text) + 8, scratch)
			if rendered == nil {
				state.exhausted = true
				return "", false
			}
			shown, shown_error := const_render_truncation(side.text, rendered)
			if shown_error != .None {
				return "", false
			}
			emit_truncated_index(state, span, spelling, shown)
			return "", false
		}
		if whole_error != .None {
			return "", false
		}
		if state.text_used + 32 > len(state.text) {
			state.exhausted = true
			return "", false
		}
		canonical, canonical_error := const_whole_text(side.text, state.text[state.text_used:state.text_used + 32], scratch)
		if canonical_error != .None {
			emit_bound_numeric(state, span, spelling, side.text, scratch)
			return "", false
		}
		state.text_used += len(canonical)
		if len(canonical) > 0 && canonical[0] == '-' {
			if !check_bounds {
				return canonical, true
			}
			emit_negative_index(state, span, spelling, canonical)
			return "", false
		}
		return canonical, true
	case .Untyped_Nil:
		message, message_ok := compose_convert(state, spelling, "int", "untyped nil")
		if !message_ok { state.exhausted = true; return "", false }
		append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an integer index."})
		return "", false
	case .Untyped_Bool, .Untyped_String:
		if !side.has_text {
			return "", true
		}
		emit_bound_convert(state, span, spelling, side, domain_name(side))
		return "", false
	case .Integer:
		if !side.has_text {
			return "", true
		}
	case .Float, .Bool, .String, .Enum, .Bit_Set, .Other, .Invalid:
		emit_must_be_integer(state, span, spelling, domain_name(side))
		return "", false
	}
	if len(side.text) > 0 && side.text[0] == '-' {
		if !check_bounds {
			return side.text, true
		}
		emit_negative_index(state, span, spelling, side.text)
		return "", false
	}
	return side.text, true
}

// Negativity fails for every base; bounds fail only against known
// array lengths, since slices and strings trap at runtime.
@(private="package", require_results)
check_index_bounds :: proc(text, spelling: string, indexed: Index_Target, state: ^name_check_state, span: source.Span, scratch: mem.Allocator) -> bool {
	_ = scratch
	if indexed.has_length {
		digits: [32]u8
		length_text := render_u64(indexed.length, digits[:])
		order, order_error := const_cmp(text, length_text, scratch)
		if order_error != .None {
			return false
		}
		if order >= 0 {
			emit_out_of_bounds(state, span, spelling, length_text, false, text)
			return false
		}
	}
	return true
}

// Map keys convert toward the key type when untyped and must equal it
// when typed, following the reference's conversion-then-assign rule.
@(private="package", require_results)
check_map_index :: proc(artifact: Artifact, indexed: Index_Target, side: Side, span: source.Span, spelling, key_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	key, key_error := type_identity(artifact, indexed.key)
	if key_error != .None {
		return {}, state.diagnostics, key_error
	}
	info, info_error := type_info(artifact, key)
	if info_error != .None {
		return {}, state.diagnostics, info_error
	}
	rendered := type_spelling_or(key_spelling, artifact, key, description)
	if side.class == .Untyped_Nil {
		if goal_is_nilable(artifact, key) { return Operand{type = indexed.elem}, drained(state) }
		goal := assign_goal_spelling(artifact, key, key_spelling, description, scratch)
		message, message_ok := compose_convert(state, spelling, goal, "untyped nil")
		if !message_ok { state.exhausted = true; return {}, drained(state) }
		append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use a key of the map's key type."})
		return Operand{type = indexed.elem}, drained(state)
	}
	if side.type == 0 {
		#partial switch info.kind {
		case .Integer:
			return check_map_int_key(side, span, spelling, description, scratch, state, indexed)
		case .String:
			if side.class != .Untyped_String {
				emit_key_convert(state, span, spelling, side, rendered, domain_name(side))
				return Operand{type = indexed.elem}, drained(state)
			}
		case .Boolean:
			if side.class != .Untyped_Bool {
				emit_key_convert(state, span, spelling, side, rendered, domain_name(side))
				return Operand{type = indexed.elem}, drained(state)
			}
		case:
			emit_key_convert(state, span, spelling, side, rendered, domain_name(side))
			return Operand{type = indexed.elem}, drained(state)
		}
		return Operand{type = indexed.elem}, drained(state)
	}
	equal, equal_error := types_equal(artifact, side.type, key)
	if equal_error != .None {
		return {}, state.diagnostics, equal_error
	}
	if !equal {
		emit_map_key_mismatch(state, span, spelling, domain_name(side), rendered)
		return Operand{type = indexed.elem}, drained(state)
	}
	return Operand{type = indexed.elem}, drained(state)
}

// The `got` text for index diagnostics: the canonical side text when
// the side carries one, otherwise the use-site spelling.
@(private="package", require_results)
index_folded :: proc "contextless" (side: Side, spelling: string) -> string {
	if side.has_text {
		return side.text
	}
	return spelling
}

// The `got` text with string folds quoted: the reference renders
// string constants with their quotes (`got "a"`) while every other
// fold echoes verbatim. Writes the quotes into the diagnostic text
// buffer ahead of the composed message.
@(private="package", require_results)
quoted_index_folded :: proc(state: ^name_check_state, side: Side, spelling: string) -> (string, bool) {
	folded := index_folded(side, spelling)
	if side.class != .Untyped_String && side.class != .String {
		return folded, true
	}
	need := len(folded) + 2
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	state.text[at] = '"'
	copy(state.text[at + 1:], folded)
	state.text[at + 1 + len(folded)] = '"'
	state.text_used = at + need
	return string(state.text[at:at + need]), true
}

// Untyped map keys over integer keys: integers constrain to `int`
// range first, floats truncate, and the rest convert by name.
@(private="package", require_results)
check_map_int_key :: proc(side: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, indexed: Index_Target) -> (Operand, int, Error) {
	switch side.class {
	case .Untyped_Int:
		if !side.has_text {
			return Operand{type = indexed.elem}, drained(state)
		}
		_, value_error := const_to_integer(side.text, true, 0, description, scratch)
		if value_error == .Overflow {
			emit_bound_numeric(state, span, spelling, side.text, scratch)
			return {}, drained(state)
		}
		if value_error != .None {
			return {}, state.diagnostics, value_error
		}
		return Operand{type = indexed.elem}, drained(state)
	case .Untyped_Float:
		if !side.has_text {
			return Operand{type = indexed.elem}, drained(state)
		}
		rendered := make([]u8, len(side.text) + 8, scratch)
		if rendered == nil {
			state.exhausted = true
			return {}, drained(state)
		}
		shown, shown_error := const_render_truncation(side.text, rendered)
		if shown_error != .None {
			return {}, state.diagnostics, shown_error
		}
		emit_truncated_index(state, span, spelling, shown)
		return {}, drained(state)
	case .Untyped_Bool, .Untyped_String, .Untyped_Nil, .Integer, .Float, .Bool, .String, .Enum, .Bit_Set, .Other, .Invalid:
		emit_key_convert(state, span, spelling, side, "int", domain_name(side))
		return {}, drained(state)
	}
	return Operand{type = indexed.elem}, drained(state)
}

// SEM011 emitters: selection violations.
@(private="package")
emit_has_no_field :: proc(state: ^name_check_state, span: source.Span, base, domain, field: string, notes: []string = nil) {
	message, message_ok := compose_has_no_field(state, base, domain, field)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM011", .Error, span, message, nil, notes, "Select a declared field."})
}

// Reports one void call used as a selection base: a call with no
// results carries no fields to select.
@(require_results)
check_select_void_base :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Cannot use a selector expression on 0-value expression", "", "")
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM011", .Error, span, message, nil, nil, "Select from a call that returns a value."})
	return drained(&state)
}

// Reports one field selection on a multi-result call, spelling the
// joined result types since tuples carry no fields.
@(require_results)
check_select_call_field :: proc(artifact: Artifact, span: source.Span, spelling: string, results: []Type_ID, field: string, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	joined, join_ok := join_result_spellings(artifact, results, scratch)
	if !join_ok {
		return 0, .Exhausted
	}
	message, message_ok := compose_has_no_field(&state, spelling, joined, field)
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM011", .Error, span, message, nil, nil, "Bind each result to its own name."})
	return drained(&state)
}

// Joins one result type list with commas for multi-result messages,
// rendering each element in reference source spelling.
@(private="package", require_results)
join_result_spellings :: proc(artifact: Artifact, results: []Type_ID, scratch: mem.Allocator) -> (joined: string, ok: bool) {
	total := 0
	spellings := make([]string, len(results), scratch)
	if len(results) > 0 && spellings == nil {
		return "", false
	}
	for result, i in results {
		element, element_ok := proc_source_element(artifact, result)
		if !element_ok {
			return "", false
		}
		spellings[i] = element
		total += len(element)
		if i + 1 < len(results) {
			total += 2
		}
	}
	out := make([]u8, total, scratch)
	if total > 0 && out == nil {
		return "", false
	}
	at := 0
	for spelling, i in spellings {
		copy(out[at:], spelling)
		at += len(spelling)
		if i + 1 < len(spellings) {
			copy(out[at:], ", ")
			at += 2
		}
	}
	return string(out), true
}

@(private="package")
emit_not_declared_by :: proc(state: ^name_check_state, span: source.Span, field, base: string) {
	message, message_ok := compose_not_declared_by(state, field, base)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM011", .Error, span, message, nil, nil, "Select a declared member."})
}

@(private="package", require_results)
compose_not_declared_by :: proc(state: ^name_check_state, field, base: string) -> (string, bool) {
	before := "'"
	middle := "' is not declared by '"
	after := "'"
	need := len(before) + len(field) + len(middle) + len(base) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], field)
	at += len(field)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], base)
	at += len(base)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_has_no_type_field :: proc(state: ^name_check_state, span: source.Span, type_spelling, field: string) {
	message, message_ok := compose_has_no_type_field(state, type_spelling, field)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM011", .Error, span, message, nil, nil, "Select a declared field."})
}

// Unwraps one assertion base to its union: transparent aliases and
// any number of distinct bindings unwrap, then one pointer level
// dereferences. Anything else answers unhappy without findings;
// deeper pointers stay for the caller's domain error.
@(private="package", require_results)
assert_union_base :: proc(artifact: Artifact, id: Type_ID) -> (union_type: Type_ID, ok: bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return 0, false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return 0, false
		}
		if info.kind == .Pointer {
			if info.elem_a == 0 {
				return 0, false
			}
			elem_canonical, elem_error := type_identity(artifact, info.elem_a)
			if elem_error != .None || elem_canonical == 0 {
				return 0, false
			}
			elem_info, elem_info_error := type_info(artifact, elem_canonical)
			if elem_info_error != .None {
				return 0, false
			}
			if elem_info.kind == .Pointer {
				return 0, false
			}
			current = elem_canonical
			continue
		}
		if info.kind == .Distinct || info.kind == .Alias {
			if info.elem_a == 0 {
				return 0, false
			}
			current = info.elem_a
			continue
		}
		if info.kind == .Union {
			return current, true
		}
		return 0, false
	}
	return 0, false
}

// Whether one type is `any` through transparent aliases.
@(private="package", require_results)
assert_any_base :: proc(artifact: Artifact, id: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return false
		}
		if info.kind == .Any {
			return true
		}
		if info.kind != .Distinct && info.kind != .Alias {
			return false
		}
		if info.elem_a == 0 {
			return false
		}
		current = info.elem_a
	}
	return false
}

// Checks one `v.(T)` typed assertion: constant bases report the
// constant shape, then the base must be a union (answering the
// asserted type when some variant equals it) or `any` (answering
// it outright). Anything else reports the caller's domain shape
// at the base span. Findings report `SEM036`.
@(require_results)
check_assert_typed :: proc(artifact: Artifact, base: Operand, base_spelling: string, asserted: Type_ID, asserted_spelling: string, base_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if base.constant != 0 {
		emit_assert_constant(&state, base_span, base_spelling)
		return {}, drained(&state)
	}
	base_side, base_error := classify(artifact, base, description)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	if union_type, union_ok := assert_union_base(artifact, base.type); union_ok {
		variants: [32]Type_ID
		variant_count, variant_error := union_variant_types(artifact, union_type, variants[:])
		if variant_error != .None {
			if variant_error == .Too_Large {
				return {}, state.diagnostics, .None
			}
			return {}, state.diagnostics, variant_error
		}
		for i in 0..<variant_count {
			if variants[i] == 0 {
				continue
			}
			equal, equal_error := types_equal(artifact, variants[i], asserted)
			if equal_error != .None {
				return {}, state.diagnostics, equal_error
			}
			if equal {
				return Operand{type = asserted}, drained(&state)
			}
		}
		emit_assert_variant(&state, base_span, base_spelling, asserted_spelling)
		return {}, drained(&state)
	}
	if assert_any_base(artifact, base.type) {
		return Operand{type = asserted}, drained(&state)
	}
	emit_assert_domain(&state, base_span, assert_base_domain(artifact, base_side, assign_source_name(artifact, base_side, description, scratch), description, scratch))
	return {}, drained(&state)
}

// Checks one `v.?` inferred assertion: the base must be a union
// with exactly one variant, answering that variant. Anything else
// reports the inferred domain shapes at the base span. Findings
// report `SEM036`.
@(require_results)
check_assert_inferred :: proc(artifact: Artifact, base: Operand, base_spelling: string, base_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if base.constant != 0 {
		emit_assert_constant(&state, base_span, base_spelling)
		return {}, drained(&state)
	}
	base_side, base_error := classify(artifact, base, description)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	if union_type, union_ok := assert_union_base(artifact, base.type); union_ok {
		variants: [32]Type_ID
		variant_count, variant_error := union_variant_types(artifact, union_type, variants[:])
		if variant_error != .None {
			if variant_error == .Too_Large {
				return {}, state.diagnostics, .None
			}
			return {}, state.diagnostics, variant_error
		}
		if variant_count == 1 && variants[0] != 0 {
			return Operand{type = variants[0]}, drained(&state)
		}
		count_digits: [24]u8
		count_text := render_u64(u64(variant_count), count_digits[:])
		if len(count_text) == 0 {
			return {}, state.diagnostics, .Invalid_Value
		}
		emit_assert_count(&state, base_span, count_text)
		return {}, drained(&state)
	}
	emit_assert_inferred_domain(&state, base_span, assert_base_domain(artifact, base_side, assign_source_name(artifact, base_side, description, scratch), description, scratch))
	return {}, drained(&state)
}

// Reports one assertion over a missing type argument at the base
// span, naming the invalid goal. Findings report `SEM036`.
@(require_results)
check_assert_invalid :: proc(base_spelling: string, base_span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_assert_variant(&state, base_span, base_spelling, "invalid type")
	return drained(&state)
}

// Reports one assertion over a type name rather than a value at
// the base span. Findings report `SEM036`.
@(require_results)
check_assert_not_expression :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'", spelling, "' is not an expression but a type")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Assert on a union or 'any' value."})
	return drained(&state)
}

// Reports one `nil` assertion base naming the written spelling at
// the base span. Findings report `SEM036`.
@(require_results)
check_assert_nil :: proc(base_spelling: string, base_span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "A type assertion cannot be applied to an untyped expression: '", base_spelling, "'")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM036", .Error, base_span, message, nil, nil, "Assert on a union or 'any' value."})
	return drained(&state)
}

@(private="package")
emit_assert_constant :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "A type assertion cannot be applied to a constant expression: '", spelling, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Assert on a union or 'any' value."})
}

@(private="package")
emit_assert_domain :: proc(state: ^name_check_state, span: source.Span, domain: string) {
	message, message_ok := compose_message(state, "Type assertions can only operate on unions and 'any', got ", domain, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Assert on a union or 'any' value."})
}

@(private="package")
emit_assert_inferred_domain :: proc(state: ^name_check_state, span: source.Span, domain: string) {
	message, message_ok := compose_message(state, "Type assertions with .? can only operate on unions, got ", domain, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Assert on a single-variant union value."})
}

@(private="package")
emit_assert_count :: proc(state: ^name_check_state, span: source.Span, count: string) {
	message, message_ok := compose_message(state, "Type assertions with .? can only operate on unions with 1 variant, got ", count, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Name the intended variant explicitly."})
}

@(private="package")
emit_assert_variant :: proc(state: ^name_check_state, span: source.Span, base_spelling, asserted_spelling: string) {
	message, message_ok := compose_assert_variant(state, base_spelling, asserted_spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM036", .Error, span, message, nil, nil, "Assert to a variant of the union."})
}

@(private="package", require_results)
compose_assert_variant :: proc(state: ^name_check_state, base_spelling, asserted_spelling: string) -> (string, bool) {
	before := "Cannot type assert '"
	middle := "' to '"
	after := "' as it is not a variant of that union"
	need := len(before) + len(base_spelling) + len(middle) + len(asserted_spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], base_spelling)
	at += len(base_spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], asserted_spelling)
	at += len(asserted_spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_has_no_type_field :: proc(state: ^name_check_state, type_spelling, field: string) -> (string, bool) {
	before := "Type '"
	middle := "' has no field '"
	after := "'"
	need := len(before) + len(type_spelling) + len(middle) + len(field) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], type_spelling)
	at += len(type_spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], field)
	at += len(field)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_has_no_field :: proc(state: ^name_check_state, base, domain, field: string) -> (string, bool) {
	before := "'"
	middle := "' of type '"
	between := "' has no field '"
	after := "'"
	need := len(before) + len(base) + len(middle) + len(domain) + len(between) + len(field) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], base)
	at += len(base)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], domain)
	at += len(domain)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], field)
	at += len(field)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// SEM012 emitters: indexing violations.
@(private="package")
emit_cannot_index :: proc(state: ^name_check_state, span: source.Span, base, domain: string) {
	message, message_ok := compose_index_target(state, "Cannot index '", base, domain)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Index an array, slice, string, or map."})
}

@(private="package")
emit_map_key_mismatch :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in a map index")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Convert the key to the map key type explicitly."})
}

@(private="package")
emit_must_be_integer :: proc(state: ^name_check_state, span: source.Span, spelling, domain: string) {
	message, message_ok := compose_must_be_integer(state, spelling, domain)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an integer index."})
}

@(private="package", require_results)
compose_must_be_integer :: proc(state: ^name_check_state, spelling, domain: string) -> (string, bool) {
	before := "Index '"
	middle := "' must be an integer, got "
	need := len(before) + len(spelling) + len(middle) + len(domain)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], domain)
	at += len(domain)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_negative_index :: proc(state: ^name_check_state, span: source.Span, spelling, folded: string) {
	message, message_ok := compose_negative_index(state, spelling, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use a non-negative index."})
}

@(private="package", require_results)
compose_negative_index :: proc(state: ^name_check_state, spelling, folded: string) -> (string, bool) {
	before := "Index '"
	middle := "' cannot be a negative value, got "
	need := len(before) + len(spelling) + len(middle) + len(folded)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], folded)
	at += len(folded)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_out_of_bounds :: proc(state: ^name_check_state, span: source.Span, spelling, length: string, inclusive: bool, folded: string) {
	message, message_ok := compose_out_of_bounds(state, spelling, length, inclusive, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an index inside the bounds."})
}

@(private="package")
emit_cannot_slice :: proc(state: ^name_check_state, span: source.Span, base, domain: string) {
	message, message_ok := compose_index_target(state, "Cannot slice '", base, domain)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Slice an array, slice, or string."})
}

// Shared shape for base-target diagnostics: HEAD + base + "' of
// type '" + domain + "'".
@(private="package", require_results)
compose_index_target :: proc(state: ^name_check_state, head, base, domain: string) -> (string, bool) {
	before := head
	middle := "' of type '"
	after := "'"
	need := len(before) + len(base) + len(middle) + len(domain) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], base)
	at += len(base)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], domain)
	at += len(domain)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_bad_slice_order :: proc(state: ^name_check_state, span: source.Span, low, high: string) {
	message, message_ok := compose_slice_order(state, low, high)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Order the lower bound at or below the upper bound."})
}

@(private="package")
emit_truncated_index :: proc(state: ^name_check_state, span: source.Span, spelling, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, "int", shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an integer index."})
}

@(private="package")
emit_bound_numeric :: proc(state: ^name_check_state, span: source.Span, spelling, folded: string, scratch: mem.Allocator) {
	head, head_ok := compose_numeric_head(state, fold_or_spelling(folded, spelling), spelling, "int")
	digits: [32]u8
	bound, bound_ok := render_int_bound(true, 0, is_negative(fold_or_spelling(folded, spelling)), digits[:])
	note, note_ok := compose_numeric_bound_note(state, "int", bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, head, nil, notes, "Use an index inside the bounds."})
}

@(private="package")
emit_bound_convert :: proc(state: ^name_check_state, span: source.Span, spelling: string, side: Side, source: string) {
	folded, folded_ok := quoted_index_folded(state, side, spelling)
	if !folded_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_got_convert(state, spelling, "int", source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Use an integer index."})
}

@(private="package")
emit_key_convert :: proc(state: ^name_check_state, span: source.Span, spelling: string, side: Side, goal, source: string) {
	folded, folded_ok := quoted_index_folded(state, side, spelling)
	if !folded_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_got_convert(state, spelling, goal, source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM012", .Error, span, message, nil, nil, "Convert the key to the map key type explicitly."})
}

@(private="package", require_results)
compose_out_of_bounds :: proc(state: ^name_check_state, value, length: string, inclusive: bool, folded: string) -> (string, bool) {
	before := "Index '"
	middle := "' is out of bounds range 0..<"
	if inclusive {
		middle = "' is out of bounds range 0..="
	}
	tail := ", got "
	need := len(before) + len(value) + len(middle) + len(length) + len(tail) + len(folded)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], value)
	at += len(value)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], length)
	at += len(length)
	copy(state.text[at:], tail)
	at += len(tail)
	copy(state.text[at:], folded)
	at += len(folded)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_slice_order :: proc(state: ^name_check_state, low, high: string) -> (string, bool) {
	before := "Invalid slice indices: ["
	middle := " > "
	after := "]"
	need := len(before) + len(low) + len(middle) + len(high) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], low)
	at += len(low)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], high)
	at += len(high)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Diagnostic spelling of a map key type: builtins by name, anything
// else as the operand type.
@(private="package", require_results)
key_domain_name :: proc(artifact: Artifact, info: Type_Info, description: target.Description) -> string {
	switch info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return "the operand type"
	case .Integer:
		width, width_error := integer_width(info, description)
		if width_error != .None {
			return "the operand type"
		}
		return integer_name(info.signed, width)
	case .Float:
		switch info.bits {
		case 16:
			return "f16"
		case 32:
			return "f32"
		case 64:
			return "f64"
		}
		return "the operand type"
	case .Boolean:
		return boolean_name(info.bits)
	case .String:
		return "string"
	case .Any:
		return "any"
	case .Raw_Pointer:
		return "rawptr"
	case .CString:
		return "cstring"
	case .Typeid:
		return "typeid"
	case .Enum, .Bit_Set, .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Matrix, .Struct, .Union, .Proc, .Void, .Alias, .Distinct, .Poly, .Invalid:
		return "the operand type"
	}
	return "the operand type"
}
