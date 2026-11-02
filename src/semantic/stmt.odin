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

@(private="package", require_results)
condition_is_boolean :: proc(artifact: Artifact, side: Side) -> bool {
	return side.class == .Bool || side.class == .Untyped_Bool || (side.type != 0 && is_boolean_goal(artifact, side.type))
}

// Checks an `if` condition: any boolean value, constant or not.
@(require_results)
check_if :: proc(artifact: Artifact, condition: Operand, span: source.Span, description: target.Description, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, condition, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	if !condition_is_boolean(artifact, side) {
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
	if !condition_is_boolean(artifact, side) {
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
	if !condition_is_boolean(artifact, side) {
		emit_nonboolean_when(&state, span)
		return drained(&state)
	}
	if side.constant == 0 {
		emit_nonconstant_when(&state, span)
	}
	return drained(&state)
}

// Checks a `for-in` header: one or two loop variables bind the value
// and index types of an array, slice, string, or map, the key and
// value types of a map, or the value and integer index of an enum,
// answered through types_out. Extra variables
// never bind, but the first two still do. Ranges have no expression
// representation yet. Arity reports before iterability, matching
// the reference. Non-iterable operands report the driver's iterable
// spelling with the nominal type name where one exists. Struct,
// distinct, enum, union, and procedure values keep their definition
// names (transparent aliases resolve to the nominal); pointers render
// structurally; anything else keeps the domain wording.
@(require_results)
check_for_in :: proc(artifact: Artifact, iterable: Operand, span: source.Span, iter_spelling: string, var_count: int, extra_span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, types_out: []Type_ID) -> (diagnostics: int, error: Error) {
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
		// The driver answers `nil` with an empty operand, which
		// classification rejects: route it here as untyped nil so
		// the header reports instead of staying silent. Any other
		// classification failure keeps the unchecked path.
		if side_error != .Invalid_Value || iterable.type != 0 || iterable.constant != 0 {
			return state.diagnostics, side_error
		}
		side = Side{class = .Untyped_Nil}
	}
	base, base_ok := loop_target(artifact, side)
	if !base_ok {
		emit_cannot_iterate(&state, span, side, iter_spelling, artifact, description, scratch)
		return drained(&state)
	}
	if base.kind == .Map {
		types_out[0] = base.elem_a
		types_out[1] = base.elem_b
		return drained(&state)
	}
	// Enum types iterate their values in declaration order with
	// integer indices: the first name takes the enum type itself
	// while the second takes `int`, measured at runtime.
	if base.kind == .Enum {
		if side.type == 0 {
			emit_cannot_iterate(&state, span, side, iter_spelling, artifact, description, scratch)
			return drained(&state)
		}
		types_out[0] = side.type
		index, index_error := artifact_integer(artifact, true, 0)
		if index_error != .None {
			return state.diagnostics, index_error
		}
		types_out[1] = index
		return drained(&state)
	}
	// Bit sets iterate their element values with a single
	// binding: enum sets yield the enum type while range sets
	// yield `int`. The driver enforces the one-binding maximum,
	// so the second slot takes the index type like the rest.
	if base.kind == .Bit_Set {
		elem := base.elem_a
		if elem == 0 {
			integer, integer_error := artifact_integer(artifact, true, 0)
			if integer_error != .None || integer == 0 {
				return state.diagnostics, integer_error
			}
			elem = integer
		}
		types_out[0] = elem
		index, index_error := artifact_integer(artifact, true, 0)
		if index_error != .None {
			return state.diagnostics, index_error
		}
		types_out[1] = index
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
// arrays, slices, strings, maps, bit sets, and enums iterate;
// anything else does not. Distinct bindings unwrap to their base
// representation, so distinct collections, strings, enums, and
// pointers iterate like the underlying type while distinct scalars
// keep the caller's missing-field shape.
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
	info, info_ok := loop_base(artifact, operand_type)
	if !info_ok {
		return {}, false
	}
	if info.kind == .Pointer {
		pointed, pointed_ok := loop_base(artifact, info.elem_a)
		if !pointed_ok {
			return {}, false
		}
		#partial switch pointed.kind {
		case .Array, .Slice, .String, .Map, .Bit_Set:
			return pointed, true
		}
		return {}, false
	}
	#partial switch info.kind {
	case .Array, .Slice, .String, .Map, .Enum, .Bit_Set:
		return info, true
	}
	return {}, false
}

// Follows aliases and distinct bindings to the iteration
// representation. Anything else answers the canonical info
// unchanged; broken links fail.
@(private="package", require_results)
loop_base :: proc(artifact: Artifact, id: Type_ID) -> (Type_Info, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return {}, false
	}
	unwrapped, unwrapped_ok := unwrap_distinct(artifact, canonical)
	if !unwrapped_ok {
		return {}, false
	}
	info, info_error := type_info(artifact, unwrapped)
	if info_error != .None {
		return {}, false
	}
	return info, true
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
				notes, notes_ok := compose_enum_suggest_notes(state, artifact, goal, side.class == .Untyped_String, scratch)
				if !notes_ok {
					state.exhausted = true
					return false
				}
				emit_case_enum(state, span, spelling, rendered, conversion.source, notes)
				return false
			}
			if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && side.class == .Untyped_Int {
				emit_case_numeric(state, span, spelling, folded, rendered, signed, bits, scratch)
				return false
			}
			emit_case_convert(state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling))
		case .Close:
			close_notes, close_notes_ok := compose_enum_suggest_notes(state, artifact, goal, side.class == .Untyped_String, scratch)
			if !close_notes_ok {
				state.exhausted = true
				return false
			}
			emit_case_enum(state, span, spelling, rendered, conversion.source, close_notes)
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
	emit_case_mismatch(state, span, target_spelling(artifact, side.type, description), target_spelling(artifact, goal, description))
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
		state.labels[slot] = diagnostic.Label{prior.span, "previous case"}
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

