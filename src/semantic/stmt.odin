package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Return statement checking (see return-checking.md). Values compare
// by count against the procedure's result types, then convert
// pairwise with the call slice's shared rules. Bare returns fill
// named results; anything else needs the full list. Mismatched counts
// report once without checking pairs. Construction failures return
// Errors; language violations report SEM018 into caller buffers.
// The void-call-as-value rule belongs with expression checking and
// stays open.

// Checks an `if` condition: any boolean value, constant or not.
@(require_results)
check_if :: proc(artifact: Artifact, condition: Operand, span: source.Span, description: target.Description, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, condition, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	if side.class != .Bool && side.class != .Untyped_Bool {
		emit_nonboolean_if(&state, span)
	}
	return drained(&state)
}

// Folds one evaluated `when` condition to its branch: true or
// false for constant booleans, unknown otherwise. Failures and
// non-constant or non-boolean operands fold unknown; check_when
// already reported those. Borrows nothing and retains nothing.
@(require_results)
check_when_taken :: proc(artifact: Artifact, condition: Operand, description: target.Description) -> (taken: Body_When, error: Error) {
	side, side_error := classify(artifact, condition, description)
	if side_error != .None {
		return .Unknown, side_error
	}
	if side.constant == 0 {
		return .Unknown, .None
	}
	if side.class != .Bool && side.class != .Untyped_Bool {
		return .Unknown, .None
	}
	if side.has_text && side.text == "true" {
		return .True, .None
	}
	if side.has_text && side.text == "false" {
		return .False, .None
	}
	return .Unknown, .None
}

// Checks a `when` condition: a constant boolean value. The domain
// reports before constantness, matching the reference: a
// non-constant non-boolean reports the domain, while only a
// non-constant boolean reports constantness.
@(require_results)
check_when :: proc(artifact: Artifact, condition: Operand, span: source.Span, description: target.Description, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, condition, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	if side.class != .Bool && side.class != .Untyped_Bool {
		emit_nonboolean_when(&state, span)
		return drained(&state)
	}
	if side.constant == 0 {
		emit_nonconstant_when(&state, span)
	}
	return drained(&state)
}

// Checks a `for-in` header: one or two loop variables bind the value
// and index types of an array, slice, string, or map, or the key and
// value types of a map, answered through types_out. Extra variables
// never bind, but the first two still do. Ranges have no expression
// representation yet. Arity reports before iterability, matching
// the reference.
@(require_results)
check_for_in :: proc(artifact: Artifact, iterable: Operand, span: source.Span, var_count: int, extra_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, types_out: []Type_ID) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(types_out) < 2 {
		return 0, .Too_Small
	}
	if var_count < 1 {
		return 0, .Invalid_Kind
	}
	types_out[0] = 0
	types_out[1] = 0
	if var_count > 2 {
		emit_loop_arity(&state, extra_span, var_count)
	}
	side, side_error := classify(artifact, iterable, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	base, base_ok := loop_target(artifact, side)
	if !base_ok {
		emit_cannot_iterate(&state, span, side, scratch)
		return drained(&state)
	}
	if base.kind == .Map {
		types_out[0] = base.elem_a
		types_out[1] = base.elem_b
		return drained(&state)
	}
	value := base.elem_a
	if base.kind == .String {
		integer, integer_error := artifact_integer(artifact, true, 32)
		if integer_error != .None {
			return state.diagnostics, integer_error
		}
		rune, rune_error := artifact_distinct(artifact, integer)
		if rune_error != .None {
			return state.diagnostics, rune_error
		}
		value = rune
	}
	index, index_error := artifact_integer(artifact, true, 0)
	if index_error != .None {
		return state.diagnostics, index_error
	}
	types_out[0] = value
	types_out[1] = index
	return drained(&state)
}

// Resolves an iterable base behind one optional pointer dereference:
// arrays, slices, strings, and maps iterate; anything else does not.
@(private="package", require_results)
loop_target :: proc(artifact: Artifact, side: Side) -> (Type_Info, bool) {
	operand_type := side.type
	if operand_type == 0 {
		inferred, inferred_error := infer_default_type(artifact, side)
		if inferred_error != .None || inferred == 0 {
			return {}, false
		}
		operand_type = inferred
	}
	canonical, canonical_error := type_identity(artifact, operand_type)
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
		#partial switch pointed.kind {
		case .Array, .Slice, .String, .Map:
			return pointed, true
		}
		return {}, false
	}
	#partial switch info.kind {
	case .Array, .Slice, .String, .Map:
		return info, true
	}
	return {}, false
}

