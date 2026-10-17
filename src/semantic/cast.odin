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
// (transmute) into caller buffers. Result types without names render
// as builtin spellings where known and "the operand type" otherwise.

// Casts a value to a resolved target type. Identical types pass
// through; numeric casts convert with constant bounds enforced, bools
// convert only from bools and non-constant integers, strings convert
// only from strings and u8 slices, enums convert through their base,
// and pointers convert only through unsigned pointer-sized integers
// (structurally: the nominal `uintptr` has no registry yet, so `uint`
// passes too). Constant results fold when representable; everything
// else answers the target type alone.
@(require_results)
check_cast :: proc(artifact: Artifact, goal: Type_ID, value: Operand, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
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
	}
	switch info.kind {
	case .Integer:
		return cast_to_integer(artifact, goal, info.signed, info.bits, side, span, description, scratch, &state)
	case .Float:
		return cast_to_float(artifact, goal, info.bits, side, span, description, scratch, &state)
	case .Boolean:
		return cast_to_boolean(artifact, goal, side, span, scratch, &state)
	case .String:
		return cast_to_string(artifact, goal, side, span, scratch, &state)
	case .Enum:
		base, base_error := enum_base_info(artifact, info)
		if base_error != .None {
			return {}, state.diagnostics, base_error
		}
		return cast_to_integer(artifact, goal, base.signed, base.bits, side, span, description, scratch, &state)
	case .Pointer:
		return cast_to_pointer(artifact, goal, side, span, scratch, &state)
	case .Void, .Alias, .Distinct, .Poly, .Slice, .Array, .Map, .Struct, .Union, .Bit_Set, .Proc, .Invalid:
		emit_cast_failed(&state, span, side, target_spelling(artifact, goal, description), scratch)
		return {}, drained(&state)
	}
	return {}, drained(&state)
}

// Reinterprets the bits of a typed value as the target type. Both
// sides need sizes from explicit extents with fat-pointer headers for
// strings and slices; mismatched sizes fail naming both byte counts,
// and untyped values fail outright. Transmutes never fold.
@(require_results)
check_transmute :: proc(artifact: Artifact, goal: Type_ID, value: Operand, prims: Primitive_Extents, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	_ = scratch
	if goal == 0 {
		return {}, state.diagnostics, .Invalid_Type
	}
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return {}, state.diagnostics, side_error
	}
	if side.type == 0 {
		emit_transmute_untyped(&state, span, side.text)
		return {}, drained(&state)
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
		emit_transmute_size(&state, span, from_size, to_size)
		return {}, drained(&state)
	}
	return Operand{type = goal}, drained(&state)
}