// One type-switch case item: a resolved variant type, `nil`, or a
// non-type expression kept for its source spelling. Only resolved
// types take part in coverage and duplicate detection; the rest
// still report.
Type_Switch_Kind :: enum {
	Type,
	Nil,
	Other,
}

// One type-switch case item with its span and source spelling.
Type_Switch_Case :: struct {
	type:     Type_ID,
	span:     source.Span,
	spelling: string,
	kind:     Type_Switch_Kind,
}

// One recorded type-switch item finding, emitted after the
// exhaustiveness finding so diagnostics stay in span order.
Type_Switch_Finding_Kind :: enum {
	Expected_Type,
	Unknown,
	Duplicate_Type,
	Duplicate_Nil,
}

// One deferred type-switch item finding with the prior span for
// duplicates and the source spelling for type errors.
Type_Switch_Finding :: struct {
	kind:     Type_Switch_Finding_Kind,
	span:     source.Span,
	prior:    source.Span,
	spelling: string,
}

// Checks a type switch over a union tag: non-union tags report at
// the tag span, every case item must be a type or `nil`, listed
// types must be union variants without repeats, and every variant
// needs an explicit case unless the switch is partial. The
// exhaustiveness finding emits before item findings so diagnostics
// stay in span order. Type-switch violations report `SEM021`.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_type_switch :: proc(artifact: Artifact, tag: Type_ID, tag_span, switch_span: source.Span, cases: []Type_Switch_Case, partial: bool, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	canonical, canonical_error := type_identity(artifact, tag)
	if canonical_error != .None {
		return 0, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, info_error
	}
	if info.kind != .Union {
		emit_type_switch_tag(&state, tag_span, target_spelling(artifact, tag, description))
		return drained(&state)
	}
	// Scratch-owned: the declaration arena reclaims the whole
	// buffer, so nothing here frees individual allocations.
	variants := make([dynamic]Type_ID, 0, 8, scratch)
	if variant_error := collect_union_variants(artifact, info.members, &variants); variant_error != .None {
		return state.diagnostics, variant_error
	}
	cover := make([]bool, len(variants), scratch)
	prior := make([]source.Span, len(variants), scratch)
	if (len(variants) > 0 && (cover == nil || prior == nil)) {
		state.exhausted = true
		return drained(&state)
	}
	findings := make([dynamic]Type_Switch_Finding, 0, len(cases), scratch)
	nil_seen := false
	nil_prior := source.Span{}
	for entry in cases {
		switch entry.kind {
		case .Other:
			append(&findings, Type_Switch_Finding{kind = .Expected_Type, span = entry.span, spelling = entry.spelling})
		case .Nil:
			if nil_seen {
				append(&findings, Type_Switch_Finding{kind = .Duplicate_Nil, span = entry.span, prior = nil_prior})
			} else {
				nil_seen = true
				nil_prior = entry.span
			}
		case .Type:
			index, matched := match_union_variant(artifact, variants[:], entry.type)
			if !matched {
				continue
			}
			if index < 0 {
				append(&findings, Type_Switch_Finding{kind = .Unknown, span = entry.span, spelling = entry.spelling})
			} else if cover[index] {
				append(&findings, Type_Switch_Finding{kind = .Duplicate_Type, span = entry.span, prior = prior[index], spelling = entry.spelling})
			} else {
				cover[index] = true
				prior[index] = entry.span
			}
		}
	}
	if state.exhausted {
		return drained(&state)
	}
	if !partial {
		emit_unhandled_variants(&state, switch_span, variants[:], cover, artifact, description, scratch)
		if state.exhausted {
			return drained(&state)
		}
	}
	for finding in findings {
		#partial switch finding.kind {
		case .Expected_Type:
			emit_expected_case_type(&state, finding.span, finding.spelling)
		case .Unknown:
			emit_unknown_variant(&state, finding.span, finding.spelling)
		case .Duplicate_Type:
			emit_duplicate_type_case(&state, finding.span, finding.prior, finding.spelling)
		case .Duplicate_Nil:
			emit_duplicate_nil_case(&state, finding.span, finding.prior)
		case:
			return 0, .Invalid_Kind
		}
		if state.exhausted {
			break
		}
	}
	return drained(&state)
}

// Reports a second type-switch default clause at its span,
// labeling the first. Type-switch violations report `SEM021`.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_type_switch_default :: proc(span, first: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	slot, slot_ok := reserve_label(&state)
	if !slot_ok {
		state.exhausted = true
		return drained(&state)
	}
	state.labels[slot] = diagnostic.Label{first, "First default clause here."}
	emit_type_switch_default(&state, span, slot)
	return drained(&state)
}

// Reports a `fallthrough` inside a type-switch case zero-width at
// the start of the branch. Type-switch violations report `SEM021`.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_type_switch_fallthrough :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_type_switch_fallthrough(&state, span)
	return drained(&state)
}