// One switch case value with its span. Only constant cases take part
// in duplicate detection; the rest still convert.
Switch_Case :: struct {
	value:    Operand,
	span:     source.Span,
	spelling: string,
	folded:   string,
}

// Checks a switch statement: valued switches convert untyped cases
// toward the operand type and require identical types from typed
// cases, while tagless switches convert untyped cases toward boolean
// and leave typed cases unchecked. Constant cases compare for
// duplicates by value after conversion.
@(require_results)
check_switch :: proc(artifact: Artifact, operand: Operand, has_operand: bool, cases: []Switch_Case, goal_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	goal: Type_ID = 0
	if has_operand {
		side, side_error := classify(artifact, operand, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		if side.type != 0 {
			goal = side.type
		} else {
			inferred, inferred_error := infer_default_type(artifact, side)
			if inferred_error != .None {
				return state.diagnostics, inferred_error
			}
			goal = inferred
		}
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	seen := make([dynamic]Seen_Case, 0, len(cases), scratch)
	defer delete(seen)
	for entry in cases {
		side, side_error := classify(artifact, entry.value, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		clean := check_switch_case(artifact, data, goal, goal_spelling, has_operand, side, entry.span, entry.spelling, entry.folded, description, scratch, &state)
		if !clean || side.constant == 0 {
			continue
		}
		check_duplicate_case(&state, seen, side, entry.span, scratch)
		if state.exhausted {
			return state.diagnostics, .Exhausted
		}
		append(&seen, Seen_Case{category = case_category(side.class), text = side.text, span = entry.span})
	}
	return drained(&state)
}

// One previously seen constant case for duplicate comparison.
Seen_Case :: struct {
	category: int,
	text:     string,
	span:     source.Span,
}

// Checks one case value, answering whether it converts cleanly for
// duplicate comparison. Tagless switches only validate untyped
// values; typed values pass unchecked.
@(private="package", require_results)
check_switch_case :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, goal_spelling: string, has_operand: bool, side: Side, span: source.Span, spelling, folded: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> bool {
	if !has_operand {
		if side.type != 0 {
			return true
		}
		if side.class == .Untyped_Bool {
			return true
		}
		emit_case_tagless(state, span, side.text, domain_name(side))
		return false
	}
	if side.type == 0 {
		conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch)
		if conversion_error != .None {
			if conversion_error == .Allocation_Failed {
				state.exhausted = true
			}
			return false
		}
		rendered := type_spelling_or(goal_spelling, artifact, goal, description)
		#partial switch conversion.kind {
		case .Fits:
			return true
		case .Truncates:
			emit_case_truncated(state, span, spelling, rendered, conversion.shown)
		case .Convert:
			if goal_is_enum(artifact, goal) {
				emit_case_enum(state, span, spelling, rendered, conversion.source)
				return false
			}
			if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && side.class == .Untyped_Int {
				emit_case_numeric(state, span, spelling, folded, rendered, signed, bits, scratch)
				return false
			}
			emit_case_convert(state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling))
		case .Close:
			emit_case_enum(state, span, spelling, rendered, conversion.source)
			return false
		case .Assign:
			emit_case_mismatch(state, span, domain_name(side), rendered)
		}
		return false
	}
	equal, equal_error := types_equal(artifact, side.type, goal)
	if equal_error != .None {
		return false
	}
	if equal {
		return true
	}
	emit_case_mismatch(state, span, domain_name(side), target_spelling(artifact, goal, description))
	return false
}

// Compares one constant case against earlier ones by value category
// and canonical text, reporting the later span with the first as a
// label.
@(private="package")
check_duplicate_case :: proc(state: ^name_check_state, seen: [dynamic]Seen_Case, side: Side, span: source.Span, scratch: mem.Allocator) {
	for prior in seen {
		if prior.category != case_category(side.class) || prior.text != side.text {
			continue
		}
		shown, shown_ok := cast_value(side, scratch)
		if !shown_ok {
			state.exhausted = true
			return
		}
		slot, slot_ok := reserve_label(state)
		if !slot_ok {
			state.exhausted = true
			return
		}
		state.labels[slot] = diagnostic.Label{prior.span, "Previous case here."}
		emit_duplicate_case(state, span, shown, slot)
		return
	}
}

