package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Cast and transmute checking over resolved operands (see
// cast-checking.md). Casts convert values between domains with
// constant representability enforced; transmutes reinterpret bits
// between equal-sized types and never fold. Construction failures
// return Errors; language violations report SEM013 (cast) and SEM014
// (transmute) into caller buffers. Conversion calls (`T(v)`) check
// through the same cast with driver-supplied source spellings, so
// heads quote the written value while notes quote canonical texts.
// Goal types render nominally (`MyInt`, `Color`) with builtin
// spellings where known and "the operand type" otherwise.

// Casts a value to a resolved target type. Identical types pass
// through; numeric casts convert with constant bounds enforced, bools
// convert only from bools and non-constant integers, strings convert
// only from strings and u8 slices, enums convert through their base,
// distinct bindings convert through their base domain keeping the
// nominal spelling, and pointers convert only through nominal
// `uintptr` (structurally distinct from `uint`, which fails with
// the conversion guidance). Constant results fold when
// representable; everything else answers the target type alone. A
// non-empty spelling quotes the written source value in the head
// (conversion calls); empty spellings quote the canonical value.
@(require_results)
check_cast :: proc(artifact: Artifact, goal: Type_ID, value: Operand, spelling: string, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if goal == 0 {
		return {}, state.diagnostics, .Invalid_Type
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return {}, state.diagnostics, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, state.diagnostics, info_error
	}
	// `nil` converts into `any` without a value to classify; every
	// other nil conversion keeps its own (currently internal)
	// failure path in the owning nil-conversion work.
	if value == (Operand{}) && info.kind == .Any {
		return Operand{type = goal}, drained(&state)
	}
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return {}, state.diagnostics, side_error
	}
	if side.type != 0 {
		equal, equal_error := types_equal(artifact, side.type, canonical)
		if equal_error != .None {
			return {}, state.diagnostics, equal_error
		}
		if equal {
			return Operand{type = goal, constant = side.constant}, drained(&state)
		}
		// Distinct types convert explicitly with their base in both
		// directions: distinct sources toward their base goal and
		// base sources toward their distinct goal conclude cleanly.
		source_base, source_ok := unwrap_distinct(artifact, side.type)
		if source_ok && source_base != 0 {
			base_equal, base_error := types_equal(artifact, source_base, canonical)
			if base_error != .None {
				return {}, state.diagnostics, base_error
			}
			if base_equal {
				return Operand{type = goal, constant = side.constant}, drained(&state)
			}
		}
		goal_base, goal_ok := unwrap_distinct(artifact, canonical)
		if goal_ok && goal_base != 0 {
			base_equal, base_error := types_equal(artifact, side.type, goal_base)
			if base_error != .None {
				return {}, state.diagnostics, base_error
			}
			if base_equal {
				return Operand{type = goal, constant = side.constant}, drained(&state)
			}
		}
	}
	target_name := cast_goal_spelling(artifact, goal, description, scratch)
	shown := spelling
	if len(shown) == 0 {
		shown_value, shown_ok := cast_value(side, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, state.diagnostics, .None
		}
		shown = shown_value
	} else {
		quoted, quoted_ok := quote_cast_spelling(shown, scratch)
		if !quoted_ok {
			state.exhausted = true
			return {}, state.diagnostics, .None
		}
		shown = quoted
	}
	// `any` sources convert only toward `any` goals (handled by the
	// same-type rule above): every other goal fails head-only naming
	// the source `any`, since the dynamic value has no static shape
	// to convert.
	if side.type != 0 {
		source_info, source_error := type_info(artifact, side.type)
		if source_error != .None {
			return {}, state.diagnostics, source_error
		}
		if source_info.kind == .Any {
			message, message_ok := compose_cast_failed(&state, shown, target_name, "any")
			if !message_ok {
				state.exhausted = true
				return {}, state.diagnostics, .None
			}
			append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Convert the value to a compatible type first."})
			return {}, drained(&state)
		}
	}
	switch info.kind {
	case .Integer:
		return cast_to_integer(artifact, goal, info.signed, info.bits, side, target_name, shown, Cast_Note_Rule{mode = .Integer, signed = info.signed, bits = info.bits}, span, description, scratch, &state)
	case .Float:
		return cast_to_float(artifact, goal, info.bits, side, target_name, shown, Cast_Note_Rule{mode = .Float, bits = info.bits}, span, description, scratch, &state)
	case .Boolean:
		return cast_to_boolean(artifact, goal, side, target_name, shown, Cast_Note_Rule{mode = .Bool}, span, scratch, &state)
	case .String:
		return cast_to_string(artifact, goal, side, target_name, shown, Cast_Note_Rule{mode = .String}, span, scratch, &state)
	case .Enum:
		base, base_error := enum_base_info(artifact, info)
		if base_error != .None {
			return {}, state.diagnostics, base_error
		}
		return cast_to_integer(artifact, goal, base.signed, base.bits, side, target_name, shown, Cast_Note_Rule{mode = .Enum, signed = base.signed, bits = base.bits}, span, description, scratch, &state)
	case .Distinct:
		return cast_distinct(artifact, goal, canonical, side, target_name, shown, span, description, scratch, &state)
	case .Pointer, .Multi_Pointer, .Raw_Pointer:
		return cast_to_pointer(artifact, goal, side, target_name, shown, Cast_Note_Rule{}, span, scratch, &state)
	case .Proc:
		if side.type != 0 {
			if kind, kind_ok := canonical_type_kind(artifact, side.type); kind_ok && kind == .Raw_Pointer {
				return Operand{type = goal}, drained(&state)
			}
		}
		emit_cast_failed(&state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
		return {}, drained(&state)
	case .CString:
		return cast_to_cstring(artifact, goal, side, target_name, shown, span, scratch, &state)
	// `any` goals take every value without folding: the runtime
	// box tags the operand, so checking concludes with the goal
	// alone.
	case .Any:
		return Operand{type = goal}, drained(&state)
	case .Void, .Alias, .Poly, .Slice, .Array, .Map, .Struct, .Union, .Bit_Set, .Typeid, .Invalid:
		emit_cast_failed(&state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
		return {}, drained(&state)
	}
	return {}, drained(&state)
}

// Casts toward a distinct binding through its base domain while the
// head and notes keep the nominal spelling: integers take the full
// integer notes, enums the enum notes, floats, booleans, and strings
// theirs, and anything else fails with the nominal cannot note.
// Chained bindings unwrap to the first non-distinct base.
@(private="package", require_results)
cast_distinct :: proc(artifact: Artifact, goal, canonical: Type_ID, side: Side, target_name, shown: string, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	base := canonical
	for i in 0..=8 {
		base_info, base_error := type_info(artifact, base)
		if base_error != .None {
			return {}, state.diagnostics, base_error
		}
		if base_info.kind != .Distinct {
			break
		}
		if base_info.elem_a == 0 {
			return {}, state.diagnostics, .Dangling_Reference
		}
		base = base_info.elem_a
		_ = i
	}
	base_info, base_error := type_info(artifact, base)
	if base_error != .None {
		return {}, state.diagnostics, base_error
	}
	switch base_info.kind {
	case .Integer:
		return cast_to_integer(artifact, goal, base_info.signed, base_info.bits, side, target_name, shown, Cast_Note_Rule{mode = .Integer, signed = base_info.signed, bits = base_info.bits}, span, description, scratch, state)
	case .Float:
		return cast_to_float(artifact, goal, base_info.bits, side, target_name, shown, Cast_Note_Rule{mode = .Float, bits = base_info.bits}, span, description, scratch, state)
	case .Boolean:
		return cast_to_boolean(artifact, goal, side, target_name, shown, Cast_Note_Rule{mode = .Bool}, span, scratch, state)
	case .String:
		return cast_to_string(artifact, goal, side, target_name, shown, Cast_Note_Rule{mode = .String}, span, scratch, state)
	case .Enum:
		enum_base, enum_error := enum_base_info(artifact, base_info)
		if enum_error != .None {
			return {}, state.diagnostics, enum_error
		}
		return cast_to_integer(artifact, goal, enum_base.signed, enum_base.bits, side, target_name, shown, Cast_Note_Rule{mode = .Enum, signed = enum_base.signed, bits = enum_base.bits}, span, description, scratch, state)
	case .Pointer, .Multi_Pointer, .Raw_Pointer:
		return cast_to_pointer(artifact, goal, side, target_name, shown, Cast_Note_Rule{}, span, scratch, state)
	case .Void, .Alias, .Distinct, .Poly, .Slice, .Array, .Map, .Struct, .Union, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Invalid:
		emit_cast_failed(state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
		return {}, drained(state)
	}
	return {}, drained(state)
}

// Reinterprets the bits of a typed value as the target type. Both
// sides need sizes from explicit extents with fat-pointer headers for
// strings, slices, and `any`; mismatched sizes fail in the reference
// spelling naming the written operand and both byte counts, and
// untyped values fail outright. Transmutes never fold.
@(require_results)
check_transmute :: proc(artifact: Artifact, goal: Type_ID, value: Operand, spelling: string, prims: Primitive_Extents, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if goal == 0 {
		return {}, state.diagnostics, .Invalid_Type
	}
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		// The driver sends the empty operand only for `nil`, which
		// the reference reports through the untyped shape naming
		// the written spelling.
		if side_error == .Invalid_Value && value == (Operand{}) {
			emit_transmute_untyped(&state, span, spelling)
			return {}, drained(&state)
		}
		return {}, state.diagnostics, side_error
	}
	if side.type == 0 {
		emit_transmute_untyped(&state, span, side.text)
		return {}, drained(&state)
	}
	shown := spelling
	if len(shown) == 0 {
		shown_value, shown_ok := cast_value(side, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, state.diagnostics, .None
		}
		shown = shown_value
	} else {
		quoted, quoted_ok := quote_cast_spelling(shown, scratch)
		if !quoted_ok {
			state.exhausted = true
			return {}, state.diagnostics, .None
		}
		shown = quoted
	}
	from_size, from_error := transmute_size(artifact, side.type, prims, description)
	if from_error != .None {
		return {}, state.diagnostics, from_error
	}
	to_size, to_error := transmute_size(artifact, goal, prims, description)
	if to_error != .None {
		return {}, state.diagnostics, to_error
	}
	if from_size != to_size {
		emit_transmute_size(&state, span, shown, cast_goal_spelling(artifact, goal, description, scratch), from_size, to_size)
		return {}, drained(&state)
	}
	return Operand{type = goal}, drained(&state)
}

// Casts into an integer (or enum base) of the given signedness and
// width. Integer constants convert with overflow rejected, fractional
// rationals and float bits truncate-fail, booleans fold to 1 and 0,
// and non-constant numerics pass for runtime conversion.
@(private="package", require_results)
cast_to_integer :: proc(artifact: Artifact, goal: Type_ID, signed: bool, bits: u16, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.has_fp {
		return cast_float_bits_to_integer(artifact, goal, side, target_name, shown, rule, span, description, scratch, state)
	}
	if side.type != 0 {
		source, source_error := type_identity(artifact, side.type)
		if source_error != .None {
			return {}, state.diagnostics, source_error
		}
		source_info, source_info_error := type_info(artifact, source)
		if source_info_error != .None {
			return {}, state.diagnostics, source_info_error
		}
		if source_info.kind == .Pointer || source_info.kind == .Raw_Pointer {
			if !signed && bits == UINTPTR_BITS {
				return Operand{type = goal}, drained(state)
			}
			before := state.diagnostics
			emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
			// Only nominal `uintptr` converts from pointers; every
			// other integer goal names the required conversion.
			// Enum and other goal modes keep the head-only shape.
			if rule.mode == .Integer && state.diagnostics > before {
				if !append_cast_uintptr_guidance(state, false, scratch) {
					state.exhausted = true
				}
			}
			return {}, drained(state)
		}
	}
	switch side.class {
	case .Untyped_Int, .Integer, .Enum:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		_, value_error := const_to_integer(side.text, signed, bits, description, scratch)
		if value_error == .Overflow {
			emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
			return {}, drained(state)
		}
		if value_error != .None {
			return {}, state.diagnostics, value_error
		}
		recorded, recorded_error := artifact_constant_integer(artifact, goal, side.text)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	case .Untyped_Float, .Float:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		_, value_error := const_to_integer(side.text, signed, bits, description, scratch)
		if value_error == .Truncates {
			// Truly fractional values render through the truncation
			// renderer with no bound notes.
			rendered, render_error := render_cast_truncation(side.text, scratch)
			if render_error != .None {
				return {}, state.diagnostics, render_error
			}
			emit_cast_truncated(state, span, shown, rendered, side.text, target_name, domain_name(side), rule, false, scratch)
			return {}, drained(state)
		}
		if value_error == .Overflow {
			// Whole pairs (`1500/1` from `1.5e3`) name the reduced
			// integer in truncation form with the integer notes;
			// anything else fails with the cannot shape.
			if whole, whole_error := const_whole_pair(side.text, scratch); whole_error == .None {
				emit_cast_truncated(state, span, shown, whole, side.text, target_name, domain_name(side), rule, true, scratch)
				return {}, drained(state)
			}
			emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
			return {}, drained(state)
		}
		if value_error != .None {
			return {}, state.diagnostics, value_error
		}
		if state.text_used + 32 > len(state.text) {
			state.exhausted = true
			return {}, state.diagnostics, .None
		}
		canonical, canonical_error := const_whole_text(side.text, state.text[state.text_used:state.text_used + 32], scratch)
		if canonical_error != .None {
			return {}, state.diagnostics, canonical_error
		}
		state.text_used += len(canonical)
		recorded, recorded_error := artifact_constant_integer(artifact, goal, canonical)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	case .Untyped_Bool, .Bool:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		digit := "0"
		if side.text == "true" {
			digit = "1"
		}
		recorded, recorded_error := artifact_constant_integer(artifact, goal, digit)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	case .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Casts float-bits constants into an integer target: NaN and infinities
// fail, finite values convert exactly with fractionals rejected. The
// truncation note carries our exact decimal expansion; the reference
// prints unrelated text here (probed), so this shape stays a
// documented delta.
@(private="package", require_results)
cast_float_bits_to_integer :: proc(artifact: Artifact, goal: Type_ID, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = description
	class, _, class_error := const_float_classify(side.fp_bits, side.fp_width)
	if class_error != .None {
		return {}, state.diagnostics, class_error
	}
	if class == .Nan || class == .Inf {
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	}
	decoded := make([]u8, 1024, scratch)
	if decoded == nil {
		state.exhausted = true
		return {}, drained(state)
	}
	text, text_error := float_bits_to_integer(side.fp_bits, side.fp_width, decoded, scratch)
	if text_error == .Truncates {
		exact, exact_ok := convert_value(side, scratch)
		if !exact_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_cast_decoded(state, span, shown, exact, target_name, domain_name(side), scratch)
		return {}, drained(state)
	}
	if text_error != .None {
		return {}, state.diagnostics, text_error
	}
	recorded, recorded_error := artifact_constant_integer(artifact, goal, text)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = goal, constant = recorded}, drained(state)
}

// Casts into a float of the given width. Integers convert exactly,
// rationals round once with overflow rejected, and float bits re-round
// across widths with NaN and infinities preserved. Non-constant
// numerics pass for runtime conversion.
@(private="package", require_results)
cast_to_float :: proc(artifact: Artifact, goal: Type_ID, bits: u16, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.has_fp {
		return cast_float_bits_to_float(artifact, goal, bits, side, target_name, shown, rule, span, description, scratch, state)
	}
	switch side.class {
	case .Untyped_Int, .Untyped_Float, .Integer, .Float, .Enum:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		payload, payload_error := const_to_float(side.text, bits, scratch)
		if payload_error == .Overflow {
			emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
			return {}, drained(state)
		}
		if payload_error != .None {
			return {}, state.diagnostics, payload_error
		}
		recorded, recorded_error := artifact_constant_bits(artifact, goal, bits, payload)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	case .Untyped_Bool, .Bool, .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Re-rounds float bits into a new width, preserving NaN and infinities
// and folding same-width values by copying the payload.
@(private="package", require_results)
cast_float_bits_to_float :: proc(artifact: Artifact, goal: Type_ID, bits: u16, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.fp_width == bits {
		recorded, recorded_error := artifact_constant_bits(artifact, goal, bits, side.fp_bits)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	}
	class, negative, class_error := const_float_classify(side.fp_bits, side.fp_width)
	if class_error != .None {
		return {}, state.diagnostics, class_error
	}
	payload: u64
	if class == .Nan {
		nan, nan_error := const_float_nan(bits)
		if nan_error != .None {
			return {}, state.diagnostics, nan_error
		}
		payload = nan
	} else if class == .Inf {
		inf, inf_error := const_float_inf(negative, bits)
		if inf_error != .None {
			return {}, state.diagnostics, inf_error
		}
		payload = inf
	} else {
		decoded := make([]u8, 1024, scratch)
		if decoded == nil {
			state.exhausted = true
			return {}, drained(state)
		}
		exact, exact_error := const_float_to_rational(side.fp_bits, side.fp_width, decoded, scratch)
		if exact_error != .None {
			return {}, state.diagnostics, exact_error
		}
		rounded, rounded_error := const_to_float(exact, bits, scratch)
		if rounded_error == .Overflow {
			emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
			return {}, drained(state)
		}
		if rounded_error != .None {
			return {}, state.diagnostics, rounded_error
		}
		payload = rounded
	}
	recorded, recorded_error := artifact_constant_bits(artifact, goal, bits, payload)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = goal, constant = recorded}, drained(state)
}

// Casts into a boolean: booleans pass through, non-constant integers
// pass for runtime truth, and integer constants always fail, even 0
// and 1. Everything else fails outright.
@(private="package", require_results)
cast_to_boolean :: proc(artifact: Artifact, goal: Type_ID, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.has_fp {
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	}
	switch side.class {
	case .Untyped_Bool, .Bool:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		recorded, recorded_error := artifact_constant_boolean(artifact, goal, side.text)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	case .Untyped_Int, .Integer, .Enum:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	case .Untyped_Float, .Float, .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Casts into a string: strings pass through and u8 slices convert as
// runtime views. Everything else fails.
@(private="package", require_results)
// Casts toward a string: string values and u8 slices convert,
// cstrings convert at runtime answering the goal, and untyped
// strings record. Every other source fails in the caller's shape.
cast_to_string :: proc(artifact: Artifact, goal: Type_ID, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.class == .Untyped_String || side.class == .String {
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		recorded, recorded_error := artifact_constant_string(artifact, goal, side.text)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	}
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error != .None {
			return {}, state.diagnostics, canonical_error
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind == .CString {
			return Operand{type = goal}, drained(state)
		}
		if info.kind == .Slice {
			element, element_error := type_identity(artifact, info.elem_a)
			if element_error != .None {
				return {}, state.diagnostics, element_error
			}
			element_info, element_info_error := type_info(artifact, element)
			if element_info_error != .None {
				return {}, state.diagnostics, element_info_error
			}
			if element_info.kind == .Integer && !element_info.signed && element_info.bits == 8 {
				return Operand{type = goal}, drained(state)
			}
		}
	}
	emit_cast_failed(state, span, side, shown, target_name, rule, artifact, scratch)
	return {}, drained(state)
}

// Casts toward a cstring: untyped string constants convert,
// recording the constant when it carries text. Every other source
// keeps the established failure shape.
@(private="package", require_results)
cast_to_cstring :: proc(artifact: Artifact, goal: Type_ID, side: Side, target_name, shown: string, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.type != 0 {
		if kind, kind_ok := canonical_type_kind(artifact, side.type); kind_ok && kind == .Raw_Pointer {
			return Operand{type = goal}, drained(state)
		}
	}
	if side.class == .Untyped_String {
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		recorded, recorded_error := artifact_constant_string(artifact, goal, side.text)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = goal, constant = recorded}, drained(state)
	}
	emit_cast_failed(state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
	return {}, drained(state)
}

// Casts `nil` toward a goal: nilable goals (pointers, procedures,
// maps, slices, enums, `any`, `cstring`, and `typeid` through
// their bases) conclude cleanly answering the goal, while every
// other goal fails head-only naming `nil` from `untyped nil`.
// Reports `SEM013`. Borrows caller diagnostic buffers for the call
// and retains nothing.
@(require_results)
check_cast_nil :: proc(artifact: Artifact, goal: Type_ID, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if goal == 0 {
		return {}, state.diagnostics, .Invalid_Type
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return {}, state.diagnostics, canonical_error
	}
	if goal_is_nilable(artifact, canonical) {
		return Operand{type = goal, known_nil = true}, drained(&state)
	}
	base, base_ok := unwrap_distinct(artifact, canonical)
	if info, info_error := type_info(artifact, base); base_ok && info_error == .None && info.kind == .Union {
		target_name := assign_goal_spelling(artifact, goal, "", description, scratch)
		message, ok := compose_convert(&state, "nil", target_name, "untyped nil")
		if !ok { state.exhausted = true; return {}, drained(&state) }
		append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Convert the value to a compatible type."})
		return {}, drained(&state)
	}
	target_name := cast_goal_spelling(artifact, goal, description, scratch)
	shown, shown_ok := quote_cast_spelling("nil", scratch)
	if !shown_ok {
		state.exhausted = true
		return {}, state.diagnostics, .None
	}
	message, message_ok := compose_cast_failed(&state, shown, target_name, "untyped nil")
	if !message_ok {
		state.exhausted = true
		return {}, state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Convert the value to a compatible type first."})
	return {}, drained(&state)
}

// Casts into a pointer: pointers pass through and nominal `uintptr`
// converts. Every other integer fails with the uintptr guidance;
// every other source keeps the head-only shape.
@(private="package", require_results)
cast_to_pointer :: proc(artifact: Artifact, goal: Type_ID, side: Side, target_name, shown: string, rule: Cast_Note_Rule, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = rule
	goal_base, goal_ok := unwrap_distinct(artifact, goal)
	if !goal_ok { return {}, state.diagnostics, .Invalid_Type }
	goal_info, goal_error := type_info(artifact, goal_base)
	if goal_error != .None { return {}, state.diagnostics, goal_error }
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error != .None {
			return {}, state.diagnostics, canonical_error
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind == .Distinct {
			base, base_ok := unwrap_distinct(artifact, canonical)
			if base_ok {
				base_info, base_error := type_info(artifact, base)
				if base_error == .None && (base_info.kind == .Pointer || base_info.kind == .Multi_Pointer || base_info.kind == .Raw_Pointer) {
					return Operand{type = goal}, drained(state)
				}
			}
		}
		if info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Raw_Pointer {
			return Operand{type = goal}, drained(state)
		}
		if (info.kind == .CString || info.kind == .Proc) && goal_info.kind == .Raw_Pointer {
			return Operand{type = goal}, drained(state)
		}
		if info.kind == .Integer && !info.signed && info.bits == UINTPTR_BITS {
			return Operand{type = goal}, drained(state)
		}
		before := state.diagnostics
		emit_cast_failed(state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
		if info.kind == .Integer && goal_info.kind != .Multi_Pointer && state.diagnostics > before {
			if !append_cast_uintptr_guidance(state, true, scratch) {
				state.exhausted = true
			}
		}
		return {}, drained(state)
	}
	before := state.diagnostics
	emit_cast_failed(state, span, side, shown, target_name, Cast_Note_Rule{mode = .Other}, artifact, scratch)
	if side.class == .Untyped_Int && goal_info.kind != .Multi_Pointer && state.diagnostics > before {
		if !append_cast_uintptr_guidance(state, true, scratch) { state.exhausted = true }
	}
	return {}, drained(state)
}

// Appends one `uintptr` conversion-guidance note to the diagnostic
// just emitted: pointer-to-integer failures name the integer
// conversion, integer-to-pointer failures the pointer one. The
// caller guarantees a fresh message; anything else fails closed.
@(private="package")
append_cast_uintptr_guidance :: proc(state: ^name_check_state, to_pointer: bool, scratch: mem.Allocator) -> bool {
	line := "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first"
	if to_pointer {
		line = "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first"
	}
	need := len(line)
	if state.text_used + need > len(state.text) {
		return false
	}
	at := state.text_used
	copy(state.text[at:], line)
	at += len(line)
	state.text_used = at
	previous := state.messages[state.diagnostics - 1].notes
	notes := make([]string, len(previous) + 1, scratch)
	if notes == nil {
		return false
	}
	copy(notes, previous)
	notes[len(previous)] = string(state.text[at - need:at])
	state.messages[state.diagnostics - 1].notes = notes
	return true
}

// Transmute size in bytes: aggregate layout where it exists, explicit
// fat-pointer headers for strings, slices, and `any`, a single
// pointer for maps, cstrings, and typeids. Procedures have no
// agreed size here and fail.
@(private="package", require_results)
transmute_size :: proc(artifact: Artifact, id: Type_ID, prims: Primitive_Extents, description: target.Description) -> (u64, Error) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None {
		return 0, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, info_error
	}
	switch info.kind {
	case .String, .Slice, .Any:
		if prims.pointer_sized.size == 0 {
			return 0, .Invalid_Type
		}
		if prims.pointer_sized.size > max(u64) / 2 {
			return 0, .Overflow
		}
		return 2 * prims.pointer_sized.size, .None
	case .Map, .CString, .Typeid, .Raw_Pointer:
		if prims.pointer_sized.size == 0 {
			return 0, .Invalid_Type
		}
		return prims.pointer_sized.size, .None
	case .Proc, .Void, .Invalid:
		return 0, .Invalid_Kind
	case .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .Pointer, .Multi_Pointer, .Array, .Struct, .Union, .Enum, .Bit_Set:
		size, _, extent_error := type_extent(artifact, canonical, prims, description)
		if extent_error != .None {
			return 0, extent_error
		}
		return size, .None
	}
	return 0, .Invalid_Kind
}

// Diagnostic spelling of a cast target: builtins by name, everything
// else as the operand type.
@(private="package", require_results)
target_spelling :: proc(artifact: Artifact, goal: Type_ID, description: target.Description) -> string {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return "the operand type"
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "the operand type"
	}
	switch info.kind {
	case .Integer:
		if info.bits == UINTPTR_BITS {
			return "uintptr"
		}
		if info.bits == 0 {
			if info.signed {
				return "int"
			}
			return "uint"
		}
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
	case .Enum:
		return "the operand type"
	case .Poly:
		// Bare pooled name without the `$` sigil; drivers render
		// the full spelling, and this fallback borrows the pool.
		name, name_error := poly_name(artifact, canonical)
		if name_error != .None {
			return "the operand type"
		}
		return name
	case .Void, .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Struct, .Union, .Bit_Set, .Proc, .Invalid:
		return "the operand type"
	}
	return "the operand type"
}

// Diagnostic rendering of a cast value: quoted canonical text for
// constants, the bare word value for everything else.
@(private="package", require_results)
cast_value :: proc(side: Side, scratch: mem.Allocator) -> (string, bool) {
	if !side.has_text && !side.has_fp {
		return "value", true
	}
	shown, shown_ok := convert_value(side, scratch)
	if !shown_ok {
		return "", false
	}
	out := make([]u8, len(shown) + 2, scratch)
	if out == nil {
		return "", false
	}
	out[0] = '\''
	copy(out[1:], shown)
	out[len(out) - 1] = '\''
	return string(out), true
}

// Which notes a failed cast carries: integers take the bound,
// negative, and suggestion notes; enums, floats, booleans, strings,
// and other goals take the cannot note alone; pointer crossings
// take the `uintptr` conversion guidance while unsupported paths
// stay head-only.
Cast_Note_Mode :: enum {
	None,
	Integer,
	Enum,
	Float,
	Bool,
	String,
	Other,
}

// Note rule for one failed cast: the goal kind plus the integer
// width facts the bound and suggestion notes need. A zero width
// means the platform integer, resolved at 64 bits.
Cast_Note_Rule :: struct {
	mode:   Cast_Note_Mode,
	signed: bool,
	bits:   u16,
}

// Conversion-call argument-shape violations for the driver:
// missing and extra arguments, a lone `field = value`, and mixed
// positional and named arguments.
Conversion_Arity :: enum {
	Missing,
	Too_Many,
	Named_Field,
	Mixture,
}

// Reports one conversion-call arity violation naming the goal the
// way cast heads do. Construction failures return Errors; language
// violations report SEM013 into caller buffers.
@(require_results)
check_conversion_arity :: proc(artifact: Artifact, goal: Type_ID, arity: Conversion_Arity, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	spelling := cast_goal_spelling(artifact, goal, description, scratch)
	head := ""
	head_ok := false
	help := "Pass exactly one value to convert."
	switch arity {
	case .Missing:
		head, head_ok = compose_message(&state, "Missing argument in conversion to '", spelling, "'")
	case .Too_Many:
		head, head_ok = compose_message(&state, "Too many arguments in conversion to '", spelling, "'")
	case .Named_Field:
		head, head_ok = compose_message(&state, "'field = value' cannot be used in a type conversion", "", "")
		help = "Pass a single positional value to convert."
	case .Mixture:
		head, head_ok = compose_message(&state, "Mixture of 'field = value' and value elements in a type conversion is not allowed", "", "")
		help = "Pass a single positional value to convert."
	}
	if !head_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, head, nil, nil, help})
	return drained(&state)
}

// Reports one `typeid_of` argument violation: arities other than one
// report at the call-end point, while a non-type argument reports at
// the argument span. Construction failures return Errors; language
// violations report SEM013 into caller buffers.
@(require_results)
check_typeid_of_arity :: proc(got: int, point: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if got == 1 {
		return drained(&state)
	}
	digits: [32]u8
	head := ""
	head_ok := false
	if got == 0 {
		head, head_ok = compose_typeid_of_arity(&state, "Too few arguments for 'typeid_of', expected 1, got ", render_u64(u64(got), digits[:]))
	} else {
		head, head_ok = compose_typeid_of_arity(&state, "Too many arguments for 'typeid_of', expected 1, got ", render_u64(u64(got), digits[:]))
	}
	if !head_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, point, head, nil, nil, "Pass exactly one type."})
	return drained(&state)
}

@(private="package", require_results)
compose_typeid_of_arity :: proc(state: ^name_check_state, before, got: string) -> (string, bool) {
	need := len(before) + len(got)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], got)
	at += len(got)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one `type_info_of` call whose argument is neither a
// type nor a typeid value, at the argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_type_info_expected :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a type or typeid for 'type_info_of'", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a type or a typeid value."})
	return drained(&state)
}