// Collects one union member scope's variant types in declaration
// order. Variants record as blank member symbols, so the walk
// skips anything named.
@(private="package", require_results)
collect_union_variants :: proc(artifact: Artifact, members: Scope_ID, variants: ^[dynamic]Type_ID) -> Error {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return data_error
	}
	for symbol in data.symbols {
		if symbol.scope != members || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		append(variants, symbol.type)
	}
	return .None
}

// Answers the first variant equal to the given type. Comparison
// failures skip the item silently, matching value-case behavior.
@(private="package", require_results)
match_union_variant :: proc(artifact: Artifact, variants: []Type_ID, id: Type_ID) -> (index: int, matched: bool) {
	for variant, i in variants {
		equal, equal_error := types_equal(artifact, id, variant)
		if equal_error != .None {
			return -1, false
		}
		if equal {
			return i, true
		}
	}
	return -1, true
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
	case .Enum, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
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

// Reports statements after a diverging builtin call (`panic` or
// `unreachable`): they never execute. Unreachable violations
// report `SEM026`. Borrows caller diagnostic buffers for the call
// and retains nothing.
@(require_results)
check_diverging_call :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_diverging_call(&state, span)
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
	if !condition_is_boolean(artifact, side) {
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
			if values[0].is_nil {
				tail = "untyped nil"
			} else {
				only, only_error := classify(artifact, values[0].value, description)
				if only_error != .None {
					return state.diagnostics, only_error
				}
				tail = domain_name(only)
			}
		}
		emit_return_arity(&state, span, len(results), len(values), tail)
		return drained(&state)
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	siblings: Sibling_Failure
	for i in 0..<len(values) {
		if sibling_suppressed(siblings, values[i].span, i) {
			continue
		}
		if len(values[i].invalid_text) > 0 {
			emit_return_type(&state, values[i].span, values[i].invalid_text)
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		if values[i].poisoned {
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		side: Side
		if values[i].is_nil {
			side = Side{class = .Untyped_Nil, text = values[i].spelling, has_text = true}
		} else {
			classified, side_error := classify(artifact, values[i].value, description)
			if side_error != .None {
				return state.diagnostics, side_error
			}
			side = classified
		}
		conversion, conversion_error := convert_argument(artifact, data, results[i], side, description, scratch)
		if conversion_error != .None {
			if conversion_error == .Allocation_Failed {
				state.exhausted = true
			}
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		goal_spelling := ""
		if i < len(result_spellings) {
			goal_spelling = result_spellings[i]
		}
		spelling := type_spelling_or(goal_spelling, artifact, results[i], description)
		if conversion.close_variant != 0 {
			close_spelling := target_spelling(artifact, conversion.close_variant, description)
			close_notes, close_notes_ok := compose_enum_suggest_notes(&state, artifact, conversion.close_variant, side.class == .Untyped_String, scratch)
			if !close_notes_ok {
				state.exhausted = true
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			emit_return_enum(&state, values[i].span, values[i].spelling, close_spelling, conversion.source, close_notes)
			continue
		}
		if conversion.list_variants != nil {
			emit_return_union(&state, values[i].span, values[i].spelling, spelling, conversion.source, conversion.list_variants, conversion.list_ambiguous, artifact, description, scratch)
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		if side.boolean_result && (conversion.kind == .Convert || conversion.kind == .Close) {
			emit_boolean_result_conversion(&state, values[i].span, values[i].spelling, spelling, side, is_integer_goal(artifact, results[i]), "SEM018", "Convert the value to the result type explicitly.")
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		switch conversion.kind {
		case .Fits:
			continue
		case .Truncates:
			emit_return_truncated(&state, values[i].span, values[i].spelling, spelling, conversion.shown)
		case .Convert:
			if goal_is_enum(artifact, results[i]) {
				notes, notes_ok := compose_enum_suggest_notes(&state, artifact, results[i], side.class == .Untyped_String, scratch)
				if !notes_ok {
					state.exhausted = true
					note_sibling_failure(&siblings, values[i].span, i)
					continue
				}
				emit_return_enum(&state, values[i].span, values[i].spelling, spelling, conversion.source, notes)
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			if signed, bits, int_ok := int_goal_bits(artifact, results[i]); int_ok && side.class == .Untyped_Int {
				emit_return_numeric(&state, values[i].span, values[i].spelling, values[i].folded, spelling, signed, bits, scratch)
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			emit_return_convert(&state, values[i].span, values[i].spelling, spelling, conversion.source, fold_or_spelling(values[i].folded, values[i].spelling), untyped_zero_boolean_goal(artifact, results[i], side))
		case .Close:
			close_notes, close_notes_ok := compose_enum_suggest_notes(&state, artifact, results[i], side.class == .Untyped_String, scratch)
			if !close_notes_ok {
				state.exhausted = true
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			emit_return_enum(&state, values[i].span, values[i].spelling, spelling, conversion.source, close_notes)
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		case .Assign:
			note, note_ok := assign_cast_note(artifact, results[i], side.type, &state, spelling)
			if !note_ok {
				state.exhausted = true
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			emit_return_assign(&state, values[i].span, values[i].spelling, assign_source_name(artifact, side, description, scratch), spelling, note, scratch)
		}
		note_sibling_failure(&siblings, values[i].span, i)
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

// Reports one return value that is a type, not a value: the
// reference names the rendered type with the return-statement
// tail instead of converting.
@(private="package")
emit_return_type :: proc(state: ^name_check_state, span: source.Span, rendered: string) {
	message, message_ok := compose_message(state, "Cannot assign '", rendered, "', a type, to return statement")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, nil, "Use a value instead of a type."})
}

@(private="package")
emit_return_assign :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string, note: string, scratch: mem.Allocator) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in return statement")
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if len(note) > 0 {
		owned, own_ok := own_note(note, scratch)
		if !own_ok {
			state.exhausted = true
			return
		}
		notes = owned
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, notes, "Convert the value to the result type explicitly."})
}

@(private="package")
emit_return_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string, notes: []string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, message, nil, notes, "Convert the value to the result type explicitly."})
}

// Reports a union conversion failure in return position: the
// conversion head with the result spelling, then the ambiguous or
// only-accepts tail. Continuation lines travel in notes so
// structured renderers can join them verbatim.
@(private="package")
emit_return_union :: proc(state: ^name_check_state, span: source.Span, value_spelling, goal_spelling, source: string, variants: []Type_ID, ambiguous: bool, artifact: Artifact, description: target.Description, scratch: mem.Allocator) {
	head, head_ok := compose_convert(state, value_spelling, goal_spelling, source)
	if !head_ok {
		state.exhausted = true
		return
	}
	notes, notes_ok := compose_union_notes(state, goal_spelling, variants, ambiguous, artifact, description, scratch)
	if !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, head, nil, notes, "Convert the value to the result type explicitly."})
}

emit_return_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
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
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM018", .Error, span, head, nil, notes, "Return a value the result type can represent."})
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
emit_cannot_iterate :: proc(state: ^name_check_state, span: source.Span, side: Side, iter_spelling: string, artifact: Artifact, description: target.Description, scratch: mem.Allocator) {
	value := iter_spelling
	if len(value) > 0 {
		out := make([]u8, len(value) + 2, scratch)
		if out == nil {
			state.exhausted = true
			return
		}
		out[0] = '\''
		copy(out[1:], value)
		out[len(out) - 1] = '\''
		value = string(out)
	} else {
		spelled, spelled_ok := cast_value(side, scratch)
		if !spelled_ok {
			state.exhausted = true
			return
		}
		value = spelled
	}
	goal := domain_name(side)
	if side.type != 0 {
		// Nominal definitions render by name; aliases share the
		// canonical id, so an alias declared before its nominal
		// can win this scan and render the alias instead of the
		// reference's definition name. That ordering case stays
		// open with the alias-goal spelling work.
		if named, named_ok := render_member_nominal(artifact, side.type, scratch); named_ok {
			goal = named
		} else if rendered, rendered_ok := render_member_type(artifact, side.type, description, scratch); rendered_ok {
			goal = rendered
		}
	}
	message, message_ok := compose_cannot_iterate(state, value, goal)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Iterate over an array, slice, map, string, enum, bit set, or range."})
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

// Reports one loop binding-count violation against an explicit
// maximum, which range and multi-result call headers decide per
// shape.
@(require_results)
check_loop_max_names :: proc(max, count: int, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	digits_max: [32]u8
	digits_count: [32]u8
	message, message_ok := compose_loop_max_names(&state, render_u64(u64(max), digits_max[:]), render_u64(u64(count), digits_count[:]))
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Use fewer loop variables."})
	return drained(&state)
}

@(private="package", require_results)
compose_loop_max_names :: proc(state: ^name_check_state, max, count: string) -> (string, bool) {
	before := "Expected a maximum of "
	middle := " identifiers, got "
	if max == "1" {
		middle = " identifier, got "
	}
	need := len(before) + len(max) + len(middle) + len(count)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], max)
	at += len(max)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], count)
	at += len(count)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one for-in iterable whose multi-result call count does