// Reports a second default clause at its span, labeling the first.
// Switch violations report `SEM021`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_switch_default :: proc(span, first: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	slot, slot_ok := reserve_label(&state)
	if !slot_ok {
		state.exhausted = true
		return drained(&state)
	}
	state.labels[slot] = diagnostic.Label{first, "First default clause here."}
	emit_extra_default(&state, span, slot)
	return drained(&state)
}

// Groups side classes into value categories for duplicate comparison:
// numeric families compare across typedness, everything else matches
// its own class exactly.
@(private="package", require_results)
case_category :: proc "contextless" (class: Value_Class) -> int {
	switch class {
	case .Untyped_Int, .Integer:
		return 0
	case .Untyped_Float, .Float:
		return 1
	case .Untyped_Bool, .Bool:
		return 2
	case .Untyped_String, .String:
		return 3
	case .Enum, .Bit_Set, .Other, .Invalid:
		return 4 + int(class)
	}
	return 4 + int(class)
}

// Branch kinds for placement checking. Labeled branches resolve
// against the driver's label stack first, then scope names.
Branch_Kind :: enum {
	Break,
	Continue,
	Fallthrough,
	Invalid,
}

// Label targets for labeled branches: the driver's innermost
// label with the branch name, or none when no label matches.
Label_Target :: enum {
	None,
	Loop,
	Switch,
	Other,
}

// Reports statements after a `break` or `continue`: they never
// execute. Unreachable violations report `SEM026`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_unreachable_branch :: proc(kind: Branch_Kind, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if kind != .Break && kind != .Continue {
		return 0, .Invalid_Kind
	}
	emit_unreachable_branch(&state, kind, span)
	return drained(&state)
}

// Reports statements after a `return`: they never execute.
// Unreachable violations report `SEM026`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_unreachable_return :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_unreachable_return(&state, span)
	return drained(&state)
}

// Checks a `defer` statement: anything but a bare value expression
// may defer, including calls, assignments, and control statements.
// The text carries the driver-rendered statement spelling for the
// diagnostic, which quotes it. Declarations never defer; the driver
// reports them separately.
@(require_results)
check_defer :: proc(is_value: bool, text: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, pool: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = pool}
	if is_value {
		emit_unused_expression(&state, span, text)
	}
	return drained(&state)
}

// Reports a deferred declaration at the `defer` statement span.
// Defer violations report `SEM022`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_defer_declaration :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_defer_declaration(&state, span)
	return drained(&state)
}

// Checks branch placement from driver nesting flags. Inline loops
// count as outside for `break` and `continue`, matching the
// reference, which only allows non-inline loops.
@(require_results)
check_branch :: proc(kind: Branch_Kind, in_loop, in_case, is_last: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	switch kind {
	case .Break:
		if !in_loop && !in_case {
			emit_misplaced_break(&state, span)
		}
	case .Continue:
		if !in_loop {
			emit_misplaced_continue(&state, span)
		}
	case .Fallthrough:
		if !in_case || !is_last {
			emit_misplaced_fallthrough(&state, span)
		}
	case .Invalid:
		return 0, .Invalid_Kind
	}
	return drained(&state)
}

// Checks a labeled `break` or `continue` against the driver's
// resolved target. A missing label with no matching scope name
// reports nothing here: the driver reports SEM025 through the
// ordinary use entry. A matching scope name is not a label, no
// labeled branch runs inside a defer, and only loops continue
// while every labeled target breaks. Branch violations report
// `SEM021`. Borrows caller diagnostic buffers for the call and
// retains nothing.
@(require_results)
check_labeled_branch :: proc(kind: Branch_Kind, label: string, target: Label_Target, name_found: bool, in_defer: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if kind != .Break && kind != .Continue {
		return 0, .Invalid_Kind
	}
	if target == .None {
		if name_found {
			emit_not_a_label(&state, span, label)
		}
		return drained(&state)
	}
	if in_defer {
		emit_label_in_defer(&state, kind, span)
		return drained(&state)
	}
	if kind == .Continue && target != .Loop {
		emit_break_only_label(&state, span, label)
	}
	return drained(&state)
}