// Reports one `typeid_of` call whose argument is not a type, at the
// argument span. Construction failures return Errors; language
// violations report SEM013 into caller buffers.
@(require_results)
check_typeid_of_expected :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a type for 'typeid_of'", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a type to 'typeid_of'."})
	return drained(&state)
}

// Reports one type-query builtin (`size_of`, `align_of`) argument
// violation: arities other than one report at the call-end point
// while a non-type, non-value argument reports at the argument
// span. Construction failures return Errors; language violations
// report SEM013 into caller buffers.
@(require_results)
check_type_query_arity :: proc(name: string, got: int, point: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	digits: [32]u8
	head := ""
	head_ok := false
	if got == 0 {
		head, head_ok = compose_type_query_arity(&state, "Too few arguments for '", name, "', expected 1, got ", render_u64(u64(got), digits[:]))
	} else {
		head, head_ok = compose_type_query_arity(&state, "Too many arguments for '", name, "', expected 1, got ", render_u64(u64(got), digits[:]))
	}
	if !head_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, point, head, nil, nil, "Pass exactly one type or value."})
	return drained(&state)
}

@(private="package", require_results)
compose_type_query_arity :: proc(state: ^name_check_state, before, name, middle, got: string) -> (string, bool) {
	need := len(before) + len(name) + len(middle) + len(got)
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
	copy(state.text[at:], got)
	at += len(got)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one type-query builtin call whose argument is neither a
// type nor a usable value, at the argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_type_query_expected :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a type or value for '", name, "'")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a type or a value with a known layout."})
	return drained(&state)
}