// not fit the bound names, spelling the joined result types.
@(require_results)
check_loop_splat_rhs :: proc(artifact: Artifact, span: source.Span, expected: int, results: []Type_ID, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	joined, join_ok := join_result_spellings(artifact, results, scratch)
	if !join_ok {
		return 0, .Exhausted
	}
	digits: [32]u8
	message, message_ok := compose_loop_splat_rhs(&state, render_u64(u64(expected), digits[:]), joined)
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Match the loop variables to the call results."})
	return drained(&state)
}

@(private="package", require_results)
compose_loop_splat_rhs :: proc(state: ^name_check_state, expected, results: string) -> (string, bool) {
	before := "Expected a "
	middle := "-valued expression on the rhs, got ("
	after := ")"
	need := len(before) + len(expected) + len(middle) + len(results) + len(after)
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
	copy(state.text[at:], results)
	at += len(results)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one multi-result for-in iterable whose final result is
// not boolean, spelling the offending result type.
@(require_results)
check_loop_final_bool :: proc(artifact: Artifact, span: source.Span, count: int, final: Type_ID, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	element, element_ok := proc_source_element(artifact, final)
	if !element_ok {
		return 0, .Exhausted
	}
	digits: [32]u8
	message, message_ok := compose_loop_final_bool(&state, render_u64(u64(count), digits[:]), element)
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "End the call results with a boolean condition."})
	return drained(&state)
}

@(private="package", require_results)
compose_loop_final_bool :: proc(state: ^name_check_state, count, element: string) -> (string, bool) {
	before := "The final type of "
	middle := "-valued expression must be a boolean, got "
	need := len(before) + len(count) + len(middle) + len(element)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], count)
	at += len(count)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], element)
	at += len(element)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports an unlabeled `break` or `continue` directly inside an
// `#unroll` loop: inline loops cannot be exited that way. Loop
// violations report `SEM020`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_inline_branch :: proc(kind: Branch_Kind, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if kind != .Break && kind != .Continue {
		return 0, .Invalid_Kind
	}
	emit_inline_branch(&state, kind, span)
	return drained(&state)
}