// Reports a `return` inside a deferred block. Defer violations
// report `SEM021`. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_defer_return :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_defer_return(&state, span)
	return drained(&state)
}

// Reports a repeated statement label at the second declaration.
// Label violations report `SEM021`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_duplicate_label :: proc(label: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_duplicate_label(&state, span, label)
	return drained(&state)
}

// Reports a blank statement label at its declaration. Label
// violations report `SEM021`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_blank_label :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_blank_label(&state, span)
	return drained(&state)
}

// Reports a blank branch label at its use. Label violations
// report `SEM021`. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_blank_branch :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_blank_branch(&state, span)
	return drained(&state)
}

// Checks a `for` condition: any boolean value, constant or not.
@(require_results)
check_for_cond :: proc(artifact: Artifact, condition: Operand, span: source.Span, description: target.Description, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, condition, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	if side.class != .Bool && side.class != .Untyped_Bool {
		emit_nonboolean_for(&state, span)
	}
	return drained(&state)
}

// Reports a bare `return` against a result count. Procedures
// with results must return a value; void procedures stay clean.
// Return violations report `SEM018`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_bare_arity :: proc(count: int, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if count == 0 {
		return drained(&state)
	}
	emit_return_arity(&state, span, count, 0, "")
	return drained(&state)
}

// Checks one return statement. The named flag tells whether the
// procedure's results are named, which bare returns fill.
@(require_results)
check_return :: proc(artifact: Artifact, results: []Type_ID, result_spellings: []string, named: bool, values: []Declare_Value, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(values) == 0 {
		if len(results) == 0 || named {
			return drained(&state)
		}
		emit_return_arity(&state, span, len(results), 0, "")
		return drained(&state)
	}
	if len(results) == 0 {
		emit_no_results(&state, values[0].span)
		return drained(&state)
	}
	if len(results) != len(values) {
		tail := ""
		if len(values) == 1 {
			only, only_error := classify(artifact, values[0].value, description)
			if only_error != .None {
				return state.diagnostics, only_error
			}
			tail = domain_name(only)
		}
		emit_return_arity(&state, span, len(results), len(values), tail)
		return drained(&state)
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	for i in 0..<len(values) {
		side, side_error := classify(artifact, values[i].value, description)
		if side_error != .None {
			return state.diagnostics, side_error
		}
		conversion, conversion_error := convert_argument(artifact, data, results[i], side, description, scratch)
		if conversion_error != .None {
			if conversion_error == .Allocation_Failed {
				state.exhausted = true
			}
			continue
		}
		goal_spelling := ""
		if i < len(result_spellings) {
			goal_spelling = result_spellings[i]
		}
		spelling := type_spelling_or(goal_spelling, artifact, results[i], description)
		switch conversion.kind {
		case .Fits:
			continue
		case .Truncates:
			emit_return_truncated(&state, values[i].span, values[i].spelling, spelling, conversion.shown)
		case .Convert:
			if goal_is_enum(artifact, results[i]) {
				emit_return_enum(&state, values[i].span, values[i].spelling, spelling, conversion.source)
				continue
			}
			if signed, bits, int_ok := int_goal_bits(artifact, results[i]); int_ok && side.class == .Untyped_Int {
				emit_return_numeric(&state, values[i].span, values[i].spelling, values[i].folded, spelling, signed, bits, scratch)
				continue
			}
			emit_return_convert(&state, values[i].span, values[i].spelling, spelling, conversion.source, fold_or_spelling(values[i].folded, values[i].spelling))
		case .Close:
			emit_return_enum(&state, values[i].span, values[i].spelling, spelling, conversion.source)
			continue
		case .Assign:
			emit_return_assign(&state, values[i].span, values[i].spelling, domain_name(side), spelling)
		}
	}
	return drained(&state)
}

// SEM019 emitters: condition violations.
@(private="package")
emit_nonboolean_if :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Non-boolean condition in 'if' statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM019", .Error, span, message, nil, nil, "Use a boolean condition."})
}