// Reports one builtin query call (`len`, `cap`) whose argument
// has no length or capacity, at the call span. Bit sets suggest
// `card` in the message. Construction failures return Errors;
// language violations report SEM013 into caller buffers.
@(require_results)
check_builtin_unsupported :: proc(name: string, domain: string, card: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_builtin_unsupported(&state, name, domain, card)
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	help := "Pass a sized string, slice, array, or map."
	if name == "cap" {
		help = "Pass a sized array or map."
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, help})
	return drained(&state)
}

@(private="package", require_results)
compose_builtin_unsupported :: proc(state: ^name_check_state, name, domain: string, card: bool) -> (string, bool) {
	before := "' is not supported for '"
	after := "'"
	tail := ""
	if card {
		tail = ", did you mean 'card'?"
	}
	need := len("'") + len(name) + len(before) + len(domain) + len(after) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], "'")
	at += 1
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], domain)
	at += len(domain)
	copy(state.text[at:], after)
	at += len(after)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Renders one `len`/`cap` domain in reference spelling: nominal
// types by definition, structural composites, and bit sets in
// reference form. Anything else fails closed. Scratch-owned.
@(require_results)
render_len_domain :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator) -> (spelling: string, card: bool, ok: bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return "", false, false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false, false
	}
	if info.kind == .Bit_Set {
		rendered, rendered_ok := render_bit_set_source(artifact, canonical, description, scratch)
		if !rendered_ok || len(rendered) == 0 {
			return "", false, false
		}
		return rendered, true, true
	}
	rendered, rendered_ok := render_member_type(artifact, canonical, description, scratch)
	if !rendered_ok || len(rendered) == 0 {
		return "", false, false
	}
	return rendered, false, true
}