@(private="package")
emit_inline_branch :: proc(state: ^name_check_state, kind: Branch_Kind, span: source.Span) {
	if kind == .Break {
		message, message_ok := compose_message(state, "'break' only allowed in non-inline loops or 'switch' statements", "", "")
		if !message_ok {
			state.exhausted = true
			return
		}
		append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Break an enclosing non-inline loop or 'switch' by label."})
		return
	}
	message, message_ok := compose_message(state, "'continue' only allowed in non-inline loops", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Continue an enclosing non-inline loop by label."})
}

// Reports a non-constant or non-integer `#unroll` amount, quoting
// the written spelling. Loop violations report `SEM020`. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_unroll_argument :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	quoted, quoted_ok := quote_spelling(&state, spelling)
	if !quoted_ok {
		return 0, .Exhausted
	}
	message, message_ok := compose_message(&state, "Expected a constant integer for #unroll, got ", quoted, "")
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Write a constant integer amount."})
	return drained(&state)
}

@(private="package", require_results)
quote_spelling :: proc(state: ^name_check_state, spelling: string) -> (string, bool) {
	need := len(spelling) + 2
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	state.text[at] = '\''
	copy(state.text[at + 1:], spelling)
	state.text[at + 1 + len(spelling)] = '\''
	state.text_used = at + need
	return string(state.text[at:at + need]), true
}

// Reports a constant `#unroll` amount below one, quoting the folded
// value. Loop violations report `SEM020`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_unroll_amount :: proc(value: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a constant integer >= 1 for #unroll, got ", value, "")
	if !message_ok {
		return 0, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Write an amount of at least one."})
	return drained(&state)
}

// Checks one positional `#unroll` amount operand: constant integers
// of at least one pass, while variables, non-integers, and
// below-one values report quoting the written spelling or the
// folded value. Loop violations report `SEM020`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_unroll_amount_value :: proc(artifact: Artifact, operand: Operand, spelling: string, span: source.Span, description: target.Description, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	side, side_error := classify(artifact, operand, description)
	if side_error != .None {
		return 0, side_error
	}
	value := ""
	#partial switch side.class {
	case .Integer:
		if side.constant == 0 || !side.has_text {
			break
		}
		value = side.text
	case .Untyped_Int:
		if !side.has_text {
			break
		}
		value = side.text
	}
	if len(value) == 0 {
		return check_unroll_argument(spelling, span, messages, labels, text)
	}
	if value[0] == '-' || is_zero_text(value) {
		return check_unroll_amount(value, span, messages, labels, text)
	}
	return 0, .None
}

// Reports a second `#unroll` argument: only one amount is allowed.
// Loop violations report `SEM020`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_unroll_arity :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_unroll_arity(&state, span)
	return drained(&state)
}

@(private="package")
emit_unroll_arity :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "#unroll only supports a single argument for the unroll per loop amount", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Keep a single amount argument."})
}

// Reports a named `#unroll` argument, which the reference leaves
// unimplemented. Loop violations report `SEM020`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_unroll_named :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_unroll_named(&state, span)
	return drained(&state)
}

@(private="package")
emit_unroll_named :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "#unroll does not yet support named arguments", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Write a single positional amount."})
}

// Reports `#reverse` over a range header: ranges iterate forward
// only. Loop violations report `SEM020`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_reverse_range :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_reverse_range(&state, span)
	return drained(&state)
}

// Checks one `#unroll` iteration input: only arrays, strings, and
// enums unroll (behind distinct bindings, without pointer
// dereference). Anything else reports at the input with the
// written spelling and the rendered type. Loop violations report
// `SEM020`. Borrows caller diagnostic buffers for the call and
// retains nothing.
@(require_results)
check_unroll_iterable :: proc(artifact: Artifact, iterable: Operand, span: source.Span, iter_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, iterable, description)
	if side_error != .None {
		// The driver answers `nil` with an empty operand, which
		// classification rejects: route it here as untyped nil so
		// the header reports instead of staying silent. Any other
		// classification failure keeps the unchecked path.
		if side_error != .Invalid_Value || iterable.type != 0 || iterable.constant != 0 {
			return state.diagnostics, side_error
		}
		side = Side{class = .Untyped_Nil}
	}
	operand_type := side.type
	if operand_type == 0 {
		// Default-type failures still report: like the loop
		// target, anything uninferable is not unrollable.
		inferred, inferred_error := infer_default_type(artifact, side)
		if inferred_error == .None {
			operand_type = inferred
		}
	}
	allowed := false
	if operand_type != 0 {
		canonical, canonical_error := type_identity(artifact, operand_type)
		if canonical_error != .None {
			return state.diagnostics, canonical_error
		}
		unwrapped, unwrap_ok := unwrap_distinct(artifact, canonical)
		if !unwrap_ok {
			return state.diagnostics, .Invalid_Type
		}
		info, info_error := type_info(artifact, unwrapped)
		if info_error != .None {
			return state.diagnostics, info_error
		}
		#partial switch info.kind {
		case .Array, .String, .Enum:
			allowed = true
		}
	}
	if !allowed {
		emit_unroll_iterable(&state, span, side, iter_spelling, artifact, description, scratch)
	}
	return drained(&state)
}