// Casts into an integer (or enum base) of the given signedness and
// width. Integer constants convert with overflow rejected, fractional
// rationals and float bits truncate-fail, booleans fold to 1 and 0,
// and non-constant numerics pass for runtime conversion.
@(private="package", require_results)
cast_to_integer :: proc(artifact: Artifact, goal: Type_ID, signed: bool, bits: u16, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	target_name := target_spelling(artifact, goal, description)
	if side.has_fp {
		return cast_float_bits_to_integer(artifact, goal, side, span, description, scratch, state)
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
		if source_info.kind == .Pointer {
			if !signed && bits == 0 {
				return Operand{type = goal}, drained(state)
			}
			emit_cast_failed(state, span, side, target_name, scratch)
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
			emit_cast_failed(state, span, side, target_name, scratch)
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
		if value_error == .Truncates || value_error == .Overflow {
			emit_cast_failed(state, span, side, target_name, scratch)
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
		emit_cast_failed(state, span, side, target_name, scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Casts float-bits constants into an integer target: NaN and infinities
// fail, finite values convert exactly with fractionals rejected.
@(private="package", require_results)
cast_float_bits_to_integer :: proc(artifact: Artifact, goal: Type_ID, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	target_name := target_spelling(artifact, goal, description)
	class, _, class_error := const_float_classify(side.fp_bits, side.fp_width)
	if class_error != .None {
		return {}, state.diagnostics, class_error
	}
	if class == .Nan || class == .Inf {
		emit_cast_failed(state, span, side, target_name, scratch)
		return {}, drained(state)
	}
	decoded := make([]u8, 1024, scratch)
	if decoded == nil {
		state.exhausted = true
		return {}, drained(state)
	}
	text, text_error := float_bits_to_integer(side.fp_bits, side.fp_width, decoded, scratch)
	if text_error == .Truncates {
		emit_cast_failed(state, span, side, target_name, scratch)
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
cast_to_float :: proc(artifact: Artifact, goal: Type_ID, bits: u16, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	target_name := target_spelling(artifact, goal, description)
	if side.has_fp {
		return cast_float_bits_to_float(artifact, goal, bits, side, span, description, scratch, state)
	}
	switch side.class {
	case .Untyped_Int, .Untyped_Float, .Integer, .Float, .Enum:
		if !side.has_text {
			return Operand{type = goal}, drained(state)
		}
		payload, payload_error := const_to_float(side.text, bits, scratch)
		if payload_error == .Overflow {
			emit_cast_failed(state, span, side, target_name, scratch)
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
		emit_cast_failed(state, span, side, target_name, scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Re-rounds float bits into a new width, preserving NaN and infinities
// and folding same-width values by copying the payload.
@(private="package", require_results)
cast_float_bits_to_float :: proc(artifact: Artifact, goal: Type_ID, bits: u16, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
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
		target_name := target_spelling(artifact, goal, description)
		rounded, rounded_error := const_to_float(exact, bits, scratch)
		if rounded_error == .Overflow {
			emit_cast_failed(state, span, side, target_name, scratch)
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
cast_to_boolean :: proc(artifact: Artifact, goal: Type_ID, side: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.has_fp {
		emit_cast_failed(state, span, side, "bool", scratch)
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
		emit_cast_failed(state, span, side, "bool", scratch)
		return {}, drained(state)
	case .Untyped_Float, .Float, .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		emit_cast_failed(state, span, side, "bool", scratch)
		return {}, drained(state)
	}
	return Operand{type = goal}, drained(state)
}

// Casts into a string: strings pass through and u8 slices convert as
// runtime views. Everything else fails.
@(private="package", require_results)
cast_to_string :: proc(artifact: Artifact, goal: Type_ID, side: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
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
	emit_cast_failed(state, span, side, "string", scratch)
	return {}, drained(state)
}

// Casts into a pointer: pointers pass through and unsigned
// pointer-sized integers convert. Every other integer, including
// signed and explicitly sized ones, fails with the uintptr guidance.
@(private="package", require_results)
cast_to_pointer :: proc(artifact: Artifact, goal: Type_ID, side: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error != .None {
			return {}, state.diagnostics, canonical_error
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind == .Pointer {
			return Operand{type = goal}, drained(state)
		}
		if info.kind == .Integer && !info.signed && info.bits == 0 {
			return Operand{type = goal}, drained(state)
		}
	}
	emit_cast_failed(state, span, side, "the operand type", scratch)
	return {}, drained(state)
}

// Transmute size in bytes: aggregate layout where it exists, explicit
// fat-pointer headers for strings and slices, a single pointer for
// maps. Procedures have no agreed size here and fail.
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
	case .String, .Slice:
		if prims.pointer_sized.size == 0 {
			return 0, .Invalid_Type
		}
		if prims.pointer_sized.size > max(u64) / 2 {
			return 0, .Overflow
		}
		return 2 * prims.pointer_sized.size, .None
	case .Map:
		if prims.pointer_sized.size == 0 {
			return 0, .Invalid_Type
		}
		return prims.pointer_sized.size, .None
	case .Proc, .Void, .Invalid:
		return 0, .Invalid_Kind
	case .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .Pointer, .Array, .Struct, .Union, .Enum, .Bit_Set:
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
		return "bool"
	case .String:
		return "string"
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
	case .Void, .Alias, .Distinct, .Pointer, .Slice, .Array, .Map, .Struct, .Union, .Bit_Set, .Proc, .Invalid:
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

// SEM013 emitters: cast violations.
@(private="package")
emit_cast_failed :: proc(state: ^name_check_state, span: source.Span, side: Side, target_name: string, scratch: mem.Allocator) {
	value, value_ok := cast_value(side, scratch)
	if !value_ok {
		state.exhausted = true
		return
	}
	message, message_ok := compose_cast_failed(state, value, target_name, domain_name(side))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM013", .Error, span, message, nil, nil, "Convert the value to a compatible type first."})
}

@(private="package", require_results)
compose_cast_failed :: proc(state: ^name_check_state, value, target_name, source: string) -> (string, bool) {
	before := "Cannot cast "
	middle := " as '"
	between := "' from '"
	after := "'."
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
	message, message_ok := compose_message(state, "Cannot transmute untyped value '", value, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM014", .Error, span, message, nil, nil, "Give the value a type first."})
}

@(private="package")
emit_transmute_size :: proc(state: ^name_check_state, span: source.Span, from_size, to_size: u64) {
	small: [32]u8
	large: [32]u8
	from_text := render_u64(from_size, small[:])
	to_text := render_u64(to_size, large[:])
	message, message_ok := compose_transmute_size(state, from_text, to_text)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM014", .Error, span, message, nil, nil, "Transmute between equal-sized types."})
}

@(private="package", require_results)
compose_transmute_size :: proc(state: ^name_check_state, from_text, to_text: string) -> (string, bool) {
	before := "Transmuted types must have equal size, got "
	middle := " vs "
	after := " bytes."
	need := len(before) + len(from_text) + len(middle) + len(to_text) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], from_text)
	at += len(from_text)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], to_text)
	at += len(to_text)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}