// Reports one `offset_of` arity violation: no arguments report the
// missing shape at the closing parenthesis point while any other
// count reports the either-or shape at the first argument span.
// Construction failures return Errors; language violations report
// SEM013 into caller buffers.
@(require_results)
check_offset_of_arity :: proc(got: int, point, first: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	head := ""
	head_ok := false
	span := first
	help := "Pass a struct type and a field name, or a struct value field selection."
	if got == 0 {
		digits: [32]u8
		head, head_ok = compose_offset_arity(&state, "Too few arguments for 'offset_of', expected 1, got ", render_u64(u64(got), digits[:]))
		span = point
		help = "Pass one or two arguments."
	} else {
		head, head_ok = compose_message(&state, "Expected either 1 or 2 arguments to 'offset_of', in the format of 'offset_of(Type, field)', 'offset_of(value.field)'", "", "")
	}
	if !head_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, head, nil, nil, help})
	return drained(&state)
}

// Reports one `offset_of_by_string` arity violation: arities other
// than two report at the call-end point. Construction failures
// return Errors; language violations report SEM013 into caller
// buffers.
@(require_results)
check_offset_by_string_arity :: proc(got: int, point: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	digits: [32]u8
	head := ""
	head_ok := false
	if got < 2 {
		head, head_ok = compose_offset_arity(&state, "Too few arguments for 'offset_of_by_string', expected 2, got ", render_u64(u64(got), digits[:]))
	} else {
		head, head_ok = compose_offset_arity(&state, "Too many arguments for 'offset_of_by_string', expected 2, got ", render_u64(u64(got), digits[:]))
	}
	if !head_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, point, head, nil, nil, "Pass a struct type and a constant field-name string."})
	return drained(&state)
}