@(private="package")
emit_unroll_iterable :: proc(state: ^name_check_state, span: source.Span, side: Side, iter_spelling: string, artifact: Artifact, description: target.Description, scratch: mem.Allocator) {
	value := iter_spelling
	if len(value) > 0 {
		out := make([]u8, len(value) + 2, scratch)
		if out == nil {
			state.exhausted = true
			return
		}
		out[0] = '\''
		copy(out[1:], value)
		out[len(out) - 1] = '\''
		value = string(out)
	} else {
		spelled, spelled_ok := cast_value(side, scratch)
		if !spelled_ok {
			state.exhausted = true
			return
		}
		value = spelled
	}
	goal := domain_name(side)
	if side.type != 0 {
		// Member rendering stays primary; the dereference
		// renderer additionally covers bit sets, which member
		// rendering leaves unrenderable.
		if rendered, rendered_ok := render_member_type(artifact, side.type, description, scratch); rendered_ok && len(rendered) > 0 {
			goal = rendered
		} else if deref, deref_ok := render_deref_type(artifact, side.type, description, scratch); deref_ok && len(deref) > 0 {
			goal = deref
		}
	}
	message, message_ok := compose_unroll_iterable(state, value, goal)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Unroll over an array, string, or enum."})
}

@(private="package", require_results)
compose_unroll_iterable :: proc(state: ^name_check_state, value, domain: string) -> (string, bool) {
	before := "Cannot iterate over "
	middle := " of type '"
	between := "' in an '#unroll for' statement"
	need := len(before) + len(value) + len(middle) + len(domain) + len(between)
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
	copy(state.text[at:], between)
	at += len(between)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_reverse_range :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Write an explicit 'for' loop with init, condition, and post for ranges."})
}

// Reports `#reverse` over a map iterable: maps iterate unordered.
// Loop violations report `SEM020`. Unclassifiable types stay silent.
// Borrows caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_reverse_iterable :: proc(artifact: Artifact, type: Type_ID, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	kind, kind_ok := canonical_type_kind(artifact, type)
	if !kind_ok || kind != .Map {
		return 0, .None
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_reverse_map(&state, span)
	return drained(&state)
}

@(private="package")
emit_reverse_map :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "#reverse for is not supported for map types, as maps are unordered", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Iterate maps without '#reverse'."})
}

// SEM021 emitters: switch and branch violations.

// Reports `#partial` over a non-enum value-switch tag: partial
// switches require an enum tag. Unclassifiable tags stay silent.
// Switch violations report `SEM021`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_partial_tag :: proc(artifact: Artifact, type: Type_ID, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	kind, kind_ok := canonical_type_kind(artifact, type)
	if !kind_ok || kind == .Enum {
		return 0, .None
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_partial_tag(&state, span)
	return drained(&state)
}

@(private="package")
emit_partial_tag :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "#partial switch statement can be only used with an enum type", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Switch over an enum type under '#partial'."})
}

// Reports `#partial` over a tagless switch, which has no tag to
// classify. Switch violations report `SEM021`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_partial_tagless :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_partial_tag(&state, span)
	return drained(&state)
}

@(private="package")
emit_case_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string, notes: []string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, notes, "Use a case value of the operand type."})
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
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, head, nil, notes, "Use a case value the operand type can represent."})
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

// SEM021 emitters: type-switch violations.
@(private="package")
emit_type_switch_tag :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Invalid type for this type switch expression, got '", spelling, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Switch on a union-typed value."})
}

@(private="package")
emit_expected_case_type :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Expected a type as a case, got ", spelling, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use a type expression for the case."})
}

@(private="package")
emit_unknown_variant :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Unknown variant type, got '", spelling, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Use one of the union's variant types."})
}

@(private="package")
emit_duplicate_type_case :: proc(state: ^name_check_state, span, prior: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Duplicate type case '", spelling, "'")
	slot, slot_ok := reserve_label(state)
	if !message_ok || !slot_ok {
		state.exhausted = true
		return
	}
	state.labels[slot] = diagnostic.Label{prior, "previous type case"}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, state.labels[slot:slot + 1], nil, "Remove or merge the repeated type case."})
}

@(private="package")
emit_duplicate_nil_case :: proc(state: ^name_check_state, span, prior: source.Span) {
	message, message_ok := compose_message(state, "'nil' case has already been handled previously", "", "")
	slot, slot_ok := reserve_label(state)
	if !message_ok || !slot_ok {
		state.exhausted = true
		return
	}
	state.labels[slot] = diagnostic.Label{prior, " 'nil' was already previously seen"}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, state.labels[slot:slot + 1], nil, "Remove the repeated 'nil' case."})
}

@(private="package")
emit_type_switch_default :: proc(state: ^name_check_state, span: source.Span, slot: int) {
	message, message_ok := compose_message(state, "Multiple default clauses", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, state.labels[slot:slot + 1], nil, "Keep a single default clause."})
}

@(private="package")
emit_type_switch_fallthrough :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'fallthrough' statement not allowed within a type switch statement", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Remove the 'fallthrough'."})
}