@(private="package")
emit_nonconstant_when :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Non-constant condition in 'when' statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM019", .Error, span, message, nil, nil, "Use a compile-time known condition."})
}

@(private="package")
emit_nonboolean_when :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Non-boolean condition in 'when' statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM019", .Error, span, message, nil, nil, "Use a boolean condition."})
}

// SEM018 emitters: return violations.
@(private="package")
emit_return_arity :: proc(state: ^name_check_state, span: source.Span, expected, got: int, tail: string) {
	expected_digits: [32]u8
	got_digits: [32]u8
	message, message_ok := compose_return_arity(state, render_u64(u64(expected), expected_digits[:]), render_u64(u64(got), got_digits[:]), tail)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Return one value per result."})
}

@(private="package", require_results)
compose_return_arity :: proc(state: ^name_check_state, expected, got, tail: string) -> (string, bool) {
	before := "Expected "
	middle := " return values, got "
	need := len(before) + len(expected) + len(middle) + len(got)
	if tail != "" {
		need += 1 + len(tail) + 2
	}
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], expected)
	at += len(expected)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], got)
	at += len(got)
	if tail != "" {
		copy(state.text[at:], " ")
		at += 1
		copy(state.text[at:], "(")
		at += 1
		copy(state.text[at:], tail)
		at += len(tail)
		copy(state.text[at:], ")")
		at += 1
	}
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_no_results :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "No return values expected", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Drop the return values."})
}

@(private="package")
emit_return_assign :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in return statement")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Convert the value to the result type explicitly."})
}

@(private="package")
emit_return_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Convert the value to the result type explicitly."})
}

@(private="package")
emit_return_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string) {
	message, message_ok := compose_got_convert(state, spelling, goal, source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Convert the value to the result type explicitly."})
}

@(private="package")
emit_return_truncated :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Return a whole value for the result type."})
}

@(private="package")
emit_return_numeric :: proc(state: ^name_check_state, span: source.Span, spelling, folded, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
	first := fold_or_spelling(folded, spelling)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	if !bound_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_numeric_overflow(state, first, spelling, goal, bound)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Return a value the result type can represent."})
}

// SEM020 emitters: loop violations.
@(private="package")
emit_nonboolean_for :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Non-boolean condition in 'for' statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Use a boolean condition."})
}

@(private="package")
emit_cannot_iterate :: proc(state: ^name_check_state, span: source.Span, side: Side, scratch: mem.Allocator) {
	value, value_ok := cast_value(side, scratch)
	if !value_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_cannot_iterate(state, value, domain_name(side))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Iterate over an array, slice, map, string, or range."})
}

@(private="package", require_results)
compose_cannot_iterate :: proc(state: ^name_check_state, value, domain: string) -> (string, bool) {
	before := "Cannot iterate over "
	middle := " of type '"
	after := "'"
	need := len(before) + len(value) + len(middle) + len(domain) + len(after)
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
	copy(state.text[at:], domain)
	at += len(domain)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_loop_arity :: proc(state: ^name_check_state, span: source.Span, count: int) {
	digits: [32]u8
	message, message_ok := compose_loop_arity(state, render_u64(u64(count), digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Use one or two loop variables."})
}

@(private="package", require_results)
compose_loop_arity :: proc(state: ^name_check_state, count: string) -> (string, bool) {
	before := "Expected a maximum of 2 identifiers, got "
	need := len(before) + len(count)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], count)
	at += len(count)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// SEM021 emitters: switch and branch violations.
@(private="package")
emit_case_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a case value of the operand type."})
}

@(private="package")
emit_case_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string) {
	message, message_ok := compose_got_convert(state, spelling, goal, source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a case value of the operand type."})
}

@(private="package")
emit_case_truncated :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a whole case value for the operand type."})
}

@(private="package")
emit_case_numeric :: proc(state: ^name_check_state, span: source.Span, spelling, folded, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
	first := fold_or_spelling(folded, spelling)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	if !bound_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_numeric_overflow(state, first, spelling, goal, bound)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a case value the operand type can represent."})
}