@(private="package", require_results)
compose_offset_arity :: proc(state: ^name_check_state, before, got: string) -> (string, bool) {	need := len(before) + len(got)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], got)
	at += len(got)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Composes one `offset_of` head naming the spelling at fault.
// Construction failures answer false so callers stay silent
// instead of guessing.
@(private="package", require_results)
compose_offset_message :: proc(state: ^name_check_state, a, b, c, d, e: string) -> (string, bool) {
	need := len(a) + len(b) + len(c) + len(d) + len(e)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], a)
	at += len(a)
	copy(state.text[at:], b)
	at += len(b)
	copy(state.text[at:], c)
	at += len(c)
	copy(state.text[at:], d)
	at += len(d)
	copy(state.text[at:], e)
	at += len(e)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one single-argument `offset_of` call whose argument is
// not a field selection, at the argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_offset_invalid_expression :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "Invalid expression for 'offset_of', '", spelling, "' is not a selector expression", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a struct value field selection."})
	return drained(&state)
}

// Reports one single-argument `offset_of` call selecting through
// more than one field, at the argument span. Construction failures
// return Errors; language violations report SEM013 into caller
// buffers.
@(require_results)
check_offset_chained :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "Chained expressions are not allowed for 'offset_of', got '", spelling, "'", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Select a single field from a struct value."})
	return drained(&state)
}

// Reports one `offset_of` selection whose base is a type rather
// than a value, at the base span. Construction failures return
// Errors; language violations report SEM013 into caller buffers.
@(require_results)
check_offset_not_expression :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "'", spelling, "' is not an expression but a type", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Select a field from a struct value."})
	return drained(&state)
}

// Reports one parenthesized `offset_of` type argument that is not
// a type, at the parenthesis span. Construction failures return
// Errors; language violations report SEM013 into caller buffers.
@(require_results)
check_offset_expected_type :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a type for 'offset_of'", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a struct type and a field name, or a struct value field selection."})
	return drained(&state)
}

// Reports one `offset_of` type argument that is a non-identifier
// value, at the argument span. Construction failures return
// Errors; language violations report SEM013 into caller buffers.
@(require_results)
check_offset_not_type :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "'", spelling, "' is not a type", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a struct type and a field name, or a struct value field selection."})
	return drained(&state)
}