// Reports the variants a non-partial type switch leaves uncovered:
// one missing variant names a point at the switch start with the
// partial suggestion, several list each variant in union order.
// Variant lines travel in notes so structured renderers join
// them verbatim.
@(private="package")
emit_unhandled_variants :: proc(state: ^name_check_state, span: source.Span, variants: []Type_ID, cover: []bool, artifact: Artifact, description: target.Description, scratch: mem.Allocator) {
	point := source.Span{span.file, span.start, span.start}
	missing := 0
	for i := 0; i < len(variants); i += 1 {
		if !cover[i] {
			missing += 1
		}
	}
	if missing == 0 {
		return
	}
	if missing == 1 {
		for i := 0; i < len(variants); i += 1 {
			if cover[i] {
				continue
			}
			message, message_ok := compose_message(state, "Unhandled switch case: ", target_spelling(artifact, variants[i], description), "")
			if !message_ok {
				state.exhausted = true
				return
			}
			// Scratch-owned: the backing array escapes into the
			// message and lives as long as the caller's
			// diagnostics, like composed text.
			notes := make([dynamic]string, 0, 1, scratch)
			suggest, suggest_ok := compose_message(state, "\tSuggestion: Was '#partial switch' wanted?", "", "")
			if !suggest_ok {
				state.exhausted = true
				return
			}
			append(&notes, suggest)
			append_message(state, diagnostic.Message{"SEM021", .Error, point, message, nil, notes[:], "List the missing variant or mark the switch '#partial'."})
			return
		}
		return
	}
	message, message_ok := compose_message(state, "Unhandled switch cases:", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message
	// and lives as long as the caller's diagnostics, like
	// composed text.
	notes := make([dynamic]string, 0, missing, scratch)
	for i := 0; i < len(variants); i += 1 {
		if cover[i] {
			continue
		}
		line, line_ok := compose_message(state, "\t", target_spelling(artifact, variants[i], description), "")
		if !line_ok {
			state.exhausted = true
			return
		}
		append(&notes, line)
	}
	append_message(state, diagnostic.Message{"SEM021", .Error, point, message, nil, notes[:], "List each missing variant or mark the switch '#partial'."})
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

// SEM026 emitters: diverging-call unreachable statements.
@(private="package")
emit_diverging_call :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Statements after a diverging procedure call are never executed", "", "")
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

// Reports one `for` post-statement declaration: the post statement
// must be a simple statement. Loop violations report `SEM020`.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_for_post :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'for' statement post statement must be a simple statement", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Assign or call in the post statement instead."})
	return drained(&state)
}

// Reports iteration over a composite literal value: literals
// never iterate, naming the rendered type. Unrenderable types
// stay silent. Loop violations report `SEM020`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_for_type_lit :: proc(artifact: Artifact, type: Type_ID, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	spelling := ""
	if rendered, rendered_ok := render_member_type(artifact, type, description, scratch); rendered_ok && len(rendered) > 0 {
		spelling = rendered
	} else if deref, deref_ok := render_deref_type(artifact, type, description, scratch); deref_ok && len(deref) > 0 {
		spelling = deref
	}
	if len(spelling) == 0 {
		return drained(&state)
	}
	message, message_ok := compose_for_type_lit(&state, spelling)
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, message, nil, nil, "Iterate over a named value instead."})
	return drained(&state)
}

@(private="package", require_results)
compose_for_type_lit :: proc(state: ^name_check_state, spelling: string) -> (string, bool) {
	before := "Cannot iterate over the type '"
	after := "'"
	need := len(before) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one range-loop binding that shadows a visible variable
// over a map or bit-set iterable, where `name in iter` also reads
// as a membership test. Loop violations report `SEM020`. The note
// rides scratch-owned storage like every other single-note
// emitter, since stack-backed slices dangle after return. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_loop_shadow :: proc(name: string, span: source.Span, iter_spelling: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, scratch: mem.Allocator) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	head, head_ok := compose_loop_shadow(&state, name, iter_spelling)
	if !head_ok {
		state.exhausted = true
		return drained(&state)
	}
	note, note_ok := compose_message(&state, "\tSuggestion: Use a different identifier if iteration is wanted, or surround in parentheses if a normal for loop is wanted", "", "")
	if !note_ok {
		state.exhausted = true
		return drained(&state)
	}
	notes, notes_ok := own_note(note, scratch)
	if !notes_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM020", .Error, span, head, nil, notes, "Use a different loop variable name."})
	return drained(&state)
}

@(private="package", require_results)
compose_loop_shadow :: proc(state: ^name_check_state, name, iter: string) -> (string, bool) {
	before := "'"
	middle := "' shadows a previous declaration which might be ambiguous with 'for ("
	between := " in "
	after := ")'"
	need := len(before) + len(name) + len(middle) + len(name) + len(between) + len(iter) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], iter)
	at += len(iter)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one type-switch clause with a binding count other than
// one. Type-switch violations report `SEM021`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_type_switch_bindings :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected 1 name before 'in'", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM021", .Error, span, message, nil, nil, "Name a single binding before 'in'."})
	return drained(&state)
}

// One or-exit operand classification: whether a call's results
// qualify, with the first and last result types when known.
// Uncountable callees answer unknown so callers keep the unchecked
// path; anything outside two results with a boolean (or, unless
// bool_only, nilable) last result answers rejection.
Or_Class :: enum {
	Unknown,
	Reject,
	Qualify,
}