// Tagless switches keep the legacy shape against `untyped bool`.
@(private="package")
emit_case_tagless :: proc(state: ^name_check_state, span: source.Span, value, source: string) {
	message, message_ok := compose_case_tagless(state, value, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a boolean case value."})
}

@(private="package", require_results)
compose_case_tagless :: proc(state: ^name_check_state, value, source: string) -> (string, bool) {
	before := "Cannot convert untyped value '"
	middle := "' to 'untyped bool' from '"
	after := "'"
	need := len(before) + len(value) + len(middle) + len(source) + len(after)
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
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_case_mismatch :: proc(state: ^name_check_state, span: source.Span, source, spelling: string) {
	message, message_ok := compose_case_mismatch(state, source, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a case value of the operand type."})
}

@(private="package", require_results)
compose_case_mismatch :: proc(state: ^name_check_state, source, spelling: string) -> (string, bool) {
	before := "Cannot compare expression. Mismatched types '"
	middle := "' and '"
	after := "'."
	need := len(before) + len(source) + len(middle) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_duplicate_case :: proc(state: ^name_check_state, span: source.Span, shown: string, slot: int) {
	message, message_ok := compose_message(state, "Duplicate case ", shown, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, state.labels[slot:slot + 1], nil, "Remove or merge the repeated case."})
}

@(private="package")
emit_extra_default :: proc(state: ^name_check_state, span: source.Span, slot: int) {
	message, message_ok := compose_message(state, "multiple default clauses", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, state.labels[slot:slot + 1], nil, "Keep a single default clause."})
}

@(private="package")
emit_misplaced_break :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'break' only allowed in non-inline loops or 'switch' statements", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Move the 'break' into a loop or switch."})
}

@(private="package")
emit_misplaced_continue :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'continue' only allowed in non-inline loops", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Move the 'continue' into a loop."})
}

@(private="package")
emit_not_a_label :: proc(state: ^name_check_state, span: source.Span, label: string) {
	message, message_ok := compose_message(state, "'", label, "' is not a label")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Label a loop or switch with that name, or drop the label."})
}

@(private="package")
emit_break_only_label :: proc(state: ^name_check_state, span: source.Span, label: string) {
	message, message_ok := compose_message(state, "Label '", label, "' can only be used with 'break'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use 'break' for that label."})
}

@(private="package")
emit_label_in_defer :: proc(state: ^name_check_state, kind: Branch_Kind, span: source.Span) {
	word := "break"
	if kind == .Continue {
		word = "continue"
	}
	message, message_ok := compose_message(state, "A labelled '", word, "' cannot be used within a 'defer'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Move the branch out of the deferred block."})
}

@(private="package")
emit_defer_return :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'return' cannot be used within a defer statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Move the 'return' out of the deferred block."})
}

@(private="package")
emit_blank_label :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "A label's name cannot be a blank identifier", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Name the label or drop it."})
}

@(private="package")
emit_blank_branch :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'_' cannot be used as a value", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Name a label to branch to."})
}

@(private="package")
emit_duplicate_label :: proc(state: ^name_check_state, span: source.Span, label: string) {
	message, message_ok := compose_message(state, "Duplicate label with the name '", label, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Rename or remove the repeated label."})
}

// SEM022 emitters: defer violations.
@(private="package")
emit_unused_expression :: proc(state: ^name_check_state, span: source.Span, text: string) {
	message, message_ok := compose_message(state, "Expression is not used: '", text, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM022", .Error, span, message, nil, nil, "Defer a call or assignment instead."})
}

@(private="package")
emit_defer_declaration :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "You cannot defer a declaration", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM022", .Error, span, message, nil, nil, "Defer a call or assignment instead."})
}

// SEM026 emitters: unreachable statements.
@(private="package")
emit_unreachable_branch :: proc(state: ^name_check_state, kind: Branch_Kind, span: source.Span) {
	word := "break"
	if kind == .Continue {
		word = "continue"
	}
	message, message_ok := compose_message(state, "Statements after this '", word, "' are never executed")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM026", .Error, span, message, nil, nil, "Remove the unreachable statements."})
}

@(private="package")
emit_unreachable_return :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Statements after this 'return' are never executed", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM026", .Error, span, message, nil, nil, "Remove the unreachable statements."})
}

@(private="package")
emit_misplaced_fallthrough :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'fallthrough' statement in illegal position, expected at the end of a 'case' block", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Move the 'fallthrough' to the end of a case block."})
}