// Reports one `offset_of` type argument that names a value, at the
// argument span. Construction failures return Errors; language
// violations report SEM013 into caller buffers.
@(require_results)
check_offset_used_as_type :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "'", spelling, "' used as a type when not a type", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a struct type and a field name, or a struct value field selection."})
	return drained(&state)
}

// Reports one `offset_of` field argument that is not a plain
// identifier, at the argument span. Construction failures return
// Errors; language violations report SEM013 into caller buffers.
@(require_results)
check_offset_expected_identifier :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected an identifier for field argument", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Name a field of the struct type."})
	return drained(&state)
}

// Reports one `offset_of_by_string` field argument that is not a
// constant non-empty string, at the argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_offset_expected_string :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a constant (non-empty) string for field argument", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Name a field of the struct type with a constant string."})
	return drained(&state)
}

// Reports one `offset_of` field lookup that resolves no field, at
// the type argument span (or the whole selector for selections).
// Struct lookups suggest close direct-field spellings; anything
// else stays head-only. Construction failures return Errors;
// language violations report SEM013 into caller buffers.
@(require_results)
check_offset_field_missing :: proc(type_spelling, field: string, span: source.Span, artifact: Artifact, suggest: Type_ID, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "'", type_spelling, "' has no field named '", field, "'")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	notes, notes_ok := compose_offset_suggest_notes(&state, artifact, suggest, field, scratch)
	if !notes_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, notes, "Name a field of the struct type."})
	return drained(&state)
}

// Reports one `offset_of` field lookup that reaches its field
// through a pointer, at the pointer argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_offset_embedded :: proc(field, pointer_spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_offset_message(&state, "Field '", field, "' is embedded via a pointer in '", pointer_spelling, "'")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Offset through a pointer with no address to read from."})
	return drained(&state)
}

// One close-field suggestion candidate: the field name, its
// case-insensitive distance to the query, and its declaration
// order for tie-breaking.
@(private="package")
Offset_Candidate :: struct {
	name:     string,
	distance: int,
	order:    int,
}

// Maximum close-field suggestions on one `offset_of` missing-field
// diagnostic; anything more folds into the `... and N more ...`
// tail. Matches the enum suggestion convention.
OFFSET_SUGGEST_SHOWN :: 10

// Builds one `Did you mean?` suggestion list for an `offset_of`
// missing-field diagnostic: direct named fields of the struct in
// declaration order whose case-insensitive edit distance to the
// query is at most two, closest first. A zero suggest type, a
// non-struct type, or no close field answers no notes without
// failing, so those shapes keep the exact head-only diagnostic;
// unreadable artifacts and exhausted buffers answer false. Member
// text composes into the caller's text and the list is
// scratch-owned, living as long as the diagnostics.
@(require_results)
compose_offset_suggest_notes :: proc(state: ^name_check_state, artifact: Artifact, suggest: Type_ID, query: string, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	if suggest == 0 {
		return nil, true
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return nil, false
	}
	unwrapped, unwrap_ok := unwrap_distinct(artifact, suggest)
	if !unwrap_ok || unwrapped == 0 || u64(unwrapped) > u64(len(data.types)) {
		return nil, true
	}
	if data.types[int(unwrapped) - 1].kind != .Struct {
		return nil, true
	}
	members := data.types[int(unwrapped) - 1].members
	found := make([dynamic]Offset_Candidate, 0, 4, scratch)
	if found == nil {
		return nil, false
	}
	order := 0
	for symbol in data.symbols {
		if symbol.scope != members || symbol.kind == .Import_Name {
			continue
		}
		name := member_name(data, symbol)
		order += 1
		if len(name) == 0 || name == "_" {
			continue
		}
		distance, distance_ok := offset_field_distance(query, name, scratch)
		if !distance_ok {
			return nil, false
		}
		if distance > 2 {
			continue
		}
		if append(&found, Offset_Candidate{name = name, distance = distance, order = order}) != 1 {
			return nil, false
		}
	}
	if len(found) == 0 {
		return nil, true
	}
	// Closest first, declaration order breaking ties. The
	// reference order for several candidates is an internal
	// detail this port does not reproduce; see the topic note.
	i := 1
	for i < len(found) {
		j := i
		for j > 0 && (found[j].distance < found[j - 1].distance || (found[j].distance == found[j - 1].distance && found[j].order < found[j - 1].order)) {
			found[j], found[j - 1] = found[j - 1], found[j]
			j -= 1
		}
		i += 1
	}
	shown := min(len(found), OFFSET_SUGGEST_SHOWN)
	out := make([dynamic]string, 0, shown + 2, scratch)
	if out == nil {
		return nil, false
	}
	if append(&out, "\tSuggestion: Did you mean?") != 1 {
		return nil, false
	}
	for shown_index in 0..<shown {
		need := 2 + len(found[shown_index].name)
		if state.text_used + need > len(state.text) {
			return nil, false
		}
		at := state.text_used
		copy(state.text[at:], "\t\t")
		at += 2
		copy(state.text[at:], found[shown_index].name)
		at += len(found[shown_index].name)
		state.text_used = at
		if append(&out, string(state.text[at - need:at])) != 1 {
			return nil, false
		}
	}
	if len(found) > OFFSET_SUGGEST_SHOWN {
		digits: [32]u8
		count := render_u64(u64(len(found) - OFFSET_SUGGEST_SHOWN), digits[:])
		if len(count) == 0 {
			return nil, false
		}
		before := "\t\t... and "
		after := " more ..."
		need := len(before) + len(count) + len(after)
		if state.text_used + need > len(state.text) {
			return nil, false
		}
		at := state.text_used
		copy(state.text[at:], before)
		at += len(before)
		copy(state.text[at:], count)
		at += len(count)
		copy(state.text[at:], after)
		at += len(after)
		state.text_used = at
		if append(&out, string(state.text[at - need:at])) != 1 {
			return nil, false
		}
	}
	return out[:], true
}

// Case-insensitive edit distance between a mistyped field name and
// one candidate, folding ASCII letters so `Foobar` matches
// `foobar`. Byte-oriented; longer names cost scratch rows only,
// and every row frees before return.
@(private="package", require_results)
offset_field_distance :: proc(query, candidate: string, scratch: mem.Allocator) -> (int, bool) {
	previous := make([]int, len(candidate) + 1, scratch)
	if previous == nil {
		return 0, false
	}
	for j in 0..=len(candidate) {
		previous[j] = j
	}
	current := make([]int, len(candidate) + 1, scratch)
	if current == nil {
		return 0, false
	}
	for i in 1..=len(query) {
		current[0] = i
		q := query[i - 1]
		if q >= 'A' && q <= 'Z' {
			q += 'a' - 'A'
		}
		for j in 1..=len(candidate) {
			c := candidate[j - 1]
			if c >= 'A' && c <= 'Z' {
				c += 'a' - 'A'
			}
			cost := 1
			if q == c {
				cost = 0
			}
			substitution := previous[j - 1] + cost
			insertion := current[j - 1] + 1
			deletion := previous[j] + 1
			best := substitution
			if insertion < best {
				best = insertion
			}
			if deletion < best {
				best = deletion
			}
			current[j] = best
		}
		previous, current = current, previous
	}
	return previous[len(candidate)], true
}

// Reports one `field = value` argument to a builtin procedure that
// takes no named arguments, at the whole call when it is the only
// shape present. Construction failures return Errors; language
// violations report SEM013 into caller buffers.
@(require_results)
check_builtin_field_call :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'field = value' calling is not allowed on built-in procedures", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a single positional type or value."})
	return drained(&state)
}