// Classifies one or-exit operand call for `or_else`, `or_return`,
// `or_break`, and `or_continue`. Pure: no diagnostics, no state.
@(require_results)
check_or_class :: proc(artifact: Artifact, callee: Type_ID, bool_only: bool) -> (first, last: Type_ID, class: Or_Class, error: Error) {
	count, count_error := proc_result_count(artifact, callee)
	if count_error != .None {
		return 0, 0, .Unknown, count_error
	}
	if count != 2 {
		return 0, 0, .Reject, .None
	}
	types: [2]Type_ID
	filled, fill_error := proc_result_types(artifact, callee, types[:])
	if fill_error != .None || filled != 2 {
		return 0, 0, .Unknown, fill_error
	}
	canonical, canonical_error := type_identity(artifact, types[1])
	if canonical_error != .None || canonical == 0 {
		return 0, 0, .Unknown, canonical_error
	}
	if types[0] == 0 {
		return 0, 0, .Unknown, .None
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, 0, .Unknown, info_error
	}
	if info.kind == .Boolean {
		return types[0], types[1], .Qualify, .None
	}
	if !bool_only && goal_is_nilable(artifact, canonical) {
		return types[0], types[1], .Qualify, .None
	}
	// Rejected pairs still answer their types: callers quote the
	// last result in the optional-ok diagnostic.
	return types[0], types[1], .Reject, .None
}

// Reports one or-exit operand that is not an optional-ok pair.
// Optional-exit violations report `SEM034`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_optional :: proc(op: string, span: source.Span, got: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_or_optional(&state, op, got)
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Call a procedure with an optional boolean result."})
	return drained(&state)
}

@(private="package", require_results)
compose_or_optional :: proc(state: ^name_check_state, op, got: string) -> (string, bool) {
	before := "'"
	middle := "' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got "
	need := len(before) + len(op) + len(middle) + len(got)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], op)
	at += len(op)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], got)
	at += len(got)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one `or_return` in a procedure without results.
// Optional-exit violations report `SEM034`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_return_void :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'or_return' requires the current procedure to have at least one return value", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Return a value from the procedure instead."})
	return drained(&state)
}

// Reports one `or_return` in a procedure with several unnamed
// results. Optional-exit violations report `SEM034`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_return_named :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Name the procedure results."})
	return drained(&state)
}

// Reports one `or_return` end value that does not convert to the
// single procedure result. Optional-exit violations report `SEM034`.
// The note rides scratch-owned storage like every other
// single-note emitter. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_or_return_end :: proc(span: source.Span, end_spelling, goal_spelling: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, scratch: mem.Allocator) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_or_return_end(&state, end_spelling, goal_spelling)
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	note, note_ok := compose_message(&state, "\tProcedure return value type: ", goal_spelling, "")
	notes, notes_ok := own_note(note, scratch)
	if !note_ok || !notes_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, notes, "Return a value of the result type."})
	return drained(&state)
}

@(private="package", require_results)
compose_or_return_end :: proc(state: ^name_check_state, end_spelling, goal_spelling: string) -> (string, bool) {
	before := "Cannot assign end value of type '"
	middle := "' to '"
	between := "' in 'or_return'"
	need := len(before) + len(end_spelling) + len(middle) + len(goal_spelling) + len(between)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], end_spelling)
	at += len(end_spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], goal_spelling)
	at += len(goal_spelling)
	copy(state.text[at:], between)
	at += len(between)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one `or_return` inside a deferred statement.
// Optional-exit violations report `SEM034`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_return_defer :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'or_return' cannot be used within a defer statement", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Move the 'or_return' out of the deferred statement."})
	return drained(&state)
}

// Reports one `or_break` or `or_continue` inside a deferred
// statement. A labeled branch locates at the label; an unlabeled
// branch locates at the expression. Optional-exit violations report
// `SEM034`. Borrows caller diagnostic buffers and retains nothing.
@(require_results)
check_or_branch_defer :: proc(op: string, labeled: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_or_branch_defer(&state, op, labeled)
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Move the branch out of the deferred statement."})
	return drained(&state)
}

@(private="package", require_results)
compose_or_branch_defer :: proc(state: ^name_check_state, op: string, labeled: bool) -> (string, bool) {
	before := "A labelled '" if labeled else "'"
	after := "' cannot be used within a 'defer'"
	need := len(before) + len(op) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], op)
	at += len(op)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one unlabeled `or_break` or `or_continue` outside its
// construct. Optional-exit violations report `SEM034`. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_branch_contain :: proc(is_continue: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if is_continue {
		message, message_ok := compose_message(&state, "'or_continue' only allowed in non-inline loops", "", "")
		if !message_ok {
			state.exhausted = true
			return drained(&state)
		}
		append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Move the branch into a loop."})
		return drained(&state)
	}
	message, message_ok := compose_message(&state, "'or_break' only allowed in non-inline loops or 'switch' statements", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Move the branch into a loop."})
	return drained(&state)
}

// Reports one `or_continue` naming a switch label. Optional-exit
// violations report `SEM034`. Borrows caller diagnostic buffers for
// the call and retains nothing.
@(require_results)
check_or_continue_switch :: proc(label: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Label '", label, "' can only be used with 'or_break'")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Use 'or_break' for that label."})
	return drained(&state)
}

// Reports one `or_branch` label naming a declared non-label.
// Shares the label rule with branches under `SEM021`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_label_mismatch :: proc(label: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_not_a_label(&state, span, label)
	return drained(&state)
}

// Reports one boolean/pointer `or_else` operand used where a value
// is required: that statement form yields no value. Optional-exit
// violations report `SEM034`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_or_no_value :: proc(span: source.Span, got: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'or_else' does not return a value, value is of type ", got, "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Use an optional pair instead."})
	return drained(&state)
}

// Reports one statement-position `or_else` whose value goes unused.
// Optional-exit violations report `SEM034`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_or_else_unused :: proc(span: source.Span, spelling: string, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expression is not used: '", spelling, "'")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM034", .Error, span, message, nil, nil, "Use the 'or_else' value or drop it."})
	return drained(&state)
}