// Reports one `field = value` argument mixed with positional values
// in a builtin call, at the mixing argument span. Construction
// failures return Errors; language violations report SEM013 into
// caller buffers.
@(require_results)
check_builtin_field_mixture :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Mixture of 'field = value' and value elements in a builtin call is not allowed", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	append_message(&state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Pass a single positional type or value."})
	return drained(&state)
}

// Diagnostic spelling of a cast or conversion goal: nominal
// definitions by name (`U`, `Color`, with transparent aliases
// resolved), then structural spellings, then builtins, and the
// operand-type fallback where nothing renders. Scratch-owned,
// living as long as the caller's diagnostics.
@(private="package", require_results)
cast_goal_spelling :: proc(artifact: Artifact, goal: Type_ID, description: target.Description, scratch: mem.Allocator) -> string {
	if nominal, nominal_ok := render_member_nominal(artifact, goal, scratch); nominal_ok {
		return nominal
	}
	if rendered, rendered_ok := render_member_type(artifact, goal, description, scratch); rendered_ok {
		return rendered
	}
	return target_spelling(artifact, goal, description)
}

// Quotes one written source spelling for a cast head.
// Scratch-owned.
@(private="package", require_results)
quote_cast_spelling :: proc(spelling: string, scratch: mem.Allocator) -> (string, bool) {
	out := make([]u8, len(spelling) + 2, scratch)
	if out == nil {
		return "", false
	}
	out[0] = '\''
	copy(out[1:], spelling)
	out[len(out) - 1] = '\''
	return string(out), true
}

// Answers the `~T(N)` suggestion number for a negative integer
// constant toward an unsigned goal: the wrapped magnitude when it
// sits below the maximum, so `-1` toward `u8` suggests `~u8(0)`
// while `-255` stays silent. Anything unparsable or out of range
// fails so the caller keeps the negative note alone.
@(private="package", require_results)
cast_complement_text :: proc(magnitude: string, bits: u16, out: []u8) -> (string, bool) {
	if len(magnitude) == 0 {
		return "", false
	}
	for i in 0..<len(magnitude) {
		if magnitude[i] < '0' || magnitude[i] > '9' {
			return "", false
		}
	}
	nonzero := false
	for i in 0..<len(magnitude) {
		if magnitude[i] != '0' {
			nonzero = true
			break
		}
	}
	if !nonzero {
		return "", false
	}
	width := bits
	if width == 0 || width == UINTPTR_BITS {
		width = 64
	}
	threshold: u64
	if width >= 64 {
		threshold = max(u64) - 1
	} else {
		threshold = (u64(1) << width) - 2
	}
	digits: [32]u8
	limit := render_u64(threshold, digits[:])
	if len(limit) == 0 {
		return "", false
	}
	if len(magnitude) > len(limit) {
		return "", false
	}
	if len(magnitude) == len(limit) && magnitude > limit {
		return "", false
	}
	if len(magnitude) + 1 > len(out) {
		return "", false
	}
	copy(out, magnitude)
	at := len(magnitude) - 1
	for {
		if out[at] > '0' {
			out[at] -= 1
			break
		}
		out[at] = '9'
		if at == 0 {
			return "", false
		}
		at -= 1
	}
	result := string(out[:len(magnitude)])
	if len(result) > 1 && result[0] == '0' {
		result = result[1:]
	}
	return result, true
}

// SEM013 emitters: cast violations with the reference note matrix.
// Heads never carry a trailing period. The cannot note quotes the
// canonical value (fractional rationals toward non-integer goals
// render through the truncation renderer first); integer goals add
// the violated bound, and unsigned integer goals with negative
// constants the negative and suggestion notes. Non-constant sides
// stay head-only.
@(private="package")
emit_cast_failed :: proc(state: ^name_check_state, span: source.Span, side: Side, shown, target_name: string, rule: Cast_Note_Rule, artifact: Artifact, scratch: mem.Allocator) {
	source := domain_name(side)
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error == .None {
			info, info_error := type_info(artifact, canonical)
			if info_error == .None && info.kind == .Integer && info.bits == 0 {
				source = "int" if info.signed else "uint"
			}
		}
	}
	if side.type != 0 {
		if kind, kind_ok := canonical_type_kind(artifact, side.type); kind_ok && kind == .Raw_Pointer {
			source = "rawptr"
		}
	}
	if side.type != 0 {
		if nominal, nominal_ok := render_member_nominal(artifact, side.type, scratch); nominal_ok {
			source = nominal
		}
	}
	message, message_ok := compose_cast_failed(state, shown, target_name, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if rule.mode != .None && (side.has_text || side.has_fp) {
		made, made_ok := compose_cast_notes(state, side, target_name, rule, scratch)
		if !made_ok {
			state.exhausted = true
			return
		}
		notes = made
	}
	append_message(state, diagnostic.Message{"SEM013", .Error, span, message, nil, notes, "Convert the value to a compatible type first."})
}

// Composes the cannot, bound, negative, and suggestion notes for
// one failed cast in reference order. Every line carries its own
// tab and borrows the message pool, so the slice lives as long as
// the caller's diagnostics.
@(private="package", require_results)
compose_cast_notes :: proc(state: ^name_check_state, side: Side, target_name: string, rule: Cast_Note_Rule, scratch: mem.Allocator) -> ([]string, bool) {
	lines := make([dynamic]string, 0, 4, scratch)
	if lines == nil {
		return nil, false
	}
	shown := ""
	if side.has_text && !side.has_fp && rule.mode != .None && is_rational_text(side.text) {
		// Whole pairs (`1500/1` from `1.5e3`) name the reduced
		// integer everywhere; only truly fractional values render
		// through the truncation renderer, and only outside
		// integer goals.
		whole_out := make([]u8, len(side.text) + 1, scratch)
		if whole_out == nil {
			return nil, false
		}
		if whole, whole_error := const_whole_text(side.text, whole_out, scratch); whole_error == .None {
			quoted, quoted_ok := quote_cast_spelling(whole, scratch)
			if !quoted_ok {
				return nil, false
			}
			shown = quoted
		} else if rule.mode != .Integer {
			rendered, render_error := render_cast_truncation(side.text, scratch)
			if render_error != .None {
				return nil, false
			}
			quoted, quoted_ok := quote_cast_spelling(rendered, scratch)
			if !quoted_ok {
				return nil, false
			}
			shown = quoted
		} else {
			canonical, canonical_ok := cast_value(side, scratch)
			if !canonical_ok {
				return nil, false
			}
			shown = canonical
		}
	} else {
		canonical, canonical_ok := cast_value(side, scratch)
		if !canonical_ok {
			return nil, false
		}
		shown = canonical
	}
	cannot_tail, cannot_tail_ok := compose_message(state, " cannot be represented as the type '", target_name, "'")
	cannot_line, cannot_line_ok := compose_message(state, "\t", shown, cannot_tail)
	if !cannot_tail_ok || !cannot_line_ok {
		return nil, false
	}
	append(&lines, cannot_line)
	// Bound notes need a numeric source: strings and other
	// non-integer constants take the cannot note alone.
	if rule.mode == .Integer && side.has_text && !side.has_fp && (side.class == .Untyped_Int || side.class == .Integer) {
		negative := is_negative(side.text)
		magnitude := ""
		if negative {
			magnitude = side.text[1:]
		}
		if !append_cast_bound_notes(state, &lines, negative, magnitude, target_name, rule, scratch) {
			return nil, false
		}
	}
	if len(lines) == 0 {
		return nil, true
	}
	return lines[:], true
}

// Reports one fractional rational with the truncation note, or a
// whole pair the same way plus the integer notes when the goal is
// an integer type. The caller supplies the note text (the reduced
// integer for whole pairs, the truncation rendering otherwise)
// alongside the raw constant text for the non-integer fallback.
@(private="package")
emit_cast_truncated :: proc(state: ^name_check_state, span: source.Span, shown, rendered, text, target_name, source: string, rule: Cast_Note_Rule, whole: bool, scratch: mem.Allocator) {
	message, message_ok := compose_cast_failed(state, shown, target_name, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	lines := make([dynamic]string, 0, 4, scratch)
	if lines == nil {
		state.exhausted = true
		return
	}
	// Non-integer goals never take truncation form: whole pairs
	// and fractions alike fail with the cannot note quoting the
	// rendered text.
	if rule.mode != .Integer {
		shown_text := rendered
		if !whole {
			rendered_text, render_error := render_cast_truncation(text, scratch)
			if render_error != .None {
				state.exhausted = true
				return
			}
			shown_text = rendered_text
		}
		quoted, quoted_ok := quote_cast_spelling(shown_text, scratch)
		tail, tail_ok := compose_message(state, " cannot be represented as the type '", target_name, "'")
		line, line_ok := compose_message(state, "\t", quoted, tail)
		if !quoted_ok || !tail_ok || !line_ok {
			state.exhausted = true
			return
		}
		append(&lines, line)
	} else {
		tail, tail_ok := compose_message(state, " cannot be represented without truncation/rounding as the type '", target_name, "'")
		line, line_ok := compose_message(state, "\t", rendered, tail)
		if !tail_ok || !line_ok {
			state.exhausted = true
			return
		}
		append(&lines, line)
		if whole && rule.mode == .Integer {
			negative := len(rendered) > 0 && rendered[0] == '-'
			magnitude := ""
			if negative {
				magnitude = rendered[1:]
			}
			if !append_cast_bound_notes(state, &lines, negative, magnitude, target_name, rule, scratch) {
				state.exhausted = true
				return
			}
		}
	}
	if len(lines) == 0 {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM013", .Error, span, message, nil, lines[:], "Convert the value to a compatible type first."})
}

// Appends the bound, negative, and suggestion notes for one
// integer goal in reference order: the violated bound (worded as
// the maximum even for the minimum) unless a negative value meets
// an unsigned goal, which takes the negative note with the wrapped
// suggestion when it sits below the maximum instead.
@(private="package", require_results)
append_cast_bound_notes :: proc(state: ^name_check_state, lines: ^[dynamic]string, negative: bool, magnitude, target_name: string, rule: Cast_Note_Rule, scratch: mem.Allocator) -> bool {
	if rule.signed || !negative {
		digits: [32]u8
		bound, bound_ok := render_int_bound(rule.signed, rule.bits, negative, digits[:])
		if !bound_ok {
			return false
		}
		bound_tail, bound_tail_ok := compose_message(state, "' is '", bound, "'")
		bound_head, bound_head_ok := compose_message(state, "The maximum value that can be represented by '", target_name, bound_tail)
		bound_line, bound_line_ok := compose_message(state, "\t", bound_head, "")
		if !bound_tail_ok || !bound_head_ok || !bound_line_ok {
			return false
		}
		append(lines, bound_line)
	}
	if !rule.signed && negative {
		negative_line, negative_line_ok := compose_cast_note_line(state, "A negative value cannot be represented by the unsigned integer type '", target_name, "'")
		if !negative_line_ok {
			return false
		}
		append(lines, negative_line)
		complement: [32]u8
		suggest, suggest_ok := cast_complement_text(magnitude, rule.bits, complement[:])
		if suggest_ok {
			parens, parens_ok := compose_message(state, "(", suggest, ")")
			head, head_ok := compose_message(state, "Suggestion: ~", target_name, parens)
			line, line_ok := compose_message(state, "\t", head, "")
			if !parens_ok || !head_ok || !line_ok {
				return false
			}
			append(lines, line)
		}
	}
	return true
}

// Composes one tabbed note line from three message-pool parts.
@(private="package", require_results)
compose_cast_note_line :: proc(state: ^name_check_state, before, name, after: string) -> (string, bool) {
	inner, inner_ok := compose_message(state, before, name, after)
	if !inner_ok {
		return "", false
	}
	return compose_message(state, "\t", inner, "")
}

// Reports one float-bits constant that truncates toward an integer
// goal with the exact decimal expansion in the truncation note.
@(private="package")
emit_cast_decoded :: proc(state: ^name_check_state, span: source.Span, shown, exact, target_name, source: string, scratch: mem.Allocator) {
	message, message_ok := compose_cast_failed(state, shown, target_name, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	tail, tail_ok := compose_message(state, " cannot be represented without truncation/rounding as the type '", target_name, "'")
	line, line_ok := compose_message(state, "\t", exact, tail)
	if !tail_ok || !line_ok {
		state.exhausted = true
		return
	}
	notes, notes_ok := own_note(line, scratch)
	if !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM013", .Error, span, message, nil, notes, "Convert the value to a compatible type first."})
}

// Answers the reduced integer for a whole rational pair (`1500`
// for `1500/1`); anything else fails, so plain integers and truly
// fractional values keep their own shapes.
@(private="package", require_results)
const_whole_pair :: proc(text: string, scratch: mem.Allocator) -> (string, Error) {
	if !is_rational_text(text) {
		return "", .Truncates
	}
	out := make([]u8, len(text) + 1, scratch)
	if out == nil {
		return "", .Exhausted
	}
	return const_whole_text(text, out, scratch)
}

// Renders one rational constant through the truncation renderer
// into scratch. Fails closed when the renderer does.
@(private="package", require_results)
render_cast_truncation :: proc(text: string, scratch: mem.Allocator) -> (string, Error) {
	out := make([]u8, len(text) + 8, scratch)
	if out == nil {
		return "", .Exhausted
	}
	rendered, render_error := const_render_truncation(text, out)
	if render_error != .None {
		return "", render_error
	}
	return rendered, .None
}

@(private="package", require_results)
compose_cast_failed :: proc(state: ^name_check_state, value, target_name, source: string) -> (string, bool) {
	before := "Cannot cast "
	middle := " as '"
	between := "' from '"
	after := "'"
	need := len(before) + len(value) + len(middle) + len(target_name) + len(between) + len(source) + len(after)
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
	copy(state.text[at:], target_name)
	at += len(target_name)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// SEM014 emitters: transmute violations.
@(private="package")
emit_transmute_untyped :: proc(state: ^name_check_state, span: source.Span, value: string) {
	message, message_ok := compose_message(state, "Cannot transmute untyped expression: '", value, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM014", .Error, span, message, nil, nil, "Give the value a type first."})
}

@(private="package")
emit_transmute_size :: proc(state: ^name_check_state, span: source.Span, shown, target: string, from_size, to_size: u64) {
	small: [32]u8
	large: [32]u8
	from_text := render_u64(from_size, small[:])
	to_text := render_u64(to_size, large[:])
	message, message_ok := compose_transmute_size(state, shown, target, from_text, to_text)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM014", .Error, span, message, nil, nil, ""})
}

@(private="package", require_results)
compose_transmute_size :: proc(state: ^name_check_state, shown, target, from_text, to_text: string) -> (string, bool) {
	before := "Cannot transmute "
	middle := " to '"
	between := "', "
	after := " bytes"
	need := len(before) + len(shown) + len(middle) + len(target) + len(between) + len(from_text) + len(" vs ") + len(to_text) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], shown)
	at += len(shown)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], target)
	at += len(target)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], from_text)
	at += len(from_text)
	copy(state.text[at:], " vs ")
	at += len(" vs ")
	copy(state.text[at:], to_text)
	at += len(to_text)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}
