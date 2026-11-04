package semantic

import "../diagnostic"
import "../source"
import "../target"
import big "core:math/big"
import "core:mem"

// Expression operator checking: binary and unary operators over
// resolved operands with reference-probed conversion, folding, and
// diagnostic rules (see operator-checking.md). Typed operands never
// convert implicitly; untyped constants convert on use, never to enums.
// Folding is exact: integers through canonical text arithmetic,
// floats through exact rationals rounded once to the target width.
// Construction failures (bad IDs, unknown operators) return Errors;
// language violations report SEM009 (binary) and SEM010 (unary) into
// caller buffers. Result types without names render as builtin spellings
// where known ("u8", "f32", "bool") and "the operand type" otherwise:
// there is no type printer yet, and spans carry the location.

// One operator operand: a canonical type with an optional constant.
// Type 0 marks an untyped constant, which always carries a constant;
// typed operands may or may not be constant. Boolean results can acquire
// any boolean type at a conversion site, including when non-constant.
Operand :: struct {
	type:     Type_ID,
	constant: Constant_ID,
	boolean_result: bool,
	known_nil: bool,
}

Binary_Op :: enum {
	Invalid,
	Add,
	Sub,
	Mul,
	Quo,
	Rem,
	Shl,
	Shr,
	Bit_And,
	Bit_Or,
	Bit_Xor,
	And_Not,
	And,
	Or,
	Eq,
	Ne,
	Lt,
	Le,
	Gt,
	Ge,
}

Unary_Op :: enum {
	Invalid,
	Pos,
	Neg,
	Not,
	Complement,
}

// Which mismatch shape a type clash reports: plain binary wording,
// or the comparison wording naming both operand domains.
Mismatch_Style :: enum {
	Binary,
	Compare,
}

// Operand classification after canonicalization.
Value_Class :: enum {
	Invalid,
	Untyped_Int,
	Untyped_Float,
	Untyped_Bool,
	Untyped_String,
	Integer,
	Float,
	Bool,
	Enum,
	String,
	Bit_Set,
	Other,
	Untyped_Nil,
}

// One classified side: its class, canonical type (0 when untyped),
// the source constant, integer signedness and width (base for enums),
// and its constant shape. Integer, rational, and boolean constants
// contribute canonical text; float-bits contribute payload and width.
Side :: struct {
	class:     Value_Class,
	boolean_result: bool,
	type:      Type_ID,
	constant:  Constant_ID,
	signed:    bool,
	bits:      u16,
	text:      string,
	has_text:  bool,
	fp_bits:   u64,
	fp_width:  u16,
	has_fp:    bool,
}

// Checks a binary expression, recording a folded constant when both
// sides are constant. The boolean type supplies comparison and logical
// results; the span covers the operator for diagnostics.
@(require_results)
check_binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, bool_type: Type_ID, span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	return check_binary_wide(artifact, op, lhs, rhs, bool_type, span, span, span, span, lhs_spelling, rhs_spelling, description, scratch, messages, labels, text)
}

// Checks a binary expression like `check_binary`, with a whole span
// covering the full expression: constant-leading string
// concatenations locate the whole binary, shift failures locate at
// the offending operand, and every other failure keeps the
// operator span.
@(require_results)
check_binary_wide :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, bool_type: Type_ID, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return {}, state.diagnostics, .Invalid_Kind
	}
	if fail := check_bool_type(artifact, bool_type); fail != .None {
		return {}, state.diagnostics, fail
	}
	left, left_error := classify(artifact, lhs, description)
	if left_error != .None {
		return {}, state.diagnostics, left_error
	}
	right, right_error := classify(artifact, rhs, description)
	if right_error != .None {
		return {}, state.diagnostics, right_error
	}
	switch op {
	case .Add, .Sub, .Mul, .Quo:
		return check_arithmetic(artifact, op, left, right, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .Rem:
		return check_remainder(artifact, left, right, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .Shl, .Shr:
		return check_shift(artifact, op, left, right, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .Bit_And, .Bit_Or, .Bit_Xor, .And_Not:
		return check_bitwise(artifact, op, left, right, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .And, .Or:
		return check_logical(artifact, op, left, right, bool_type, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .Eq, .Ne, .Lt, .Le, .Gt, .Ge:
		compared, count, err := check_comparison(artifact, op, left, right, bool_type, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, &state)
		if err == .None && count == 0 { compared.boolean_result = true }
		return compared, count, err
	case .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	return {}, state.diagnostics, .Invalid_Kind
}

// Checks a unary expression, recording a folded constant when possible.
@(require_results)
check_unary :: proc(artifact: Artifact, op: Unary_Op, operand: Operand, span: source.Span, operand_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return {}, state.diagnostics, .Invalid_Kind
	}
	side, side_error := classify(artifact, operand, description)
	if side_error != .None {
		return {}, state.diagnostics, side_error
	}
	switch op {
	case .Pos:
		return check_unary_pos(artifact, side, span, operand_spelling, scratch, &state)
	case .Neg:
		return check_unary_neg(artifact, side, span, operand_spelling, description, scratch, &state)
	case .Not:
		negated, count, err := check_unary_not(artifact, side, span, operand_spelling, description, scratch, &state)
		if err == .None && count == 0 {
			negated.boolean_result = true
			if negated.type != 0 {
				default_type, type_error := artifact_type(artifact, .Boolean)
				if type_error != .None { return {}, count, type_error }
				if negated.constant != 0 {
					constant_text, text_error := constant_text(artifact, negated.constant)
					if text_error != .None { return {}, count, text_error }
					value := "false"
					if constant_text == "true" { value = "true" }
					constant, constant_error := artifact_constant_boolean(artifact, default_type, value)
					if constant_error != .None { return {}, count, constant_error }
					negated.constant = constant
				}
				negated.type = default_type
			}
		}
		return negated, count, err
	case .Complement:
		return check_unary_complement(artifact, side, span, description, scratch, &state)
	case .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	return {}, state.diagnostics, .Invalid_Kind
}

@(private="package", require_results)
check_bool_type :: proc(artifact: Artifact, bool_type: Type_ID) -> Error {
	if bool_type == 0 {
		return .Invalid_Type
	}
	info, info_error := type_info(artifact, bool_type)
	if info_error != .None {
		return info_error
	}
	if info.kind != .Boolean {
		return .Invalid_Kind
	}
	return .None
}

// Classifies one operand: untyped constants by constant kind, typed
// operands by canonical type with base widths for enums.
@(private="package", require_results)
classify :: proc(artifact: Artifact, operand: Operand, description: target.Description) -> (Side, Error) {
	if operand.type == 0 {
		if operand.constant == 0 {
			return {}, .Invalid_Value
		}
		info, info_error := constant_info(artifact, operand.constant)
		if info_error != .None {
			return {}, info_error
		}
		text, text_error := constant_text(artifact, operand.constant)
		if text_error != .None {
			return {}, text_error
		}
		switch info.kind {
		case .Integer:
			return Side{class = .Untyped_Int, constant = operand.constant, text = text, has_text = true}, .None
		case .Rational:
			return Side{class = .Untyped_Float, constant = operand.constant, text = text, has_text = true}, .None
		case .Boolean:
			return Side{class = .Untyped_Bool, constant = operand.constant, text = text, has_text = true, boolean_result = operand.boolean_result}, .None
		case .String:
			return Side{class = .Untyped_String, constant = operand.constant, text = text, has_text = true}, .None
		case .Empty, .Float_Bits, .Array, .Nil:
			return {}, .Invalid_Value
		}
		return {}, .Invalid_Value
	}
	canonical, canonical_error := type_identity(artifact, operand.type)
	if canonical_error != .None {
		return {}, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return {}, info_error
	}
	side := Side{type = canonical, constant = operand.constant, boolean_result = operand.boolean_result}
	switch info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return {}, .Invalid_Kind
	case .Integer:
		width, width_error := integer_width(info, description)
		if width_error != .None {
			return {}, width_error
		}
		side.class = .Integer
		side.signed = info.signed
		side.bits = width
	case .Float:
		side.class = .Float
		side.bits = info.bits
	case .Boolean:
		side.class = .Bool
		side.bits = info.bits
	case .Enum:
		base, base_error := enum_base_info(artifact, info)
		if base_error != .None {
			return {}, base_error
		}
		width, width_error := integer_width(base, description)
		if width_error != .None {
			return {}, width_error
		}
		side.class = .Enum
		side.signed = base.signed
		side.bits = width
	case .String:
		side.class = .String
	case .Bit_Set:
		side.class = .Bit_Set
	case .Void, .Alias, .Distinct, .Poly, .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Matrix, .Struct, .Union, .Proc, .Any, .CString, .Typeid, .Invalid, .Raw_Pointer:
		side.class = .Other
	}
	if operand.constant != 0 {
		constant, constant_error := constant_info(artifact, operand.constant)
		if constant_error != .None {
			return {}, constant_error
		}
		switch constant.kind {
		case .Integer, .Rational, .Boolean, .String:
			text, text_error := constant_text(artifact, operand.constant)
			if text_error != .None {
				return {}, text_error
			}
			side.text, side.has_text = text, true
		case .Float_Bits:
			side.fp_bits, side.fp_width, side.has_fp = constant.payload, constant.float_width, true
		case .Array:
			if side.class != .Other { return {}, .Invalid_Value }
		case .Nil:
			// The type is retained even when no scalar text exists.
		case .Empty:
			return {}, .Invalid_Value
		}
	}
	return side, .None
}

// Base integer info of an enum type for width and signedness.
@(private="package", require_results)
enum_base_info :: proc(artifact: Artifact, info: Type_Info) -> (Type_Info, Error) {
	if info.elem_a == 0 {
		return {}, .Dangling_Reference
	}
	base, base_error := type_info(artifact, info.elem_a)
	if base_error != .None {
		return {}, base_error
	}
	if base.kind != .Integer {
		return {}, .Invalid_Kind
	}
	return base, .None
}

// Unified numeric domain for one arithmetic operation: the result type
// (0 for untyped), the enum owner when the domain is an enum, and the
// integer or float width. Pointer-sized integers keep bits 0 until a
// conversion resolves them against the target description.
Domain :: struct {
	type:      Type_ID,
	enum_type: Type_ID,
	signed:    bool,
	bits:      u16,
	float:     bool,
	float_w:   u16,
}

// Unifies two sides for + - * /: numeric classes with untyped conversion
// on use, never to enums, and no implicit conversion between typed
// values. Booleans and strings convert by typedness instead of
// rejecting up front; only concatenation and comparison fold above.
// Conversion direction is always toward the typed side (or toward
// the right side when both are untyped): the converting side keeps
// its written spelling in the diagnostic head and its own span,
// with the canonical fold after `got`.
@(private="package", require_results)
unify_numeric :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class == .Other || rhs.class == .Other {
		return unify_other(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if lhs.class == .Enum || rhs.class == .Enum {
		return unify_enum(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if (lhs.boolean_result && rhs.class == .String) || (rhs.boolean_result && lhs.class == .String) {
		convert_bool_mixed(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, false
	}
	if is_string_side(lhs) || is_string_side(rhs) {
		if is_string_side(lhs) && is_string_side(rhs) {
			emit_numeric_only(state, span, op)
			return {}, false
		}
		word := lhs
		outsider := rhs
		outsider_spelling := rhs_spelling
		outsider_span := rhs_span
		if is_string_side(rhs) {
			word = rhs
			outsider = lhs
			outsider_spelling = lhs_spelling
			outsider_span = lhs_span
		}
		if word.type == 0 && outsider.type == 0 {
			return unify_untyped(op, lhs, rhs, span, lhs_spelling, lhs_span, scratch, state)
		}
		if outsider.type == 0 {
			shown, shown_ok := binary_shown(outsider_spelling, outsider, scratch)
			folded, folded_ok := convert_value(outsider, scratch)
			if !shown_ok || !folded_ok {
				state.exhausted = true
				return {}, false
			}
			emit_binary_convert(state, outsider_span, shown, assign_source_name(artifact, word, description, scratch), untyped_name(outsider), folded)
			return {}, false
		}
		if word.type == 0 {
			word_spelling := lhs_spelling
			word_span := lhs_span
			if is_string_side(rhs) {
				word_spelling = rhs_spelling
				word_span = rhs_span
			}
			shown, shown_ok := binary_shown(word_spelling, word, scratch)
			folded, folded_ok := convert_value(word, scratch)
			if !shown_ok || !folded_ok {
				state.exhausted = true
				return {}, false
			}
			emit_binary_convert(state, word_span, shown, assign_source_name(artifact, outsider, description, scratch), untyped_name(word), folded)
			return {}, false
		}
		report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
		return {}, false
	}
	if lhs.class == .Bit_Set || rhs.class == .Bit_Set {
		return unify_bit_set(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if is_bool_side(lhs) || is_bool_side(rhs) {
		if is_bool_side(lhs) && is_bool_side(rhs) {
			emit_numeric_only(state, span, op)
			return {}, false
		}
		boolean := lhs
		outsider := rhs
		if is_bool_side(rhs) {
			boolean = rhs
			outsider = lhs
		}
		if boolean.type == 0 && outsider.type == 0 {
			return unify_untyped(op, lhs, rhs, span, lhs_spelling, lhs_span, scratch, state)
		}
		if outsider.class == .Untyped_Bool {
			emit_numeric_only(state, span, op)
			return {}, false
		}
		convert_bool_mixed(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, false
	}
	ltyped := lhs.class == .Integer || lhs.class == .Float
	rtyped := rhs.class == .Integer || rhs.class == .Float
	if !ltyped && !rtyped {
		return unify_untyped(op, lhs, rhs, span, lhs_spelling, lhs_span, scratch, state)
	}
	if ltyped && rtyped {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
			return {}, false
		}
		if lhs.class == .Float {
			return Domain{type = lhs.type, float = true, float_w = lhs.bits}, true
		}
		return Domain{type = lhs.type, signed = lhs.signed, bits = lhs.bits}, true
	}
	typed := lhs
	untyped := rhs
	untyped_spelling := rhs_spelling
	untyped_span := rhs_span
	if !ltyped {
		typed = rhs
		untyped = lhs
		untyped_spelling = lhs_spelling
		untyped_span = lhs_span
	}
	if untyped.class == .Untyped_Bool {
		emit_convert(state, span, untyped.text, domain_name(typed), "untyped bool")
		return {}, false
	}
	if typed.class == .Float {
		if _, float_error := const_to_float(untyped.text, typed.bits, scratch); float_error != .None {
			emit_binary_numeric(state, untyped_span, untyped, untyped_spelling, assign_source_name(artifact, typed, description, scratch), nil, scratch)
			return {}, false
		}
		return Domain{type = typed.type, float = true, float_w = typed.bits}, true
	}
	if _, fit_error := const_to_integer(untyped.text, typed.signed, typed.bits, description, scratch); fit_error != .None {
		goal := assign_source_name(artifact, typed, description, scratch)
		if untyped.class == .Untyped_Float {
			shown, shown_ok := binary_shown(untyped_spelling, untyped, scratch)
			rendered, render_error := render_cast_truncation(untyped.text, scratch)
			if !shown_ok || render_error != .None {
				state.exhausted = true
				return {}, false
			}
			emit_binary_truncated(state, untyped_span, shown, goal, rendered)
			return {}, false
		}
		notes, notes_ok := binary_bound_notes(state, untyped, goal, typed.signed, typed.bits, scratch)
		if !notes_ok {
			state.exhausted = true
			return {}, false
		}
		emit_binary_numeric(state, untyped_span, untyped, untyped_spelling, goal, notes, scratch)
		return {}, false
	}
	return Domain{type = typed.type, signed = typed.signed, bits = typed.bits}, true
}

// Bound, negative, and suggestion notes for one integer goal in
// binary position, following the reference order: the violated
// bound (worded as the maximum even for the minimum) unless a
// negative value meets an unsigned goal, which takes the negative
// note with the wrapped suggestion instead.
@(private="package", require_results)
binary_bound_notes :: proc(state: ^name_check_state, untyped: Side, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	lines := make([dynamic]string, 0, 3, scratch)
	if lines == nil {
		return nil, false
	}
	negative := is_negative(untyped.text)
	magnitude := ""
	if negative {
		magnitude = untyped.text[1:]
	}
	if !append_cast_bound_notes(state, &lines, negative, magnitude, goal, Cast_Note_Rule{mode = .Integer, signed = signed, bits = bits}, scratch) {
		return nil, false
	}
	return lines[:], true
}

// Untyped-only domain: integers stay integers, anything float becomes
// float, and booleans fail conversion to the numeric domain. Failed
// conversions always convert the left side toward the right side's
// domain, keeping the left side's written spelling and span.
@(private="package", require_results)
unify_untyped :: proc(op: Binary_Op, lhs, rhs: Side, span: source.Span, lhs_spelling: string, lhs_span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class != .Untyped_Int && lhs.class != .Untyped_Float && lhs.class != .Untyped_Bool && lhs.class != .Untyped_String {
		emit_undefined(state, span, op)
		return {}, false
	}
	if rhs.class != .Untyped_Int && rhs.class != .Untyped_Float && rhs.class != .Untyped_Bool && rhs.class != .Untyped_String {
		emit_undefined(state, span, op)
		return {}, false
	}
	if lhs.class == .Untyped_String || rhs.class == .Untyped_String {
		shown, shown_ok := binary_shown(lhs_spelling, lhs, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, false
		}
		emit_convert(state, lhs_span, shown, untyped_name(rhs), untyped_name(lhs))
		return {}, false
	}
	if lhs.class == .Untyped_Bool && rhs.class == .Untyped_Bool {
		emit_numeric_only(state, span, op)
		return {}, false
	}
	if lhs.class == .Untyped_Bool || rhs.class == .Untyped_Bool {
		shown, shown_ok := binary_shown(lhs_spelling, lhs, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, false
		}
		emit_convert(state, lhs_span, shown, untyped_name(rhs), untyped_name(lhs))
		return {}, false
	}
	if lhs.class == .Untyped_Float || rhs.class == .Untyped_Float {
		return Domain{float = true}, true
	}
	return Domain{}, true
}

// Untyped kind name for conversion targets: the remaining untyped
// domain names the conversion goal.
@(private="package", require_results)
untyped_name :: proc "contextless" (side: Side) -> string {
	switch side.class {
	case .Untyped_Float:
		return "untyped float"
	case .Untyped_Bool:
		return "untyped bool"
	case .Untyped_String:
		return "untyped string"
	case .Untyped_Nil:
		return "untyped nil"
	case .Untyped_Int, .Integer, .Float, .Bool, .String, .Enum, .Bit_Set, .Other, .Invalid:
		return "untyped integer"
	}
	return "untyped integer"
}

// Whether two types are identical anonymous structs: same
// field sequence with equal names in order and recursively
// equal field types. Named types never match here, even when
// their shapes agree, and field order matters, matching the
// reference. Anything unreadable answers false without findings.
@(private="package", require_results)
anon_structs_equal :: proc(artifact: Artifact, a, b: Type_ID, scratch: mem.Allocator) -> bool {
	equal, equal_error := types_equal(artifact, a, b)
	if equal_error != .None {
		return false
	}
	if equal {
		return true
	}
	acanon, aerror := type_identity(artifact, a)
	if aerror != .None || acanon == 0 {
		return false
	}
	bcanon, berror := type_identity(artifact, b)
	if berror != .None || bcanon == 0 {
		return false
	}
	// Either side naming a definition stays nominal: only two
	// anonymous shapes compare structurally.
	if _, aok := render_member_nominal(artifact, acanon, scratch); aok {
		return false
	}
	if _, bok := render_member_nominal(artifact, bcanon, scratch); bok {
		return false
	}
	return struct_shapes_equal(artifact, acanon, bcanon, 0)
}

// Anonymous unions with unadorned layouts compare by their ordered variants.
@(private="package", require_results)
anon_unions_equal :: proc(artifact: Artifact, a, b: Type_ID, scratch: mem.Allocator) -> bool {
	a_id, a_error := type_identity(artifact, a)
	b_id, b_error := type_identity(artifact, b)
	if a_error != .None || b_error != .None || a_id == 0 || b_id == 0 {return false}
	a_info, ai_error := type_info(artifact, a_id)
	b_info, bi_error := type_info(artifact, b_id)
	if ai_error != .None || bi_error != .None || a_info.kind != .Union || b_info.kind != .Union {return false}
	if _, ok := render_member_nominal(artifact, a_id, scratch); ok {return false}
	if _, ok := render_member_nominal(artifact, b_id, scratch); ok {return false}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false}
	if policy, ok := find_policy(data, a_id); ok && (policy.layout != .Plain || policy.nil_policy != .Tagged || policy.align != 0 || policy.min_field_align != 0 || policy.max_field_align != 0) {return false}
	if policy, ok := find_policy(data, b_id); ok && (policy.layout != .Plain || policy.nil_policy != .Tagged || policy.align != 0 || policy.min_field_align != 0 || policy.max_field_align != 0) {return false}
	for i in 0..<len(data.symbols) {
		left, left_ok := nth_member(data, a_info.members, i)
		right, right_ok := nth_member(data, b_info.members, i)
		if !left_ok || !right_ok {return left_ok == right_ok}
		if member_name(data, left) != "" || member_name(data, right) != "" {return false}
		equal, equal_error := types_equal(artifact, left.type, right.type)
		if equal_error != .None || !equal {return false}
	}
	return false
}

// Whether two canonical struct types hold the same field shape:
// same field count with equal names in declaration order and
// recursively equal field types, ignoring nominal identity.
// Anything unreadable answers false without findings.
@(private="package", require_results)
struct_shapes_equal :: proc(artifact: Artifact, a, b: Type_ID, depth: int) -> bool {
	if depth > 32 {
		return false
	}
	ainfo, ainfo_error := type_info(artifact, a)
	if ainfo_error != .None || ainfo.kind != .Struct {
		return false
	}
	binfo, binfo_error := type_info(artifact, b)
	if binfo_error != .None || binfo.kind != .Struct {
		return false
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return false
	}
	return anon_struct_fields_equal(artifact, data, ainfo.members, binfo.members, depth)
}

// Whether two struct member scopes hold identical anonymous
// shapes: same field count with equal names in declaration
// order and recursively equal types.
@(private="package", require_results)
anon_struct_fields_equal :: proc(artifact: Artifact, data: ^Artifact_Data, amembers, bmembers: Scope_ID, depth: int) -> bool {
	acount := 0
	bcount := 0
	for symbol in data.symbols {
		if symbol.kind != .Variable {
			continue
		}
		if symbol.scope == amembers {
			acount += 1
		} else if symbol.scope == bmembers {
			bcount += 1
		}
	}
	if acount != bcount {
		return false
	}
	return anon_struct_fields_walk(artifact, data, amembers, bmembers, depth, 0)
}

// Walks two member scopes in lockstep declaration order,
// comparing the nth field of each.
@(private="package", require_results)
anon_struct_fields_walk :: proc(artifact: Artifact, data: ^Artifact_Data, amembers, bmembers: Scope_ID, depth, index: int) -> bool {
	afield, aok := nth_member(data, amembers, index)
	bfield, bok := nth_member(data, bmembers, index)
	if !aok && !bok {
		return true
	}
	if !aok || !bok {
		return false
	}
	if member_name(data, afield) != member_name(data, bfield) {
		return false
	}
	if !struct_shapes_equal_field(artifact, afield.type, bfield.type, depth) {
		return false
	}
	return anon_struct_fields_walk(artifact, data, amembers, bmembers, depth, index + 1)
}

// Whether two field types match within one structural shape
// comparison: identical types conclude while two structs
// recurse structurally; anything else answers false.
@(private="package", require_results)
struct_shapes_equal_field :: proc(artifact: Artifact, a, b: Type_ID, depth: int) -> bool {
	equal, equal_error := types_equal(artifact, a, b)
	if equal_error != .None {
		return false
	}
	if equal {
		return true
	}
	acanon, aerror := type_identity(artifact, a)
	if aerror != .None || acanon == 0 {
		return false
	}
	bcanon, berror := type_identity(artifact, b)
	if berror != .None || bcanon == 0 {
		return false
	}
	return struct_shapes_equal(artifact, acanon, bcanon, depth + 1)
}

// Answers the nth variable member of one scope in declaration
// order.
@(private="package", require_results)
nth_member :: proc(data: ^Artifact_Data, scope: Scope_ID, index: int) -> (Symbol, bool) {
	seen := 0
	for symbol in data.symbols {
		if symbol.kind != .Variable || symbol.scope != scope {
			continue
		}
		if seen == index {
			return symbol, true
		}
		seen += 1
	}
	return {}, false
}

// Matrix shape behind transparent aliases and distinct bindings:
// dimensions and element travel with the row, so separately built
// identical shapes compare equal structurally while renderers
// always spell them structurally, never nominally. Reference
// matrix checking is transparent to distinct wrappers: operators,
// indexing, and assignment all see through them.
@(private="package", require_results)
matrix_shape :: proc(artifact: Artifact, id: Type_ID) -> (rows, cols: u64, elem: Type_ID, ok: bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return 0, 0, 0, false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return 0, 0, 0, false
		}
		if info.kind == .Distinct || info.kind == .Alias {
			if info.elem_a == 0 {
				return 0, 0, 0, false
			}
			current = info.elem_a
			continue
		}
		if info.kind != .Matrix {
			return 0, 0, 0, false
		}
		return info.rows, info.cols, info.elem_a, true
	}
	return 0, 0, 0, false
}

// Structural equality of two matrix shapes through distinct
// wrappers: row and column counts match while elements compare
// by type identity. Anything unreadable answers false without
// findings so callers keep their own path.
@(private="package", require_results)
matrix_shapes_equal :: proc(artifact: Artifact, a, b: Type_ID) -> bool {
	arows, acols, aelem, aok := matrix_shape(artifact, a)
	if !aok {
		return false
	}
	brows, bcols, belem, bok := matrix_shape(artifact, b)
	if !bok {
		return false
	}
	if arows != brows || acols != bcols {
		return false
	}
	equal, equal_error := types_equal(artifact, aelem, belem)
	if equal_error != .None {
		return false
	}
	return equal
}

// Whether one untyped integer/float side converts toward one
// matrix element type: float elements take every numeric text
// while integer elements check width and wholeness. Anything
// else stays for the generic conversion path, which reports
// the reference convert shape with the matrix goal.
@(private="package", require_results)
matrix_scalar_fits :: proc(artifact: Artifact, elem: Type_ID, side: Side, description: target.Description, scratch: mem.Allocator) -> bool {
	if side.type != 0 {
		return false
	}
	if side.class != .Untyped_Int && side.class != .Untyped_Float {
		return false
	}
	if !side.has_text || len(side.text) == 0 {
		return false
	}
	elem_canonical, elem_error := type_identity(artifact, elem)
	if elem_error != .None || elem_canonical == 0 {
		return false
	}
	current := elem_canonical
	for _ in 0..=8 {
		elem_info, info_error := type_info(artifact, current)
		if info_error != .None {
			return false
		}
		if elem_info.kind == .Distinct || elem_info.kind == .Alias {
			if elem_info.elem_a == 0 {
				return false
			}
			current = elem_info.elem_a
			continue
		}
		if elem_info.kind == .Float {
			return true
		}
		if elem_info.kind != .Integer {
			return false
		}
		width, width_error := integer_width(elem_info, description)
		if width_error != .None {
			return false
		}
		text := side.text
		if side.class == .Untyped_Float {
			if !is_rational_text(text) {
				return false
			}
			whole := true
			for i in 0..<len(text) {
				if text[i] == '/' {
					whole = false
					break
				}
			}
			if !whole {
				paired, paired_ok := const_unit_pair(text, scratch)
				if !paired_ok {
					return false
				}
				text = paired
			}
			if !is_rational_text(text) {
				slash := -1
				for i in 0..<len(text) {
					if text[i] == '/' {
						slash = i
						break
					}
				}
				if slash < 0 {
					return false
				}
				if text[slash + 1:] != "1" {
					return false
				}
				text = text[:slash]
			}
		}
		_, fit_error := const_to_integer(text, elem_info.signed, width, description, scratch)
		return fit_error == .None
	}
	return false
}

// Element-wise operand kind: fixed matrices and arrays take
// element-wise operators while every other type keeps the
// generic path.
Elementwise_Kind :: enum {
	None,
	Matrix,
	Array,
}

// Answers one side's element-wise shape: matrix dimensions or
// array length with the element type. Distinct wrappers unwrap
// for matrices (reference matrix checking is transparent to
// them) while arrays keep nominal identity.
@(private="package", require_results)
elementwise_shape :: proc(artifact: Artifact, id: Type_ID) -> (kind: Elementwise_Kind, rows, cols: u64, elem: Type_ID) {
	if id == 0 {
		return .None, 0, 0, 0
	}
	mrows, mcols, melem, mok := matrix_shape(artifact, id)
	if mok {
		return .Matrix, mrows, mcols, melem
	}
	count, element, aok := array_shape(artifact, id)
	if aok {
		return .Array, count, 1, element
	}
	return .None, 0, 0, 0
}

// Whether two element-wise shapes take an operator together:
// matrices compare structurally through distinct wrappers
// while arrays keep nominal identity.
@(private="package", require_results)
elementwise_equal :: proc(artifact: Artifact, lkind: Elementwise_Kind, lrows, lcols: u64, lelem: Type_ID, rkind: Elementwise_Kind, rrows, rcols: u64, relem: Type_ID, lhs, rhs: Type_ID) -> bool {
	if lkind != rkind {
		return false
	}
	if lkind == .Matrix {
		return matrix_shapes_equal(artifact, lhs, rhs)
	}
	if lkind == .Array {
		if lrows != rrows {
			return false
		}
		equal, equal_error := types_equal(artifact, lhs, rhs)
		if equal_error != .None {
			return false
		}
		return equal
	}
	return false
}

// Element-wise binary operations over matrix and fixed-array
// sides. Division and remainder never apply to matrices, even
// with scalars; arrays take every arithmetic operator. Addition,
// subtraction, and multiplication take same-shape operands
// (matrix multiplication additionally takes inner-dimension
// matches answering the outer shape) and untyped numeric
// scalars that convert toward the element type; bitwise
// operators additionally require integer elements. Equality
// takes the same pairs and answers the boolean type while
// ordered matrix comparisons take the ordered shape; any other
// typed pairing mismatches (matrix pairings with the matrix
// shape, array pairings in the caller's style). Anything
// without an element-wise side stays for the generic path.
@(private="package", require_results)
unify_matrix :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (done: bool, domain: Domain, ok: bool) {
	lkind, lrows, lcols, lelem := elementwise_shape(artifact, lhs.type)
	rkind, rrows, rcols, relem := elementwise_shape(artifact, rhs.type)
	if lkind == .None && rkind == .None {
		return false, {}, false
	}
	has_matrix := lkind == .Matrix || rkind == .Matrix
	// Division and remainder never apply to matrices.
	if (op == .Quo || op == .Rem) && has_matrix {
		point := source.Span{span.file, span.start, span.start}
		emit_matrix_operator(state, point, op_text(op))
		return true, {}, false
	}
	// Ordered comparisons never apply to matrices: identical
	// shapes take the ordered shape while wider pairings take
	// the compare mismatch. Arrays keep the generic path.
	if has_matrix && (op == .Lt || op == .Le || op == .Gt || op == .Ge) {
		if matrix_shapes_equal(artifact, lhs.type, rhs.type) {
			emit_compare_unordered(state, whole_span, op, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
		} else {
			emit_compare_mismatch(state, whole_span, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
		}
		return true, {}, false
	}
	// Two element-wise sides check shapes: identical shapes
	// take the operator while matrix multiplication with
	// matching inner dimensions answers the outer shape.
	// Matrices compare structurally through distinct wrappers;
	// arrays keep nominal identity.
	if lkind != .None && rkind != .None {
		if elementwise_equal(artifact, lkind, lrows, lcols, lelem, rkind, rrows, rcols, relem, lhs.type, rhs.type) {
			if lkind == .Array {
				kind := array_element_kind(artifact, lelem)
				point := source.Span{span.file, span.start, span.start}
				if op == .Rem && (kind == .Float || kind == .Enum || kind == .Bit_Set || kind == .String || kind == .Pointer || kind == .Struct) {
					emit_integers_only(state, point, "%")
					return true, {}, false
				}
				if (op == .Add || op == .Sub || op == .Mul || op == .Quo) && (kind == .Pointer || kind == .Struct || (kind == .String && op != .Add)) {
					emit_numeric_only(state, point, op)
					return true, {}, false
				}
				if kind == .String && op == .Add && lhs.constant == 0 {
					emit_nonconstant_concat(state, point, false)
					return true, {}, false
				}
				if kind == .Bit_Set && (op == .Mul || op == .Quo) {
					emit_bit_set_operator(state, point, op)
					return true, {}, false
				}
			}
			boolean_array := lkind == .Array && array_boolean_element(artifact, lelem)
			if boolean_array && mismatch != .Compare {
				point := source.Span{span.file, span.start, span.start}
				#partial switch op {
				case .Add, .Sub, .Mul, .Quo:
					emit_numeric_only(state, point, op)
					return true, {}, false
				case .Rem:
					emit_integers_only(state, point, "%")
					return true, {}, false
				case .And_Not:
					emit_bitwise_domain(state, point, op)
					return true, {}, false
				}
			}
			if op == .Bit_And || op == .Bit_Or || op == .Bit_Xor || op == .And_Not {
				allowed := matrix_integer_elem(artifact, lelem)
				if lkind == .Array {
					kind := array_element_kind(artifact, lelem)
					allowed = kind == .Integer || kind == .Boolean || kind == .Enum || kind == .Bit_Set
				}
				if !allowed {
					point := source.Span{span.file, span.start, span.start}
					if lkind == .Array && op == .And_Not {
						emit_bitwise_domain(state, point, op)
					} else {
						emit_matrix_integers(state, point, op_text(op))
					}
					return true, {}, false
				}
			}
			if mismatch == .Compare {
				return true, Domain{type = lhs.type}, true
			}
			return true, Domain{type = lhs.type}, true
		}
		// Matrix multiplication with matching inner dimensions
		// answers the outer shape when the elements agree.
		if lkind == .Matrix && rkind == .Matrix && op == .Mul && lcols == rrows {
			equal_elem, elem_error := types_equal(artifact, lelem, relem)
			if elem_error != .None {
				return true, {}, false
			}
			if equal_elem {
				minted, mint_error := artifact_matrix(artifact, lelem, lrows, rcols)
				if mint_error != .None || minted == 0 {
					return true, {}, false
				}
				return true, Domain{type = minted}, true
			}
		}
		if mismatch == .Compare {
			emit_compare_mismatch(state, whole_span, array_comparison_name(artifact, lhs, description, scratch), array_comparison_name(artifact, rhs, description, scratch))
			return true, {}, false
		}
		if has_matrix {
			emit_matrix_mismatch(state, span, lhs_spelling, op, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
			return true, {}, false
		}
		report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, span, lhs_spelling, rhs_spelling, description, scratch)
		return true, {}, false
	}
	// One element-wise side with an untyped numeric scalar
	// broadcasts when the scalar converts toward the element
	// type.
	ew_side := lhs
	ew_kind := lkind
	ew_elem := lelem
	scalar := rhs
	if rkind != .None {
		ew_side = rhs
		ew_kind = rkind
		ew_elem = relem
		scalar = lhs
	}
	if ew_kind == .Array && array_boolean_element(artifact, ew_elem) {
		leaf, leaf_ok := array_leaf_type(artifact, ew_elem)
		boolean_scalar := scalar.class == .Untyped_Bool || scalar.boolean_result
		if !boolean_scalar && scalar.type != 0 && leaf_ok {
			equal, equal_error := types_equal(artifact, leaf, scalar.type)
			boolean_scalar = equal_error == .None && equal
		}
		if boolean_scalar {
			point := source.Span{span.file, span.start, span.start}
			#partial switch op {
			case .Add, .Sub, .Mul, .Quo:
				emit_numeric_only(state, point, op)
				return true, {}, false
			case .Rem:
				emit_integers_only(state, point, "%")
				return true, {}, false
			case .And_Not:
				emit_bitwise_domain(state, point, op)
				return true, {}, false
			case .Lt, .Le, .Gt, .Ge:
				name := assign_source_name(artifact, ew_side, description, scratch)
				left_name, right_name := name, name
				if scalar.type != 0 && !scalar.boolean_result {
					left_name = assign_source_name(artifact, lhs, description, scratch)
					right_name = assign_source_name(artifact, rhs, description, scratch)
				}
				emit_compare_unordered(state, whole_span, op, left_name, right_name)
				return true, {}, false
			case .Bit_And, .Bit_Or, .Bit_Xor, .Eq, .Ne:
				return true, Domain{type = ew_side.type}, true
			}
		}
	}
	if ew_kind == .Array && scalar.type != 0 && !scalar.boolean_result {
		leaf, leaf_ok := array_leaf_type(artifact, ew_elem)
		kind := array_element_kind(artifact, ew_elem)
		if leaf_ok && (kind == .String || kind == .Pointer || kind == .Struct) {
			equal, equal_error := types_equal(artifact, leaf, scalar.type)
			if equal_error == .None && equal {
				point := source.Span{span.file, span.start, span.start}
				#partial switch op {
				case .Add:
					if kind == .String {
						if lhs.constant == 0 || (rkind == .Array && rhs.constant == 0) {
							emit_nonconstant_concat(state, point, false)
							return true, {}, false
						}
						return true, Domain{type = ew_side.type}, true
					}
					emit_numeric_only(state, point, op)
					return true, {}, false
				case .Sub, .Mul, .Quo:
					emit_numeric_only(state, point, op)
					return true, {}, false
				case .Rem:
					emit_integers_only(state, point, "%")
					return true, {}, false
				case .Bit_And, .Bit_Or, .Bit_Xor, .And_Not:
					if op == .And_Not {emit_bitwise_domain(state, point, op)} else {emit_matrix_integers(state, point, op_text(op))}
					return true, {}, false
				case .Eq, .Ne:
					if kind != .Struct {return true, Domain{type = ew_side.type}, true}
				}
			}
		}
		if leaf_ok && (kind == .Enum || kind == .Bit_Set) {
			equal, equal_error := types_equal(artifact, leaf, scalar.type)
			if equal_error == .None && equal {
				point := source.Span{span.file, span.start, span.start}
				#partial switch op {
				case .Rem:
					emit_integers_only(state, point, "%")
					return true, {}, false
				case .Mul, .Quo:
					if kind == .Bit_Set {
						emit_bit_set_operator(state, point, op)
						return true, {}, false
					}
					return true, Domain{type = ew_side.type}, true
				case .Add, .Sub, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .Eq, .Ne:
					return true, Domain{type = ew_side.type}, true
				}
			}
		}
		if leaf_ok && (kind == .Integer || kind == .Float) {
			equal, equal_error := types_equal(artifact, leaf, scalar.type)
			if equal_error == .None && equal {
				point := source.Span{span.file, span.start, span.start}
				#partial switch op {
				case .Rem:
					if kind == .Float {
						emit_integers_only(state, point, "%")
						return true, {}, false
					}
					return true, Domain{type = ew_side.type}, true
				case .Bit_And, .Bit_Or, .Bit_Xor, .And_Not:
					if kind == .Float {
						if op == .And_Not {
							emit_bitwise_domain(state, point, op)
						} else {
							emit_matrix_integers(state, point, op_text(op))
						}
						return true, {}, false
					}
					return true, Domain{type = ew_side.type}, true
				case .Lt, .Le, .Gt, .Ge:
					emit_compare_unordered(state, whole_span, op, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
					return true, {}, false
				case .Add, .Sub, .Mul, .Quo, .Eq, .Ne:
					return true, Domain{type = ew_side.type}, true
				}
			}
		}
	}
	if ew_kind == .Array && scalar.class == .Untyped_String && array_element_kind(artifact, ew_elem) == .String {
		point := source.Span{span.file, span.start, span.start}
		#partial switch op {
		case .Add:
			if lkind != .Array || lhs.constant == 0 {
				emit_nonconstant_concat(state, point, false)
				return true, {}, false
			}
			return true, Domain{type = ew_side.type}, true
		case .Sub, .Mul, .Quo:
			emit_numeric_only(state, point, op)
			return true, {}, false
		case .Rem:
			emit_integers_only(state, point, "%")
			return true, {}, false
		case .Bit_And, .Bit_Or, .Bit_Xor, .And_Not:
			if op == .And_Not {emit_bitwise_domain(state, point, op)} else {emit_matrix_integers(state, point, op_text(op))}
			return true, {}, false
		case .Eq, .Ne:
			return true, Domain{type = ew_side.type}, true
		case .Lt, .Le, .Gt, .Ge:
			name := assign_source_name(artifact, ew_side, description, scratch)
			emit_compare_unordered(state, whole_span, op, name, name)
			return true, {}, false
		}
	}
	scalar_elem := ew_elem
	if ew_kind == .Array {
		if leaf, leaf_ok := array_leaf_type(artifact, ew_elem); leaf_ok {scalar_elem = leaf}
	}
	if scalar.type == 0 && (scalar.class == .Untyped_Int || scalar.class == .Untyped_Float) && matrix_scalar_fits(artifact, scalar_elem, scalar, description, scratch) {
		if ew_kind == .Array && array_element_kind(artifact, scalar_elem) == .Float {
			base, base_ok := unwrap_distinct(artifact, scalar_elem)
			if !base_ok {return false, {}, false}
			info, info_error := type_info(artifact, base)
			if info_error != .None {return false, {}, false}
			_, convert_error := const_to_float(scalar.text, info.bits, scratch)
			if convert_error == .Overflow {
				return false, {}, false
			}
			if convert_error != .None {
				state.exhausted = true
				return true, {}, false
			}
		}
		if ew_kind == .Array && (op == .Lt || op == .Le || op == .Gt || op == .Ge) {
			name := assign_source_name(artifact, ew_side, description, scratch)
			emit_compare_unordered(state, whole_span, op, name, name)
			return true, {}, false
		}
		if ew_kind == .Array && op == .Rem && array_element_kind(artifact, scalar_elem) == .Float {
			point := source.Span{span.file, span.start, span.start}
			emit_integers_only(state, point, "%")
			return true, {}, false
		}
		if op == .Bit_And || op == .Bit_Or || op == .Bit_Xor || op == .And_Not {
			if !matrix_integer_elem(artifact, scalar_elem) {
				point := source.Span{span.file, span.start, span.start}
				if ew_kind == .Array && op == .And_Not {
					emit_bitwise_domain(state, point, op)
				} else {
					emit_matrix_integers(state, point, op_text(op))
				}
				return true, {}, false
			}
		}
		if mismatch == .Compare {
			return true, Domain{type = ew_side.type}, true
		}
		return true, Domain{type = ew_side.type}, true
	}
	// One element-wise side with any other typed side mismatches:
	// matrix pairings take the matrix shape naming the left
	// spelling while array pairings keep the caller's style.
	if scalar.type != 0 {
		if mismatch == .Compare {
			emit_compare_mismatch(state, whole_span, array_comparison_name(artifact, lhs, description, scratch), array_comparison_name(artifact, rhs, description, scratch))
			return true, {}, false
		}
		if has_matrix {
			emit_matrix_mismatch(state, span, lhs_spelling, op, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
			return true, {}, false
		}
		report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, span, lhs_spelling, rhs_spelling, description, scratch)
		return true, {}, false
	}
	return false, {}, false
}

// Render array comparison operands structurally when the scalar-oriented
// source renderer cannot spell their composite element types.
@(private="package", require_results)
array_comparison_name :: proc(artifact: Artifact, side: Side, description: target.Description, scratch: mem.Allocator) -> string {
	if is_array_side(artifact, side) {
		_, element, shape_ok := array_shape(artifact, side.type)
		if shape_ok {
			leaf, leaf_ok := array_leaf_type(artifact, element)
			if leaf_ok {
				kind, kind_ok := canonical_type_kind(artifact, leaf)
				if kind_ok && kind == .Union {
					if rendered, ok := array_ordered_name(artifact, side.type, description, scratch, 0); ok {return rendered}
				}
			}
		}
	}
	name := assign_source_name(artifact, side, description, scratch)
	if name == "the operand type" && is_array_side(artifact, side) {
		if rendered, ok := render_member_type(artifact, side.type, description, scratch); ok {return rendered}
	}
	return name
}

// Ordered array comparisons preserve a named union element instead of
// expanding its variants. Nested arrays retain their structural dimensions.
@(private="package", require_results)
array_ordered_name :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if depth > 32 {return "", false}
	canonical, identity_error := type_identity(artifact, id)
	if identity_error != .None {return "", false}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {return "", false}
	if info.kind == .Union {
		if nominal, ok := render_member_nominal(artifact, canonical, scratch); ok {return nominal, true}
	}
	if info.kind == .Bit_Set {return render_bit_set_source(artifact, canonical, description, scratch)}
	if info.kind != .Array {return render_member_type(artifact, canonical, description, scratch)}
	element, element_ok := array_ordered_name(artifact, info.elem_a, description, scratch, depth + 1)
	if !element_ok {return "", false}
	digits: [24]u8
	count := render_u64(info.count, digits[:])
	if len(count) == 0 {return "", false}
	out := make([]u8, 2 + len(count) + len(element), scratch)
	if out == nil {return "", false}
	at := copy(out, "[")
	at += copy(out[at:], count)
	at += copy(out[at:], "]")
	at += copy(out[at:], element)
	return string(out[:at]), true
}

@(private="package", require_results)
array_has_any_leaf :: proc(artifact: Artifact, side: Side) -> bool {
	_, element, ok := array_shape(artifact, side.type)
	if !ok {return false}
	leaf, leaf_ok := array_leaf_type(artifact, element)
	if !leaf_ok {return false}
	kind, kind_ok := canonical_type_kind(artifact, leaf)
	return kind_ok && kind == .Any
}

@(private="package", require_results)
side_is_any :: proc(artifact: Artifact, side: Side) -> bool {
	kind, ok := canonical_type_kind(artifact, side.type)
	return ok && kind == .Any
}

@(private="package", require_results)
union_contains_type :: proc(artifact: Artifact, union_type, value_type: Type_ID) -> (bool, Error) {
	base, base_ok := unwrap_distinct(artifact, union_type)
	if !base_ok {return false, .Invalid_Type}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return false, info_error}
	if info.kind != .Union {return false, .None}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false, data_error}
	for member in data.symbols {
		if member.scope != info.members || member.kind != .Variable || member_name(data, member) != "" {continue}
		equal, equal_error := types_equal(artifact, member.type, value_type)
		if equal_error != .None {return false, equal_error}
		if equal {return true, .None}
	}
	return false, .None
}

// Selects the unique best union variant for an untyped comparison operand.
@(private="package", require_results)
union_untyped_variant :: proc(artifact: Artifact, union_type: Type_ID, value: Side, description: target.Description, scratch: mem.Allocator) -> (Type_ID, Error) {
	base, base_ok := unwrap_distinct(artifact, union_type)
	if !base_ok {return 0, .Invalid_Type}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return 0, info_error}
	if info.kind != .Union {return 0, .None}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return 0, data_error}
	best: Type_ID
	best_score := max(int)
	tied := false
	for member in data.symbols {
		if member.scope != info.members || member.kind != .Variable || member_name(data, member) != "" {continue}
		trial, trial_error := convert_argument(artifact, data, member.type, value, description, scratch, true)
		if trial_error != .None {return 0, trial_error}
		if trial.kind != .Fits {continue}
		score := trial.score
		if value.class == .Untyped_Bool {
			candidate, candidate_error := type_identity(artifact, member.type)
			if candidate_error != .None {return 0, candidate_error}
			base_candidate, candidate_ok := unwrap_distinct(artifact, candidate)
			if !candidate_ok {return 0, .Invalid_Type}
			candidate_info, candidate_info_error := type_info(artifact, base_candidate)
			if candidate_info_error != .None {return 0, candidate_info_error}
			if candidate_info.kind == .Boolean && candidate_info.bits != 0 {score += 1}
		}
		if score < best_score {
			best, best_score, tied = member.type, score, false
		} else if score == best_score {
			tied = true
		}
	}
	return (0 if tied else best), .None
}

@(private="package", require_results)
compare_union_notes :: proc(state: ^name_check_state, artifact: Artifact, goal: string, variants: []Type_ID, ambiguous: bool, description: target.Description, scratch: mem.Allocator) -> ([]string, bool) {
	spellings := make([]string, len(variants), scratch)
	if len(variants) > 0 && spellings == nil {return nil, false}
	for variant, i in variants {
		spellings[i] = target_spelling(artifact, variant, description)
		if spellings[i] == "the operand type" {
			spellings[i] = compare_pair_name(artifact, Side{type = variant}, description, scratch)
		}
	}
	header, header_ok := compose_union_header(state, goal, ambiguous)
	list, list_ok := compose_union_list(state, spellings)
	if !header_ok || !list_ok {return nil, false}
	notes := make([]string, 2, scratch)
	if notes == nil {return nil, false}
	notes[0], notes[1] = header, list
	return notes, true
}

// Follows fixed-array elements and named wrappers to the scalar domain
// without changing nominal identity of the outer array.
@(private="package", require_results)
array_leaf_type :: proc(artifact: Artifact, elem: Type_ID) -> (Type_ID, bool) {
	current := elem
	for _ in 0..=64 {
		base, ok := unwrap_distinct(artifact, current)
		if !ok {return 0, false}
		info, err := type_info(artifact, base)
		if err != .None {return 0, false}
		if info.kind != .Array {return current, true}
		current = info.elem_a
	}
	return 0, false
}

@(private="package", require_results)
array_element_kind :: proc(artifact: Artifact, elem: Type_ID) -> Type_Kind {
	leaf, ok := array_leaf_type(artifact, elem)
	if !ok {return .Invalid}
	base, base_ok := unwrap_distinct(artifact, leaf)
	if !base_ok {return .Invalid}
	info, err := type_info(artifact, base)
	if err != .None {return .Invalid}
	return info.kind
}

@(private="package", require_results)
array_boolean_element :: proc(artifact: Artifact, elem: Type_ID) -> bool {
	return array_element_kind(artifact, elem) == .Boolean
}

// Whether one matrix element type is an integer, seeing
// through transparent aliases and distinct bindings.
@(private="package", require_results)
matrix_integer_elem :: proc(artifact: Artifact, elem: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, elem)
	if canonical_error != .None || canonical == 0 {
		return false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return false
		}
		if info.kind == .Distinct || info.kind == .Alias {
			if info.elem_a == 0 {
				return false
			}
			current = info.elem_a
			continue
		}
		return info.kind == .Integer
	}
	return false
}

// SEM009 emitters: matrix operator violations.
@(private="package")
emit_matrix_mismatch :: proc(state: ^name_check_state, span: source.Span, lhs_spelling: string, op: Binary_Op, lhs_name, rhs_name: string) {
	message, message_ok := compose_matrix_mismatch(state, lhs_spelling, op_text(op), lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Convert one side to the other's type explicitly."})
}

@(private="package", require_results)
compose_matrix_mismatch :: proc(state: ^name_check_state, lhs_spelling, symbol, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Mismatched types in binary matrix expression '"
	middle := "' for operator '"
	between := "' : '"
	and := "' vs '"
	after := "'"
	need := len(before) + len(lhs_spelling) + len(middle) + len(symbol) + len(between) + len(lhs_name) + len(and) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], lhs_spelling)
	at += len(lhs_spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], symbol)
	at += len(symbol)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], and)
	at += len(and)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_matrix_operator :: proc(state: ^name_check_state, point: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is not allowed with matrix types")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Use matrix addition, subtraction, or multiplication."})
}

@(private="package")
emit_matrix_integers :: proc(state: ^name_check_state, point: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers, booleans, or bit sets")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Use an integer matrix."})
}

// Aggregate and nominal operands: an untyped side converts toward
// the typed goal naming its declared spelling at the converting
// span, same-typed pairs fold equality and take the operator's
// domain error under addition, and every other valid typed pairing
// mismatches in the caller's style. Anything unmapped keeps the
// legacy undefined.
@(private="package", require_results)
unify_other :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	// Matrix operands check through the matrix entry before the
	// generic aggregate path: operators, scalar broadcast, and
	// shape mismatches take the reference matrix shapes.
	if done, domain, ok := unify_matrix(artifact, op, mismatch, lhs, rhs, span, whole_span, lhs_spelling, rhs_spelling, description, scratch, state); done {
		return domain, ok
	}
	typed := lhs
	untyped := rhs
	untyped_spelling := rhs_spelling
	untyped_span := rhs_span
	if lhs.type == 0 && rhs.type != 0 {
		typed = rhs
		untyped = lhs
		untyped_spelling = lhs_spelling
		untyped_span = lhs_span
	}
	// `cstring` against an untyped string literal concludes
	// cleanly under comparison: the reference accepts `s == "lit"`,
	// `s != "lit"`, and `s < "lit"` with no diagnostic.
	// Arithmetic keeps the conversion below (`s + "x"` takes its
	// own concatenation shape at the arithmetic call site), so
	// only the compare style concludes here.
	if mismatch == .Compare && typed.type != 0 && untyped.type == 0 && typed.class == .Other && untyped.class == .Untyped_String {
		if kind, kind_ok := canonical_type_kind(artifact, typed.type); kind_ok && kind == .CString {
			return Domain{type = typed.type}, true
		}
	}
	if typed.type != 0 && untyped.type == 0 && typed.class == .Other {
		shown, shown_ok := binary_shown(untyped_spelling, untyped, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, false
		}
		// `any` and raw-pointer goals take the binary got-shape for
		// every untyped class; distinct boolean goals take it for
		// numeric constants. The reference reports `Cannot convert '1' to
		// 'any' from 'untyped integer', got 1` at the literal span
		// for equality, order, and arithmetic alike. Fractional
		// rationals fold through the truncation renderer (`got
		// 3.0/2`), matching the numeric conversion pair form.
		boolean_numeric := is_boolean_goal(artifact, typed.type) && (untyped.class == .Untyped_Int || untyped.class == .Untyped_Float)
		if kind, kind_ok := canonical_type_kind(artifact, typed.type); boolean_numeric || (kind_ok && (kind == .Any || kind == .Raw_Pointer)) {
			folded := untyped.text
			if untyped.class == .Untyped_Float {
				rendered, render_error := render_cast_truncation(untyped.text, scratch)
				if render_error != .None {
					state.exhausted = true
					return {}, false
				}
				folded = rendered
			} else {
				value, value_ok := convert_value(untyped, scratch)
				if !value_ok {
					state.exhausted = true
					return {}, false
				}
				folded = value
			}
			emit_binary_convert_hint(state, untyped_span, shown, assign_source_name(artifact, typed, description, scratch), untyped_name(untyped), folded, boolean_numeric && untyped_zero_boolean_goal(artifact, typed.type, untyped))
			return {}, false
		}
		emit_convert(state, untyped_span, shown, assign_source_name(artifact, typed, description, scratch), untyped_name(untyped))
		return {}, false
	}
	if lhs.type != 0 && rhs.type != 0 && lhs.class == .Other && rhs.class == .Other {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error == .None && !equal {
			// Identical anonymous structs compare structurally
			// while every other pairing keeps nominal identity.
			equal = anon_structs_equal(artifact, lhs.type, rhs.type, scratch)
		}
		if equal_error == .None && equal {
			if op == .Eq || op == .Ne {
				return Domain{type = lhs.type}, true
			}
			if op == .Add || op == .Sub || op == .Mul || op == .Quo || op == .Rem {
				emit_numeric_only(state, span, op)
				return {}, false
			}
		} else if equal_error == .None {
			report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
			return {}, false
		}
	}
	if lhs.type != 0 && rhs.type != 0 && lhs.class != .Invalid && rhs.class != .Invalid {
		report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
		return {}, false
	}
	emit_undefined(state, span, op)
	return {}, false
}

// Enum unification: both sides the same enum stay in it; untyped
// values convert toward the named goal and typed outsiders
// mismatch in the caller's style.
@(private="package", require_results)
// Whether one canonical constant text is zero: integer texts
// compare literally while rationals test the numerator (zero takes
// the unit denominator by construction).
zero_constant_text :: proc "contextless" (text: string) -> bool {
	for i in 0..<len(text) {
		if text[i] == '/' {
			return text[:i] == "0"
		}
	}
	return text == "0"
}

@(private="package", require_results)
unify_enum :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class == .Enum && rhs.class == .Enum {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
			return {}, false
		}
		return Domain{type = lhs.type, enum_type = lhs.type, signed = lhs.signed, bits = lhs.bits}, true
	}
	bad := rhs
	bad_spelling := rhs_spelling
	bad_span := rhs_span
	if rhs.class == .Enum {
		bad = lhs
		bad_spelling = lhs_spelling
		bad_span = lhs_span
	}
	if bad.type == 0 {
		shown, shown_ok := binary_shown(bad_spelling, bad, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, false
		}
		goal := lhs
		if rhs.class == .Enum {
			goal = rhs
		}
		head, head_ok := compose_convert(state, shown, assign_source_name(artifact, goal, description, scratch), untyped_name(bad))
		if !head_ok {
			state.exhausted = true
			return {}, false
		}
		// A zero value converting to an enum suggests `nil`,
		// matching the reference in binary and builtin position.
		// Strings keep the plain shape: their texts are content,
		// not values.
		if (bad.class == .Untyped_Int || bad.class == .Untyped_Float) && bad.has_text && zero_constant_text(bad.text) {
			head, head_ok = compose_message(state, head, " - Did you want 'nil'?", "")
			if !head_ok {
				state.exhausted = true
				return {}, false
			}
		}
		append_message(state, diagnostic.Message{"SEM009", .Error, bad_span, head, nil, nil, "Convert the value to the operand type explicitly."})
		return {}, false
	}
	report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
	return {}, false
}

// Bit-set unification: same-typed pairs in comparisons conclude
// before this runs, so both bit sets here either mismatch or meet
// under arithmetic; untyped values convert toward the structural
// goal and typed outsiders mismatch in the caller's style, exactly
// like enums. Same-typed pairs under `+` and `-` conclude cleanly
// answering the set while `*` and `/` take the dedicated bit-set
// shape; every other arithmetic pairing keeps the legacy
// undefined shape, and the clean domain folds nothing downstream
// since bit-set sides never carry text.
@(private="package", require_results)
unify_bit_set :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class == .Bit_Set && rhs.class == .Bit_Set {
		if mismatch == .Compare {
			equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
			if equal_error == .None && equal {
				return Domain{type = lhs.type}, true
			}
		} else {
			// Same-typed pairs under `+` and `-` conclude cleanly
			// answering the set; `*` and `/` take the dedicated
			// bit-set shape at the operator span. Mixed sets
			// mismatch in the caller's style under every
			// arithmetic operator; only unprovable pairings keep
			// the legacy undefined shape. Bit-set sides never
			// carry text, so the domain folds nothing downstream.
			if op == .Add || op == .Sub {
				equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
				if equal_error == .None && equal {
					return Domain{type = lhs.type}, true
				}
			}
			if op == .Mul || op == .Quo {
				equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
				if equal_error == .None && equal {
					emit_bit_set_operator(state, span, op)
					return {}, false
				}
			}
			equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
			if equal_error == .None && !equal {
				report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
				return {}, false
			}
			emit_undefined(state, span, op)
			return {}, false
		}
	}
	bad := rhs
	bad_spelling := rhs_spelling
	bad_span := rhs_span
	if rhs.class == .Bit_Set {
		bad = lhs
		bad_spelling = lhs_spelling
		bad_span = lhs_span
	}
	if bad.type == 0 {
		shown, shown_ok := binary_shown(bad_spelling, bad, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, false
		}
		goal := lhs
		if rhs.class == .Bit_Set {
			goal = rhs
		}
		emit_convert(state, bad_span, shown, assign_source_name(artifact, goal, description, scratch), untyped_name(bad))
		return {}, false
	}
	report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
	return {}, false
}

// Rendered domain name for diagnostics: builtin spellings where known,
// "the operand type" where a printer would be needed.
@(private="package", require_results)
domain_name :: proc "contextless" (side: Side) -> string {
	if side.boolean_result { return "untyped bool" }
	switch side.class {
	case .Untyped_Int:
		return "untyped integer"
	case .Untyped_Float:
		return "untyped float"
	case .Untyped_Bool:
		return "untyped bool"
	case .Untyped_String:
		return "untyped string"
	case .Untyped_Nil:
		return "untyped nil"
	case .Integer:
		return integer_name(side.signed, side.bits)
	case .Float:
		switch side.bits {
		case 16:
			return "f16"
		case 32:
			return "f32"
		case 64:
			return "f64"
		}
		return "the operand type"
	case .Bool:
		return boolean_name(side.bits)
	case .String:
		return "string"
	case .Enum, .Bit_Set, .Other, .Invalid:
		return "the operand type"
	}
	return "the operand type"
}

// Rendered source-domain name for typed-assign diagnostics: a value
// whose canonical type is a generic integer keeps its declared
// `int`/`uint` spelling instead of the target-resolved width that
// classification records, a procedure value renders its signature
// from the parameter/result scopes, an array value renders its
// count and element, and a pointer value renders its `^` element.
// Aliases resolve through type identity; nominal types and
// anything unrenderable keep the domain_name rendering, so
// distinct and enum sources are unchanged. Procedure, array, and
// pointer renderings are scratch-owned and live as long as the
// caller's diagnostics.
@(private="package", require_results)
boolean_name :: proc "contextless" (bits: u16) -> string {
	switch bits {
	case 8: return "b8"
	case 16: return "b16"
	case 32: return "b32"
	case 64: return "b64"
	case: return "bool"
	}
}

@(private="package", require_results)
assign_source_name :: proc(artifact: Artifact, side: Side, description: target.Description, scratch: mem.Allocator) -> string {
	if side.boolean_result { return "untyped bool" }
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error == .None {
			info, info_error := type_info(artifact, canonical)
			if info_error == .None && info.kind == .Boolean {
				return boolean_name(info.bits)
			}
			if info_error == .None && info.kind == .Integer && (info.bits == 0 || info.bits == UINTPTR_BITS) {
				return integer_name(info.signed, info.bits)
			}
			if info_error == .None && (info.kind == .Pointer || info.kind == .Multi_Pointer) {
				if rendered, rendered_ok := render_member_type(artifact, canonical, description, scratch); rendered_ok {
					return rendered
				}
			}
			if info_error == .None && info.kind == .Proc {
				if nominal, nominal_ok := render_member_nominal(artifact, canonical, scratch); nominal_ok {
					return nominal
				}
				if rendered, rendered_ok := render_proc_source(artifact, info, description, scratch, 0); rendered_ok {
					return rendered
				}
			}
			if info_error == .None && info.kind == .Array {
				if rendered, rendered_ok := render_array_source(artifact, canonical, scratch, 0); rendered_ok {
					return rendered
				}
			}
			// Bit-set goals render structurally: the reference names
			// `bit_set[E]` even through an alias, so the element keeps
			// its nominal spelling while the set itself never does.
			if info_error == .None && info.kind == .Bit_Set {
				if rendered, rendered_ok := render_bit_set_source(artifact, canonical, description, scratch); rendered_ok {
					return rendered
				}
			}
			if info_error == .None {
				#partial switch info.kind {
				case .Struct, .Enum, .Map, .Slice, .Matrix, .Distinct, .Union, .Any, .CString, .Typeid, .Raw_Pointer:
					if rendered, rendered_ok := render_member_type(artifact, canonical, description, scratch); rendered_ok {
						return rendered
					}
				}
			}
		}
	}
	return domain_name(side)
}

// Renders one anonymous struct type in reference spelling:
// `struct {` with declaration-order `name: type` fields joined
// by commas, blank names as `_`, nested types rendered
// structurally. Nominal structs never reach here; the caller
// tries the nominal spelling first. Anything unreadable fails
// closed with a diagnostic-only depth guard.
@(private="package", require_results)
render_member_struct :: proc(artifact: Artifact, info: Type_Info, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if depth > 32 || info.kind != .Struct {
		return "", false
	}
	if info.retained_struct && info.retained_soa {return "", false}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	fields := make([dynamic]Render_Field, 0, 8, scratch)
	if fields == nil {
		return "", false
	}
	packed := info.retained_struct && info.retained_struct_packed
	raw_union := info.retained_struct && info.retained_struct_raw_union
	all_or_none := info.retained_struct && info.retained_struct_all_or_none
	simple := info.retained_struct && info.retained_struct_simple
	align_digits: [24]u8
	align_text := ""
	if info.retained_struct && info.retained_struct_align != 0 {
		align_text = render_u64(info.retained_struct_align, align_digits[:])
		if align_text == "" {return "", false}
	}
	total := len("struct {") + len("}")
	if packed {total += len(" #packed")}
	if raw_union {total += len(" #raw_union")}
	if align_text != "" {total += len(" #align ") + len(align_text)}
	if all_or_none {total += len(" #all_or_none")}
	if simple {total += len(" #simple")}
	field_count := 0
	for symbol in data.symbols {
		if symbol.scope == info.members && symbol.kind == .Variable {field_count += 1}
	}
	if field_count > 16 {
		count_digits: [24]u8
		count_text := render_u64(u64(field_count), count_digits[:])
		if count_text == "" {return "", false}
		out := make([]u8, total + len(count_text) + len(" fields..."), scratch)
		if out == nil {return "", false}
		at := copy(out, "struct")
		if packed {at += copy(out[at:], " #packed")}
		if raw_union {at += copy(out[at:], " #raw_union")}
		if align_text != "" {
			at += copy(out[at:], " #align ")
			at += copy(out[at:], align_text)
		}
		if all_or_none {at += copy(out[at:], " #all_or_none")}
		if simple {at += copy(out[at:], " #simple")}
		at += copy(out[at:], " {")
		at += copy(out[at:], count_text)
		at += copy(out[at:], " fields...}")
		return string(out[:at]), true
	}
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {
			continue
		}
		name := member_name(data, symbol)
		if len(name) == 0 {
			name = "_"
		}
		name_copy := make([]u8, len(name), scratch)
		if name_copy == nil {
			return "", false
		}
		copy(name_copy, name)
		rendered, rendered_ok := render_member_depth(artifact, symbol.type, description, scratch, depth + 1)
		if !rendered_ok {
			return "", false
		}
		if len(fields) > 0 {
			total += len(", ")
		}
		total += len(name_copy) + len(": ") + len(rendered)
		if append(&fields, Render_Field{name = string(name_copy), type = rendered}) != 1 {
			return "", false
		}
	}
	out := make([]u8, total, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "struct")
	if packed {at += copy(out[at:], " #packed")}
	if raw_union {at += copy(out[at:], " #raw_union")}
	if align_text != "" {
		at += copy(out[at:], " #align ")
		at += copy(out[at:], align_text)
	}
	if all_or_none {at += copy(out[at:], " #all_or_none")}
	if simple {at += copy(out[at:], " #simple")}
	at += copy(out[at:], " {")
	for field, i in fields {
		if i > 0 {
			at += copy(out[at:], ", ")
		}
		at += copy(out[at:], field.name)
		at += copy(out[at:], ": ")
		at += copy(out[at:], field.type)
	}
	at += copy(out[at:], "}")
	return string(out[:at]), true
}

// One rendered struct field for the structural struct spelling.
@(private="package")
Render_Field :: struct {
	name: string,
	type: string,
}

// Renders one array type in reference spelling: `[<count>]<element>`
// over scratch-owned text. Integers, floats, booleans, strings, and
// named variables spell as they do in the scalar renderings;
// nested arrays recurse with a diagnostic-only depth guard, and
// anything else fails closed to the domain fallback.
@(private="package", require_results)
render_array_source :: proc(artifact: Artifact, id: Type_ID, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if depth > 32 {
		return "", false
	}
	info, info_error := type_info(artifact, id)
	if info_error != .None || info.kind != .Array {
		return "", false
	}
	element, element_ok := render_array_element(artifact, info.elem_a, scratch, depth)
	if !element_ok {
		return "", false
	}
	digits: [24]u8
	count_text := render_u64(info.count, digits[:])
	if len(count_text) == 0 {
		return "", false
	}
	out := make([]u8, 2 + len(count_text) + len(element), scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "[")
	at += copy(out[at:], count_text)
	at += copy(out[at:], "]")
	at += copy(out[at:], element)
	return string(out[:at]), true
}

// Renders one array element for source names: scalars reuse the
// member spelling, nested arrays recurse, and named variables
// borrow the pool name. Nominal and composite elements stay
// outside source names and fail.
@(private="package", require_results)
render_array_element :: proc(artifact: Artifact, id: Type_ID, scratch: mem.Allocator, depth: int) -> (string, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false
	}
	switch info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return "", false
	case .Array:
		return render_array_source(artifact, canonical, scratch, depth + 1)
	case .Poly:
		name, name_error := poly_name(artifact, canonical)
		if name_error != .None {
			return "", false
		}
		return name, true
	case .Boolean, .Integer, .Float, .String:
		return proc_source_element(artifact, canonical)
	case .Invalid, .Void, .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice, .Map, .Matrix, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return "", false
	}
	return "", false
}

// Renders one bit-set type in reference spelling:
// `bit_set[Elem]` with the element's nominal spelling, plus
// `; Backing` with the backing's nominal spelling when the
// set carries an explicit backing. Range forms (no element)
// and unreadable names fail closed to the caller's fallback.
// Scratch owns the rendered text for the call.
@(private="package", require_results)
render_bit_set_source :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth := 0) -> (string, bool) {
	if depth > 32 {return "", false}
	info, info_error := type_info(artifact, id)
	if info_error != .None || info.kind != .Bit_Set {
		return "", false
	}
	if info.retained_bit_set_range {
		lower_digits, upper_digits: [21]u8
		lower := render_i64(info.retained_bit_set_lower, lower_digits[:])
		upper := render_i64(info.retained_bit_set_upper, upper_digits[:])
		if lower == "" || upper == "" {return "", false}
		backing := ""
		if info.elem_b != 0 {
			backed, backed_ok := render_member_depth(artifact, info.elem_b, description, scratch, depth + 1)
			if !backed_ok {return "", false}
			backing = backed
		}
		if len(backing) > max(int) - len("bit_set[..=; ]") - len(lower) - len(upper) {return "", false}
		need := len("bit_set[..=]") + len(lower) + len(upper)
		if backing != "" {need += len("; ") + len(backing)}
		out := make([]u8, need, scratch)
		if out == nil {return "", false}
		at := copy(out, "bit_set[")
		at += copy(out[at:], lower)
		at += copy(out[at:], "..=")
		at += copy(out[at:], upper)
		if backing != "" {
			at += copy(out[at:], "; ")
			at += copy(out[at:], backing)
		}
		at += copy(out[at:], "]")
		return string(out[:at]), true
	}
	if info.elem_a == 0 {
		return render_bit_set_range(artifact, id, info, description, scratch)
	}
	element: string
	element_ok: bool
	if info.retained_bit_set {
		element, element_ok = render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
	} else {
		element, element_ok = render_member_nominal(artifact, info.elem_a, scratch)
	}
	if !element_ok {
		return "", false
	}
	backing := ""
	if info.elem_b != 0 {
		backed: string
		backed_ok: bool
		if info.retained_bit_set {
			backed, backed_ok = render_member_depth(artifact, info.elem_b, description, scratch, depth + 1)
		} else {
			backed, backed_ok = render_deref_type(artifact, info.elem_b, description, scratch)
		}
		if !backed_ok {
			return "", false
		}
		backing = backed
	}
	need := 8 + len(element) + 1
	if len(backing) > 0 {
		need += 2 + len(backing)
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "bit_set[")
	at += copy(out[at:], element)
	if len(backing) > 0 {
		at += copy(out[at:], "; ")
		at += copy(out[at:], backing)
	}
	at += copy(out[at:], "]")
	return string(out[:at]), true
}

@(private="package")
render_i64 :: proc "contextless" (value: i64, buffer: []u8) -> string {
	if value >= 0 {return render_u64(u64(value), buffer)}
	if len(buffer) < 2 {return ""}
	buffer[0] = '-'
	digits := render_u64(u64(-(value + 1)) + 1, buffer[1:])
	if digits == "" {return ""}
	return string(buffer[:len(digits) + 1])
}

// Renders one range-form bit set in reference spelling: the bounds
// always display inclusive (`bit_set[0..=2]` even when written
// `0..<3`), with the explicit backing appended like enum sets.
// Unreadable bounds fail closed. Scratch-owned like the enum form.
@(private="package", require_results)
render_bit_set_range :: proc(artifact: Artifact, id: Type_ID, info: Type_Info, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	found := false
	lower, upper: Constant_ID
	exclusive := false
	for row in data.bit_ranges {
		if row.owner == id {
			lower, upper, exclusive = row.lower, row.upper, row.exclusive
			found = true
			break
		}
	}
	if !found {
		return "", false
	}
	low, low_error := constant_text(artifact, lower)
	if low_error != .None {
		return "", false
	}
	high, high_error := constant_text(artifact, upper)
	if high_error != .None {
		return "", false
	}
	top := high
	room: []u8
	// Function-scoped delete: Odin defers run at scope exit, so a
	// block-scoped delete would free the room while `top` still
	// aliases it below.
	defer if room != nil {
		delete(room, scratch)
	}
	if exclusive {
		room = make([]u8, len(high) + 8, scratch)
		if room == nil {
			return "", false
		}
		decremented, sub_error := const_sub(high, "1", room, scratch)
		if sub_error != .None {
			return "", false
		}
		top = decremented
	}
	backing := ""
	if info.elem_b != 0 {
		backed, backed_ok := render_deref_type(artifact, info.elem_b, description, scratch)
		if !backed_ok {
			return "", false
		}
		backing = backed
	}
	need := 8 + len(low) + 4 + len(top) + 1
	if len(backing) > 0 {
		need += 2 + len(backing)
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "bit_set[")
	at += copy(out[at:], low)
	at += copy(out[at:], "..=")
	at += copy(out[at:], top)
	if len(backing) > 0 {
		at += copy(out[at:], "; ")
		at += copy(out[at:], backing)
	}
	at += copy(out[at:], "]")
	return string(out[:at]), true
}

// Reports whether a value's canonical type is a procedure type,
// for the constant-declaration path that reports only the name-site
// shape for procedure sources.
@(private="package", require_results)
side_is_proc_value :: proc(artifact: Artifact, side: Side) -> bool {
	if side.type == 0 {
		return false
	}
	canonical, canonical_error := type_identity(artifact, side.type)
	if canonical_error != .None {
		return false
	}
	info, info_error := type_info(artifact, canonical)
	return info_error == .None && info.kind == .Proc
}

// Renders one procedure type in reference spelling: `proc` with the
// normalized convention, parenthesized parameter types, and no
// suffix for void, one bare type for a single result, or a
// parenthesized list for several. Result names never render. Member
// types come from the parameter/result scopes in symbol order;
// unreadable types, scopes or pool text fail closed. The `c`
// convention normalizes to `cdecl` and `odin`
// stays omitted per reference probes; other conventions render
// verbatim with their stored quoting stripped.
@(private="package", require_results)
render_proc_source :: proc(artifact: Artifact, info: Type_Info, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return "", false}
	param_count, result_count := 0, 0
	for symbol in data.symbols {
		if symbol.scope == info.params {
			if symbol.type == 0 {return "", false}
			param_count += 1
		}
		if symbol.scope == info.results {
			if symbol.type == 0 {return "", false}
			result_count += 1
		}
	}
	param_names := make([]string, param_count, scratch)
	if param_count != 0 && param_names == nil {return "", false}
	result_names := make([]string, result_count, scratch)
	if result_count != 0 && result_names == nil {return "", false}
	param_index := 0
	for symbol in data.symbols {
		if symbol.scope != info.params {continue}
		parameter := symbol.type
		variadic := info.retained_proc && info.retained_proc_variadic && param_index == int(info.retained_proc_variadic_index)
		if variadic {
			parameter_info, parameter_error := type_info(artifact, parameter)
			if parameter_error != .None || parameter_info.kind != .Slice {return "", false}
			parameter = parameter_info.elem_a
		}
		name, name_ok := proc_source_param(artifact, parameter, description, scratch, depth + 1)
		if !name_ok {
			return "", false
		}
		if variadic {
			prefix := ".."
			if info.retained_proc_c_vararg {prefix = "#c_vararg .."}
			if len(name) > max(int) - len(prefix) {return "", false}
			text := make([]u8, len(prefix) + len(name), scratch)
			if text == nil {return "", false}
			at := copy(text, prefix)
			at += copy(text[at:], name)
			name = string(text[:at])
		}
		param_names[param_index] = name
		param_index += 1
	}
	result_index := 0
	for symbol in data.symbols {
		if symbol.scope != info.results {continue}
		name, name_ok := proc_source_param(artifact, symbol.type, description, scratch, depth + 1)
		if !name_ok {
			return "", false
		}
		result_names[result_index] = name
		result_index += 1
	}
	head, head_ok := proc_source_head(artifact, info, scratch)
	if !head_ok {
		return "", false
	}
	if len(head) > max(int) - 2 {return "", false}
	need := len(head) + 2
	for name, i in param_names {
		separator := 2 if i > 0 else 0
		if need > max(int) - separator || len(name) > max(int) - need - separator {return "", false}
		need += separator + len(name)
	}
	if info.retained_proc && info.retained_proc_diverging {
		if need > max(int) - len(" -> !") {return "", false}
		need += len(" -> !")
	} else if result_count == 1 {
		if need > max(int) - len(" -> ") || len(result_names[0]) > max(int) - need - len(" -> ") {return "", false}
		need += len(" -> ") + len(result_names[0])
	} else if result_count > 1 {
		if need > max(int) - len(" -> ()") {return "", false}
		need += len(" -> ()")
		for name, i in result_names {
			separator := 2 if i > 0 else 0
			if need > max(int) - separator || len(name) > max(int) - need - separator {return "", false}
			need += separator + len(name)
		}
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, head)
	out[at] = '('
	at += 1
	for i in 0..<param_count {
		if i > 0 {
			copy(out[at:], ", ")
			at += 2
		}
		at += copy(out[at:], param_names[i])
	}
	out[at] = ')'
	at += 1
	if info.retained_proc && info.retained_proc_diverging {
		at += copy(out[at:], " -> !")
	} else if result_count == 1 {
		copy(out[at:], " -> ")
		at += 4
		at += copy(out[at:], result_names[0])
	} else if result_count > 1 {
		copy(out[at:], " -> (")
		at += 5
		for i in 0..<result_count {
			if i > 0 {
				copy(out[at:], ", ")
				at += 2
			}
			at += copy(out[at:], result_names[i])
		}
		out[at] = ')'
		at += 1
	}
	return string(out[:at]), true
}

// Renders one concrete procedure type as a group candidate
// signature: `proc` with named (`name: type`, defaulted named
// parameters appending the written `= value`) or bare parameters,
// then a bare result (`-> type`) for one synthesized result or a
// parenthesized list otherwise (blank results render `: `-prefixed),
// and no convention. Result synthesis leaves an empty span, so
// explicit names — including `result` — keep their parentheses.
// Unnamed defaulted parameters render bare without their default;
// unrenderable types, empty default spellings on named defaulted
// parameters, and unreadable members fail closed.
@(require_results)
render_group_signature :: proc(artifact: Artifact, proc_type: Type_ID, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	info, info_error := type_info(artifact, proc_type)
	if info_error != .None || info.kind != .Proc {
		return "", false
	}
	if written, found := proc_signature_text(data, proc_type); found {
		out := make([]u8, len(written), scratch)
		if out == nil { return "", false }
		copy(out, written)
		return string(out), true
	}
	param_count, result_count := 0, 0
	for symbol in data.symbols {
		if symbol.scope == info.params {param_count += 1}
		if symbol.scope == info.results {result_count += 1}
	}
	param_ids := make([]Symbol_ID, param_count, scratch)
	results := make([]Symbol, result_count, scratch)
	param_names := make([]string, param_count, scratch)
	param_texts := make([]string, param_count, scratch)
	param_defaults := make([]string, param_count, scratch)
	result_names := make([]string, result_count, scratch)
	result_texts := make([]string, result_count, scratch)
	if param_count != 0 && (param_ids == nil || param_names == nil || param_texts == nil || param_defaults == nil) ||
	   result_count != 0 && (results == nil || result_names == nil || result_texts == nil) {
		return "", false
	}
	param_index, result_index := 0, 0
	for symbol, i in data.symbols {
		if symbol.scope == info.params {
			param_ids[param_index] = Symbol_ID(i + 1)
			param_index += 1
		}
		if symbol.scope == info.results {
			results[result_index] = symbol
			result_index += 1
		}
	}
	need := len("proc(")
	for i in 0..<param_count {
		symbol := data.symbols[int(param_ids[i]) - 1]
		name := member_name(data, symbol)
		spelling, spelling_ok := render_member_type(artifact, symbol.type, description, scratch)
		if !spelling_ok {
			return "", false
		}
		param_names[i] = name
		param_texts[i] = spelling
		if symbol.any_int {
			if need > max(int) - len("#any_int ") {return "", false}
			need += len("#any_int ")
		}
		if len(spelling) > max(int) - 2 || need > max(int) - len(spelling) - 2 {return "", false}
		need += len(spelling) + 2
		if len(name) > 0 {
			if len(name) > max(int) - 2 || need > max(int) - len(name) - 2 {return "", false}
			need += len(name) + 2
			if has_param_default(data, param_ids[i]) {
				written, written_ok := group_default_text(data, param_ids[i])
				if !written_ok || len(written) == 0 {
					return "", false
				}
				param_defaults[i] = written
				if len(written) > max(int) - len(" = ") ||
				   need > max(int) - len(written) - len(" = ") {return "", false}
				need += len(" = ") + len(written)
			}
		}
	}
	if need == max(int) {return "", false}
	need += 1
	bare := result_count == 1 && results[0].span.start == 0 && results[0].span.end == 0
	for i in 0..<result_count {
		name := member_name(data, results[i])
		spelling, spelling_ok := render_member_type(artifact, results[i].type, description, scratch)
		if !spelling_ok {
			return "", false
		}
		result_names[i] = name
		result_texts[i] = spelling
		if len(spelling) > max(int) - 2 || need > max(int) - len(spelling) - 2 {return "", false}
		need += len(spelling) + 2
		if bare {
			continue
		}
		if need > max(int) - 2 {return "", false}
		need += 2
		if len(name) > 0 {
			if len(name) > max(int) - need {return "", false}
			need += len(name)
		}
	}
	if bare {
		if len(result_texts[0]) > max(int) - len(" -> ") ||
		   need > max(int) - len(result_texts[0]) - len(" -> ") {return "", false}
		need += len(" -> ") + len(result_texts[0])
	} else if result_count > 0 {
		if need > max(int) - len(" -> (") - len(")") {return "", false}
		need += len(" -> (") + len(")")
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "proc(")
	for i in 0..<param_count {
		if i > 0 {
			at += copy(out[at:], ", ")
		}
		if data.symbols[int(param_ids[i]) - 1].any_int { at += copy(out[at:], "#any_int ") }
		if len(param_names[i]) > 0 {
			at += copy(out[at:], param_names[i])
			at += copy(out[at:], ": ")
		}
		at += copy(out[at:], param_texts[i])
		if len(param_defaults[i]) > 0 {
			at += copy(out[at:], " = ")
			at += copy(out[at:], param_defaults[i])
		}
	}
	at += copy(out[at:], ")")
	if bare {
		at += copy(out[at:], " -> ")
		at += copy(out[at:], result_texts[0])
	} else if result_count > 0 {
		at += copy(out[at:], " -> (")
		for i in 0..<result_count {
			if i > 0 {
				at += copy(out[at:], ", ")
			}
			if len(result_names[i]) > 0 {
				at += copy(out[at:], result_names[i])
				at += copy(out[at:], ": ")
			} else {
				at += copy(out[at:], ": ")
			}
			at += copy(out[at:], result_texts[i])
		}
		at += copy(out[at:], ")")
	}
	return string(out[:at]), true
}

// Answers one parameter's written default spelling from the
// recorded defaults, or empty when it has none. Dangling pool
// bounds fail.
@(private="package", require_results)
group_default_text :: proc(data: ^Artifact_Data, param: Symbol_ID) -> (string, bool) {
	for given in data.defaults {
		if given.symbol != param {
			continue
		}
		if u64(given.text_off) + u64(given.text_len) > u64(len(data.pool)) {
			return "", false
		}
		return string(data.pool[given.text_off:given.text_off + given.text_len]), true
	}
	return "", true
}

// Renders one member type in reference spelling for group
// membership diagnostics: builtins by name, arrays, slices,
// pointers, multi-pointers, and maps recursively, unions as
// brace lists in symbol order, and nominal types by their first
// type-name in symbol order, with aliases resolved through identity.
// Anything else fails, as do unreadable storage and nesting
// past the depth guard. Scratch-owned,
// living as long as the caller's diagnostics.
@(require_results)
render_member_type :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	return render_member_depth(artifact, id, description, scratch, 0)
}

// Renders one dereference-operand type in reference spelling for
// the `Cannot dereference` diagnostic: unions keep their nominal
// name instead of expanding to a brace list, procedures render
// their signature, and bit sets render as `bit_set[Elem]`.
// Anything else renders through render_member_type. Fails when
// nothing renders, so callers stay silent instead of guessing.
@(require_results)
render_deref_type :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false
	}
	#partial switch info.kind {
	case .Union:
		if named, named_ok := render_member_nominal(artifact, canonical, scratch); named_ok {
			return named, true
		}
	case .Proc:
		if rendered, rendered_ok := render_proc_source(artifact, info, description, scratch, 0); rendered_ok {
			return rendered, true
		}
		return "", false
	case .Bit_Set:
		if rendered, rendered_ok := render_bit_set_source(artifact, canonical, description, scratch); rendered_ok {
			return rendered, true
		}
		return "", false
	}
	return render_member_type(artifact, canonical, description, scratch)
}

// Renders one member type with a diagnostic-only depth guard:
// every nominal cycle passes through a name, so the guard only
// stops corrupted storage.
@(private="package", require_results)
render_member_depth :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if depth > 32 {
		return "", false
	}
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false
	}
	switch info.kind {
	case .Basic:
		spelling := retained_basic_spelling(info.basic)
		return spelling, spelling != ""
	case .Tuple:
		return "", false
	case .Integer:
		if info.bits == UINTPTR_BITS {
			return "uintptr", true
		}
		if info.bits == 0 {
			if info.signed {
				return "int", true
			}
			return "uint", true
		}
		width, width_error := integer_width(info, description)
		if width_error != .None {
			return "", false
		}
		switch width {
		case 8, 16, 32, 64, 128:
			return integer_name(info.signed, width), true
		}
		return "", false
	case .Float:
		switch info.bits {
		case 16:
			return "f16", true
		case 32:
			return "f32", true
		case 64:
			return "f64", true
		}
		return "", false
	case .Boolean:
		return boolean_name(info.bits), true
	case .String:
		return "string", true
	case .Any:
		return "any", true
	case .Raw_Pointer:
		return "rawptr", true
	case .CString:
		return "cstring", true
	case .Typeid:
		return "typeid", true
	case .Array, .SIMD, .Fixed_Dynamic_Array:
		digits: [24]u8
		count_text := render_u64(info.count, digits[:])
		if len(count_text) == 0 {
			return "", false
		}
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {
			return "", false
		}
		prefix := "["
		if info.kind == .SIMD {prefix = "#simd["}
		if info.kind == .Fixed_Dynamic_Array {prefix = "[dynamic; "}
		if len(element) > max(int) - len(prefix) - len(count_text) - 1 {return "", false}
		out := make([]u8, len(prefix) + 1 + len(count_text) + len(element), scratch)
		if out == nil {
			return "", false
		}
		at := copy(out, prefix)
		at += copy(out[at:], count_text)
		at += copy(out[at:], "]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Enumerated_Array:
		index, index_ok := render_member_depth(artifact, info.elem_b, description, scratch, depth + 1)
		if !index_ok {return "", false}
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {return "", false}
		prefix := "["
		if info.retained_enum_array_sparse {prefix = "#sparse["}
		if len(element) > max(int) - len(prefix) - len(index) - 1 {return "", false}
		out := make([]u8, len(prefix) + len(index) + 1 + len(element), scratch)
		if out == nil {return "", false}
		at := copy(out, prefix)
		at += copy(out[at:], index)
		at += copy(out[at:], "]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Bit_Field:
		return render_member_bit_field(artifact, canonical, info, description, scratch, depth)
	case .Dynamic_Array:
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok || len(element) > max(int) - len("[dynamic]") {return "", false}
		out := make([]u8, len("[dynamic]") + len(element), scratch)
		if out == nil {return "", false}
		at := copy(out, "[dynamic]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Slice:
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {
			return "", false
		}
		out := make([]u8, 2 + len(element), scratch)
		if out == nil {
			return "", false
		}
		at := copy(out, "[]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Pointer:
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {
			return "", false
		}
		out := make([]u8, 1 + len(element), scratch)
		if out == nil {
			return "", false
		}
		out[0] = '^'
		copy(out[1:], element)
		return string(out[:]), true
	case .SOA_Pointer:
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok || len(element) > max(int) - len("#soa ^") {return "", false}
		out := make([]u8, len("#soa ^") + len(element), scratch)
		if out == nil {return "", false}
		at := copy(out, "#soa ^")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Multi_Pointer:
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {
			return "", false
		}
		out := make([]u8, len("[^]") + len(element), scratch)
		if out == nil {
			return "", false
		}
		at := copy(out, "[^]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Map:
		key, key_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !key_ok {
			return "", false
		}
		value, value_ok := render_member_depth(artifact, info.elem_b, description, scratch, depth + 1)
		if !value_ok {
			return "", false
		}
		out := make([]u8, 4 + len(key) + 1 + len(value), scratch)
		if out == nil {
			return "", false
		}
		at := copy(out, "map[")
		at += copy(out[at:], key)
		at += copy(out[at:], "]")
		at += copy(out[at:], value)
		return string(out[:at]), true
	case .Matrix:
		row_digits: [24]u8
		row_text := render_u64(info.rows, row_digits[:])
		if len(row_text) == 0 {
			return "", false
		}
		col_digits: [24]u8
		col_text := render_u64(info.cols, col_digits[:])
		if len(col_text) == 0 {
			return "", false
		}
		element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
		if !element_ok {
			return "", false
		}
		prefix := "matrix["
		if info.matrix_row_major {prefix = "#row_major matrix["}
		if len(element) > max(int) - len(prefix) - len(row_text) - len(col_text) - 3 {return "", false}
		out := make([]u8, len(prefix) + 3 + len(row_text) + len(col_text) + len(element), scratch)
		if out == nil {
			return "", false
		}
		at := copy(out, prefix)
		at += copy(out[at:], row_text)
		at += copy(out[at:], ", ")
		at += copy(out[at:], col_text)
		at += copy(out[at:], "]")
		at += copy(out[at:], element)
		return string(out[:at]), true
	case .Struct, .Distinct, .Enum, .Proc:
		if info.kind == .Struct && info.retained_soa {
			element, element_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
			if !element_ok {return "", false}
			digits: [24]u8
			count := ""
			if info.retained_soa_dynamic {
				count = "dynamic"
			} else if !info.retained_soa_slice {
				count = render_u64(info.count, digits[:])
				if count == "" {return "", false}
			}
			if len(element) > max(int) - len("#soa[]") - len(count) {return "", false}
			out := make([]u8, len("#soa[]") + len(count) + len(element), scratch)
			if out == nil {return "", false}
			at := copy(out, "#soa[")
			at += copy(out[at:], count)
			at += copy(out[at:], "]")
			at += copy(out[at:], element)
			return string(out[:at]), true
		}
		if nominal, nominal_ok := render_member_nominal(artifact, canonical, scratch); nominal_ok {
			return nominal, true
		}
		if info.kind == .Struct {
			return render_member_struct(artifact, info, description, scratch, depth)
		}
		if info.kind == .Proc {
			return render_proc_source(artifact, info, description, scratch, depth + 1)
		}
		if info.kind == .Enum && info.retained_enum {
			return render_member_enum(artifact, canonical, info, description, scratch, depth)
		}
		return "", false
	case .Union:
		return render_member_union(artifact, info, description, scratch, depth)
	case .Poly:
		name, name_error := poly_name(artifact, canonical)
		if name_error != .None { return "", false }
		out := make([]u8, len(name) + 1, scratch)
		if out == nil { return "", false }
		out[0] = '$'
		copy(out[1:], name)
		return string(out), true
	case .Bit_Set:
		return render_bit_set_source(artifact, canonical, description, scratch, depth + 1)
	case .Invalid, .Void, .Alias:
		return "", false
	}
	return "", false
}

@(private="package", require_results)
render_member_enum :: proc(artifact: Artifact, id: Type_ID, info: Type_Info, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if !info.enum_complete {return "", false}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return "", false}
	base, base_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
	if !base_ok {return "", false}
	total := len("enum  {}") + len(base)
	count := 0
	for field in data.enum_values {
		if field.owner != id {continue}
		if field.symbol == 0 || u64(field.symbol) > u64(len(data.symbols)) {return "", false}
		symbol := data.symbols[int(field.symbol) - 1]
		if symbol.scope != info.members || symbol.kind != .Constant {return "", false}
		name := member_name(data, symbol)
		if name == "" || len(name) > max(int) - total - 2 {return "", false}
		total += len(name)
		if count != 0 {total += 2}
		count += 1
	}
	out := make([]u8, total, scratch)
	if out == nil {return "", false}
	at := copy(out, "enum ")
	at += copy(out[at:], base)
	at += copy(out[at:], " {")
	written := 0
	for field in data.enum_values {
		if field.owner != id {continue}
		if written != 0 {at += copy(out[at:], ", ")}
		at += copy(out[at:], member_name(data, data.symbols[int(field.symbol) - 1]))
		written += 1
	}
	at += copy(out[at:], "}")
	return string(out[:at]), true
}

@(private="package")
Render_Bit_Field :: struct {
	name, type: string,
	bits: u8,
}

@(private="package", require_results)
render_member_bit_field :: proc(artifact: Artifact, id: Type_ID, info: Type_Info, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return "", false}
	backing, backing_ok := render_member_depth(artifact, info.elem_a, description, scratch, depth + 1)
	if !backing_ok {return "", false}
	fields := make([dynamic]Render_Bit_Field, 0, 0, scratch)
	defer delete(fields)
	total := len("bit_field  { }") + len(backing)
	for entry in data.bit_fields {
		if entry.owner != id {continue}
		if entry.symbol == 0 || u64(entry.symbol) > u64(len(data.symbols)) {return "", false}
		symbol := data.symbols[int(entry.symbol) - 1]
		if symbol.scope != info.members || symbol.kind != .Variable {return "", false}
		name := member_name(data, symbol)
		if name == "" {name = "_"}
		field_type, field_ok := render_member_depth(artifact, symbol.type, description, scratch, depth + 1)
		if !field_ok {return "", false}
		bits_buffer: [3]u8
		bits := render_u64(u64(entry.bits), bits_buffer[:])
		if bits == "" || len(name) > max(int) - total - len(":  | ") - len(bits) - 2 ||
		   len(field_type) > max(int) - total - len(":  | ") - len(bits) - 2 - len(name) {return "", false}
		total += len(name) + len(":  | ") + len(bits) + len(field_type)
		if len(fields) != 0 {total += 2}
		if append(&fields, Render_Bit_Field{name, field_type, entry.bits}) != 1 {return "", false}
	}
	out := make([]u8, total, scratch)
	if out == nil {return "", false}
	at := copy(out, "bit_field ")
	at += copy(out[at:], backing)
	at += copy(out[at:], " {")
	for field, i in fields {
		if i != 0 {at += copy(out[at:], ", ")}
		at += copy(out[at:], field.name)
		at += copy(out[at:], ": ")
		at += copy(out[at:], field.type)
		at += copy(out[at:], " | ")
		bits_buffer: [3]u8
		at += copy(out[at:], render_u64(u64(field.bits), bits_buffer[:]))
	}
	at += copy(out[at:], " }")
	return string(out[:at]), true
}

// Names one nominal type by its definition in symbol order.
// Transparent aliases formed from type-name references answer
// their definition, so `A :: S` still renders `S` no matter which
// declares first; blank names are skipped and anonymous
// composites fail. Structural kinds never consult names; an
// alias of a builtin or a composite still renders structurally.
// When every candidate is an alias, the first answers, preserving
// the legacy shape. The name copies into scratch.
@(require_results)
render_member_nominal :: proc(artifact: Artifact, id: Type_ID, scratch: mem.Allocator) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false
	}
	#partial switch info.kind {
	case .Struct, .Distinct, .Enum, .Union, .Proc:
	case:
		return "", false
	}
	fallback := ""
	for symbol in data.symbols {
		if symbol.kind != .Type_Name || symbol.type != id {
			continue
		}
		name := member_name(data, symbol)
		if len(name) == 0 {
			continue
		}
		out := make([]u8, len(name), scratch)
		if out == nil {
			return "", false
		}
		copy(out, name)
		if !symbol.alias {
			return string(out), true
		}
		if len(fallback) == 0 {
			fallback = string(out)
		}
	}
	if len(fallback) == 0 {
		return "", false
	}
	return fallback, true
}

// Renders one union type as a brace list in symbol order:
// `union {A, B}`. Missing or unrenderable variants fail closed.
@(private="package", require_results)
render_member_union :: proc(artifact: Artifact, info: Type_Info, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	count := 0
	for symbol in data.symbols {
		if symbol.scope != info.members {continue}
		if symbol.type == 0 {return "", false}
		count += 1
	}
	variants := make([]string, count, scratch)
	if count != 0 && variants == nil {return "", false}
	index := 0
	for symbol in data.symbols {
		if symbol.scope != info.members {continue}
		spelling, spelling_ok := render_member_depth(artifact, symbol.type, description, scratch, depth + 1)
		if !spelling_ok {
			return "", false
		}
		variants[index] = spelling
		index += 1
	}
	policy := ""
	if info.retained_union {
		if info.retained_union_nil == .No_Nil {policy = " #no_nil"}
		if info.retained_union_nil == .Shared_Nil {policy = " #shared_nil"}
	}
	need := len("union {}") + len(policy)
	align_digits: [24]u8
	align_text := ""
	if info.retained_union && info.retained_union_align != 0 {
		align_text = render_u64(info.retained_union_align, align_digits[:])
		if align_text == "" {return "", false}
		if need > max(int) - len(" #align ") ||
		   len(align_text) > max(int) - need - len(" #align ") {return "", false}
		need += len(" #align ") + len(align_text)
	}
	for spelling, i in variants {
		separator := 2 if i > 0 else 0
		if need > max(int) - separator || len(spelling) > max(int) - need - separator {return "", false}
		need += separator + len(spelling)
	}
	out := make([]u8, need, scratch)
	if out == nil {
		return "", false
	}
	at := copy(out, "union")
	at += copy(out[at:], policy)
	if align_text != "" {
		at += copy(out[at:], " #align ")
		at += copy(out[at:], align_text)
	}
	at += copy(out[at:], " {")
	for i in 0..<count {
		if i > 0 {
			at += copy(out[at:], ", ")
		}
		at += copy(out[at:], variants[i])
	}
	at += copy(out[at:], "}")
	return string(out[:at]), true
}

// Names one procedure signature element type. Only the scalar
// reference spellings render; anything else keeps the fallback.
@(private="package", require_results)
proc_source_element :: proc(artifact: Artifact, id: Type_ID) -> (string, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return "", false
	}
	switch info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return "", false
	case .Boolean:
		return boolean_name(info.bits), true
	case .Integer:
		return integer_name(info.signed, info.bits), true
	case .Float:
		switch info.bits {
		case 16:
			return "f16", true
		case 32:
			return "f32", true
		case 64:
			return "f64", true
		}
		return "", false
	case .String:
		return "string", true
	case .Invalid, .Void, .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Matrix, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Poly, .Any, .CString, .Typeid, .Raw_Pointer:
		return "", false
	}
	return "", false
}

// Renders one procedure parameter or result for signature
// spellings: scalars spell directly while every composite
// renders structurally, so `^int`, arrays, and nested
// procedures name fully. Anything unreadable fails closed.
@(private="package", require_results)
proc_source_param :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool) {
	if named, named_ok := proc_source_element(artifact, id); named_ok {
		return named, true
	}
	return render_member_depth(artifact, id, description, scratch, depth)
}

// Renders one procedure type's normalized calling head: `proc`,
// `proc "cdecl"`, or `proc "stdcall"`, with a trailing space only
// when a convention shows. Non-procedure types and unreadable
// conventions fail closed.
@(require_results)
proc_calling_head :: proc(artifact: Artifact, id: Type_ID, scratch: mem.Allocator) -> (string, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Proc {
		return "", false
	}
	return proc_source_head(artifact, info, scratch)
}

// Reports whether one procedure type carries the `contextless`
// calling convention. Anything else, including broken links,
// answers false.
@(require_results)
proc_is_contextless :: proc(artifact: Artifact, id: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Proc {
		return false
	}
	if info.conv_len == 0 {
		return false
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return false
	}
	if u64(info.conv_off) + u64(info.conv_len) > u64(len(data.pool)) {
		return false
	}
	stored := string(data.pool[info.conv_off:info.conv_off + info.conv_len])
	if len(stored) >= 2 && stored[0] == '"' && stored[len(stored) - 1] == '"' {
		stored = stored[1:len(stored) - 1]
	}
	return stored == "contextless"
}

// Renders the `proc` head with the normalized convention:
// `proc`, `proc "cdecl"`, or `proc "stdcall"`, with a trailing
// space only when a convention shows. The
// stored convention is the raw quoted token, so one layer of double
// quotes strips before the empty/`odin` omission and the `c` rename;
// anything unreadable fails closed.
@(private="package", require_results)
proc_source_head :: proc(artifact: Artifact, info: Type_Info, scratch: mem.Allocator) -> (string, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", false
	}
	if info.conv_len == 0 {
		return "proc", true
	}
	if u64(info.conv_off) + u64(info.conv_len) > u64(len(data.pool)) {
		return "", false
	}
	stored := string(data.pool[info.conv_off:info.conv_off + info.conv_len])
	inner := stored
	if len(inner) >= 2 && inner[0] == '"' && inner[len(inner) - 1] == '"' {
		inner = inner[1:len(inner) - 1]
	}
	switch inner {
	case "", "odin":
		return "proc", true
	case "c":
		inner = "cdecl"
	}
	head := make([]u8, len("proc \"\" ") + len(inner), scratch)
	if head == nil {
		return "", false
	}
	at := copy(head, "proc \"")
	at += copy(head[at:], inner)
	at += copy(head[at:], "\" ")
	return string(head[:at]), true
}

@(private="package", require_results)
integer_name :: proc "contextless" (signed: bool, bits: u16) -> string {
	if bits == UINTPTR_BITS {
		return "uintptr"
	}
	if bits == 0 {
		if signed {
			return "int"
		}
		return "uint"
	}
	switch bits {
	case 8:
		if signed {
			return "i8"
		}
		return "u8"
	case 16:
		if signed {
			return "i16"
		}
		return "u16"
	case 32:
		if signed {
			return "i32"
		}
		return "u32"
	case 64:
		if signed {
			return "i64"
		}
		return "u64"
	case 128:
		if signed {
			return "i128"
		}
		return "u128"
	}
	return "the operand type"
}

// Arithmetic + - * / with string concatenation first: both strings
// concatenate under + and take the operator's domain error otherwise,
// while mixed strings unify for conversion diagnostics below.
// Whether one `+` side is a `cstring` value meeting a
// concatenable partner: another `cstring` or an untyped string
// literal. `cstring` never counts as a string side, so this
// pairing needs its own predicate; anything else (such as a
// typed outsider) keeps the legacy mismatch below.
@(private="package", require_results)
is_cstring_concat :: proc(artifact: Artifact, lhs, rhs: Side) -> bool {
	lhs_cstring := false
	if lhs.type != 0 {
		if kind, kind_ok := canonical_type_kind(artifact, lhs.type); kind_ok && kind == .CString {
			lhs_cstring = true
		}
	}
	rhs_cstring := false
	if rhs.type != 0 {
		if kind, kind_ok := canonical_type_kind(artifact, rhs.type); kind_ok && kind == .CString {
			rhs_cstring = true
		}
	}
	if lhs_cstring && rhs_cstring {
		return true
	}
	if lhs_cstring && rhs.class == .Untyped_String {
		return true
	}
	if rhs_cstring && lhs.class == .Untyped_String {
		return true
	}
	return false
}

@(private="package", require_results)
check_arithmetic :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if is_string_side(lhs) && is_string_side(rhs) {
		if op == .Add {
			return fold_concat(artifact, lhs, rhs, span, whole_span, scratch, state)
		}
		emit_numeric_only(state, span, op)
		return {}, drained(state)
	}
	// `cstring` addition takes the concatenation shape: neither
	// side is ever constant, so folding always reports the
	// non-constant misuse with the reference span rule (the whole
	// binary when the leading side carries text, the operator
	// point otherwise), matching `s + "x"` and `"x" + s`.
	if op == .Add && is_cstring_concat(artifact, lhs, rhs) {
		return fold_concat(artifact, lhs, rhs, span, whole_span, scratch, state)
	}
	domain, unified := unify_numeric(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	if domain.float {
		return fold_float(artifact, op, lhs, rhs, domain, span, rhs_span, description, scratch, state)
	}
	return fold_integer(artifact, op, lhs, rhs, domain, span, rhs_span, description, scratch, state)
}

// String concatenation over raw bytes: both sides must be constant,
// since the reference rejects runtime concatenation. The typed side
// wins when only one side is typed, and both untyped stay
// unconstrained. A constant leading side locates the whole binary
// while every other misuse keeps the operator span, matching the
// reference failure positions.
@(private="package", require_results)
fold_concat :: proc(artifact: Artifact, lhs, rhs: Side, span, whole_span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	result_type := lhs.type
	if result_type == 0 {
		result_type = rhs.type
	}
	if !lhs.has_text || !rhs.has_text {
		if lhs.has_text {
			emit_nonconstant_concat(state, whole_span, true)
		} else {
			emit_nonconstant_concat(state, span, false)
		}
		return {}, drained(state)
	}
	total := len(lhs.text) + len(rhs.text)
	joined := make([]u8, total, scratch)
	if joined == nil && total > 0 {
		return {}, state.diagnostics, .Allocation_Failed
	}
	copy(joined, lhs.text)
	copy(joined[len(lhs.text):], rhs.text)
	recorded, recorded_error := artifact_constant_string(artifact, result_type, string(joined))
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = result_type, constant = recorded}, drained(state)
}

// Byte-wise string comparison: first differing byte decides, then the
// shorter prefix sorts first.
@(private="package", require_results)
compare_string_bytes :: proc "contextless" (a, b: string) -> int {
	shared := len(a)
	if len(b) < shared {
		shared = len(b)
	}
	for i in 0..<shared {
		if a[i] < b[i] {
			return -1
		}
		if a[i] > b[i] {
			return 1
		}
	}
	if len(a) < len(b) {
		return -1
	}
	if len(a) > len(b) {
		return 1
	}
	return 0
}

@(private="package", require_results)
compare_strings_hold :: proc "contextless" (op: Binary_Op, a, b: string) -> bool {
	order := compare_string_bytes(a, b)
	switch op {
	case .Eq:
		return order == 0
	case .Ne:
		return order != 0
	case .Lt:
		return order < 0
	case .Le:
		return order <= 0
	case .Gt:
		return order > 0
	case .Ge:
		return order >= 0
	case .Add, .Sub, .Mul, .Quo, .Rem, .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Invalid:
		return false
	}
	return false
}

// Integer arithmetic folding over canonical texts with a width check
// for typed domains. Untyped results stay exact and unbounded.
@(private="package", require_results)
fold_integer :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, domain: Domain, span, divisor_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if !lhs.has_text || !rhs.has_text {
		return Operand{type = domain.type}, drained(state)
	}
	out := make([]u8, len(lhs.text) + len(rhs.text) + 16, scratch)
	defer delete(out, scratch)
	folded: string
	fold_error: Error
	switch op {
	case .Add:
		folded, fold_error = const_add(lhs.text, rhs.text, out, scratch)
	case .Sub:
		folded, fold_error = const_sub(lhs.text, rhs.text, out, scratch)
	case .Mul:
		folded, fold_error = const_mul(lhs.text, rhs.text, out, scratch)
	case .Quo:
		folded, fold_error = const_quo(lhs.text, rhs.text, out, scratch)
	case .Rem:
		folded, fold_error = const_rem(lhs.text, rhs.text, out, scratch)
	case .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	if fold_error == .Division_By_Zero {
		emit_division_by_zero(state, divisor_span, op == .Rem)
		return {}, drained(state)
	}
	if fold_error != .None {
		return {}, state.diagnostics, fold_error
	}
	if domain.type != 0 {
		if _, fit_error := const_to_integer(folded, domain.signed, domain.bits, description, scratch); fit_error != .None {
			emit_representable(state, span, folded, domain_name(typed_side(lhs, rhs, domain)))
			return {}, drained(state)
		}
	}
	recorded, recorded_error := artifact_constant_integer(artifact, domain.type, folded)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = domain.type, constant = recorded}, drained(state)
}

// The typed side of a unified domain for naming representability errors.
@(private="package", require_results)
typed_side :: proc(lhs, rhs: Side, domain: Domain) -> Side {
	if lhs.type == domain.type {
		return lhs
	}
	return rhs
}

// Float folding: exact rational operation rounded once to the target
// width, with infinity and NaN propagation and signed zeros. Untyped
// results stay exact rationals; only typed domains round.
@(private="package", require_results)
fold_float :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, domain: Domain, span, divisor_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	a_buffer := make([]u8, 384, scratch)
	defer delete(a_buffer, scratch)
	b_buffer := make([]u8, 384, scratch)
	defer delete(b_buffer, scratch)
	a_text, a_neg, a_class, a_ok := float_exact_text(artifact, lhs, a_buffer, scratch)
	b_text, b_neg, b_class, b_ok := float_exact_text(artifact, rhs, b_buffer, scratch)
	if !a_ok || !b_ok {
		return {}, state.diagnostics, .Invalid_Value
	}
	_ = description
	if domain.type == 0 {
		out := make([]u8, len(a_text) + len(b_text) + 16, scratch)
		defer delete(out, scratch)
		folded, fold_error := float_exact_op(op, a_text, b_text, out, scratch)
		if fold_error == .Division_By_Zero {
			emit_division_by_zero(state, divisor_span, false)
			return {}, drained(state)
		}
		if fold_error != .None {
			return {}, state.diagnostics, fold_error
		}
		if !is_rational_text(folded) {
			// A whole-valued fold (`1.5 + 1.5`) keeps its float domain
			// with a unit denominator, matching literal recording.
			paired, paired_ok := const_unit_pair(folded, scratch)
			if !paired_ok {
				return {}, state.diagnostics, .Allocation_Failed
			}
			folded = paired
		}
		recorded, recorded_error := artifact_constant_rational(artifact, 0, folded)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{constant = recorded}, drained(state)
	}
	payload, fold_error := fold_float_typed(op, a_text, a_neg, a_class, b_text, b_neg, b_class, domain.float_w, scratch)
	if fold_error == .Division_By_Zero {
		emit_division_by_zero(state, divisor_span, false)
		return {}, drained(state)
	}
	if fold_error != .None {
		return {}, state.diagnostics, fold_error
	}
	recorded, recorded_error := artifact_constant_bits(artifact, domain.type, domain.float_w, payload)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = domain.type, constant = recorded}, drained(state)
}

// Exact rational text, sign, and class of one float-domain side: stored
// texts contribute directly, float-bits decode exactly, and infinities
// and NaNs flow through for special-value propagation.
@(private="package", require_results)
float_exact_text :: proc(artifact: Artifact, side: Side, out: []u8, scratch: mem.Allocator) -> (text: string, negative: bool, class: Float_Class, ok: bool) {
	if side.has_fp {
		found, neg, class_error := const_float_classify(side.fp_bits, side.fp_width)
		if class_error != .None {
			return "", false, .Zero, false
		}
		if found == .Inf || found == .Nan {
			return "", neg, found, true
		}
		rational, rational_error := const_float_to_rational(side.fp_bits, side.fp_width, out, scratch)
		if rational_error != .None {
			return "", false, .Zero, false
		}
		return rational, neg, .Normal, true
	}
	if side.has_text {
		return side.text, len(side.text) > 0 && side.text[0] == '-', .Normal, true
	}
	return "", false, .Zero, false
}

// Exact rational operation shared by typed and untyped float folding.
@(private="package", require_results)
float_exact_op :: proc(op: Binary_Op, a_text, b_text: string, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	switch op {
	case .Add:
		return const_add(a_text, b_text, out, scratch)
	case .Sub:
		return const_sub(a_text, b_text, out, scratch)
	case .Mul:
		return const_mul(a_text, b_text, out, scratch)
	case .Quo:
		zero, zero_error := const_cmp(b_text, "0", scratch)
		if zero_error != .None {
			return "", zero_error
		}
		if zero == 0 {
			return "", .Division_By_Zero
		}
		return const_div(a_text, b_text, out, scratch)
	case .Rem, .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
		return "", .Invalid_Kind
	}
	return "", .Invalid_Kind
}

// Typed float fold with special values: NaN propagates, infinities
// combine by sign, zero divisors fail, exact zeros take the
// operation's signed-zero rule before rounding sees them, and finite
// results that overflow the width round to a signed infinity.
@(private="package", require_results)
fold_float_typed :: proc(op: Binary_Op, a_text: string, a_neg: bool, a_class: Float_Class, b_text: string, b_neg: bool, b_class: Float_Class, width: u16, scratch: mem.Allocator) -> (u64, Error) {
	if a_class == .Nan || b_class == .Nan {
		return const_float_nan(width)
	}
	a_inf := a_class == .Inf
	b_inf := b_class == .Inf
	switch op {
	case .Add:
		if a_inf && b_inf {
			if a_neg == b_neg {
				return const_float_inf(a_neg, width)
			}
			return const_float_nan(width)
		}
		if a_inf {
			return const_float_inf(a_neg, width)
		}
		if b_inf {
			return const_float_inf(b_neg, width)
		}
	case .Sub:
		if a_inf && b_inf {
			if a_neg != b_neg {
				return const_float_inf(a_neg, width)
			}
			return const_float_nan(width)
		}
		if a_inf {
			return const_float_inf(a_neg, width)
		}
		if b_inf {
			return const_float_inf(!b_neg, width)
		}
	case .Mul:
		if (a_inf || b_inf) && (is_zero_text(a_text) || is_zero_text(b_text)) {
			return const_float_nan(width)
		}
		if a_inf || b_inf {
			return const_float_inf(a_neg != b_neg, width)
		}
	case .Quo:
		if is_zero_text(b_text) {
			return 0, .Division_By_Zero
		}
		if a_inf && b_inf {
			return const_float_nan(width)
		}
		if a_inf {
			return const_float_inf(a_neg != b_neg, width)
		}
		if b_inf {
			return const_float_zero(a_neg != b_neg, width)
		}
	case .Rem, .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
		return 0, .Invalid_Kind
	}
	out := make([]u8, len(a_text) + len(b_text) + 16, scratch)
	defer delete(out, scratch)
	exact, exact_error := float_exact_op(op, a_text, b_text, out, scratch)
	if exact_error != .None {
		return 0, exact_error
	}
	if is_zero_text(exact) {
		negative := false
		switch op {
		case .Add:
			negative = a_neg && b_neg
		case .Sub:
			negative = a_neg && !b_neg
		case .Mul, .Quo:
			negative = a_neg != b_neg
		case .Rem, .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
			return 0, .Invalid_Kind
		}
		return const_float_zero(negative, width)
	}
	rounded, rounded_error := const_to_float(exact, width, scratch)
	if rounded_error == .Overflow {
		order, order_error := const_cmp(exact, "0", scratch)
		if order_error != .None {
			return 0, order_error
		}
		return const_float_inf(order < 0, width)
	}
	if rounded_error != .None {
		return 0, rounded_error
	}
	return rounded, .None
}

@(private="package", require_results)
is_zero_text :: proc "contextless" (text: string) -> bool {
	return text == "0"
}

// Shifts over integer left-hand sides with checked counts: untyped
// integers in [0, 1024] with negative counts named, whole untyped
// floats in [0, 1024] including the endpoints, unsigned typed integers
// unchecked, and typed signed or non-integer counts rejected.
// Fractional floats fail the range in binary shifts and truncate toward
// uint in compound assignment; the count renders from the driver
// spelling. Operand failures locate at the offending operand while
// the operator span covers only result fitting; the whole span
// stays the caller anchor. Non-constant counts check but never fold.
@(private="package", require_results)
check_shift :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if lhs.class == .Untyped_Bool || lhs.class == .Untyped_String {
		value, value_ok := convert_value(lhs, scratch)
		if !value_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_convert(state, lhs_span, value, "untyped integer", domain_name(lhs))
		return {}, drained(state)
	}
	if rhs.class == .Untyped_Bool || rhs.class == .Untyped_String {
		value, value_ok := convert_value(rhs, scratch)
		if !value_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_convert(state, rhs_span, value, "untyped integer", domain_name(rhs))
		return {}, drained(state)
	}
	// Bit-set bases validate the count first: the reference
	// reports a bad bit-set count (`b << c`) at the count span
	// and only rejects the base once the count passes
	// (`b << 1`). Every other base keeps the legacy order below.
	if lhs.class == .Bit_Set {
		_, _, _, first_ok, first_error := check_shift_count(rhs, rhs_span, rhs_spelling, description, scratch, state, false)
		if first_error != .None {
			return {}, state.diagnostics, first_error
		}
		if !first_ok {
			return {}, drained(state)
		}
	}
	if lhs.class != .Untyped_Int && lhs.class != .Untyped_Float && lhs.class != .Integer {
		emit_shifted(state, lhs_span, lhs_spelling, lhs)
		return {}, drained(state)
	}
	count_text, count, has_count, count_ok, count_error := check_shift_count(rhs, rhs_span, rhs_spelling, description, scratch, state, false)
	if count_error != .None {
		return {}, state.diagnostics, count_error
	}
	if !count_ok {
		return {}, drained(state)
	}
	domain := Domain{type = lhs.type, signed = lhs.signed, bits = lhs.bits}
	if !lhs.has_text || !has_count {
		return Operand{type = domain.type}, drained(state)
	}
	if lhs.class == .Untyped_Float {
		pair_text := make([]u8, len(lhs.text) + 320, scratch)
		if pair_text == nil {
			return {}, state.diagnostics, .Allocation_Failed
		}
		defer delete(pair_text, scratch)
		pair, pair_error := fold_float_shift(op, lhs.text, count, pair_text, scratch)
		if pair_error != .None {
			return {}, state.diagnostics, pair_error
		}
		if const_is_integer(pair) {
			shifted_int, shifted_error := artifact_constant_integer(artifact, domain.type, pair)
			if shifted_error != .None {
				return {}, state.diagnostics, shifted_error
			}
			return Operand{type = domain.type, constant = shifted_int}, drained(state)
		}
		shifted_rational, shifted_error := artifact_constant_rational(artifact, domain.type, pair)
		if shifted_error != .None {
			return {}, state.diagnostics, shifted_error
		}
		return Operand{type = domain.type, constant = shifted_rational}, drained(state)
	}
	estimate := u64(len(lhs.text)) + count / 3 + 16
	if estimate > 1 << 24 {
		return {}, state.diagnostics, .Too_Small
	}
	out := make([]u8, estimate, scratch)
	defer delete(out, scratch)
	folded: string
	fold_error: Error
	if op == .Shl {
		folded, fold_error = const_shl(lhs.text, count_text, out, scratch)
	} else {
		folded, fold_error = const_shr(lhs.text, count_text, out, scratch)
	}
	if fold_error != .None {
		return {}, state.diagnostics, fold_error
	}
	if domain.type != 0 {
		if _, fit_error := const_to_integer(folded, domain.signed, domain.bits, description, scratch); fit_error != .None {
			emit_representable(state, span, folded, domain_name(lhs))
			return {}, drained(state)
		}
	}
	recorded, recorded_error := artifact_constant_integer(artifact, domain.type, folded)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = domain.type, constant = recorded}, drained(state)
}

// Driver spelling for a shift count, falling back to the rendered
// value when the driver omits it. Both render bare; the emitters add
// the quotes.
@(private="package", require_results)
quoted_shift_count :: proc(state: ^name_check_state, side: Side, spelling: string, scratch: mem.Allocator) -> (string, bool) {
	if spelling != "" {
		return spelling, true
	}
	return convert_value(side, scratch)
}

// Validates a shift count for binary shifts and compound assignments:
// untyped integers in [0, 1024], whole untyped floats in [0, 1024],
// unsigned typed integers unchecked, and typed signed or non-integer
// counts rejected. Fractional floats fail the range in binary shifts
// and truncate toward uint in compound assignment. Every count
// finding locates at the count span. Returns the count text for
// folding when the count is a known constant.
@(private="package", require_results)

check_shift_count :: proc(rhs: Side, count_span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, truncate_floats: bool) -> (text: string, count: u64, has_count: bool, ok: bool, error: Error) {
	switch rhs.class {
	case .Untyped_Int:
		if !rhs.has_text {
			return "", 0, false, false, .Invalid_Value
		}
		amount, amount_ok, amount_error := check_shift_range(rhs, count_span, spelling, description, scratch, state)
		if amount_error != .None {
			return "", 0, false, false, amount_error
		}
		if !amount_ok {
			return "", 0, false, false, .None
		}
		return rhs.text, amount, true, true, .None
	case .Untyped_Float:
		value, value_error := const_to_integer(rhs.text, false, 64, description, scratch)
		if value_error == .Truncates && !truncate_floats {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_shift_range(state, count_span, quoted)
			return "", 0, false, false, .None
		}
		if value_error == .Overflow {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_shift_range(state, count_span, quoted)
			return "", 0, false, false, .None
		}
		if value_error != .None {
			if value_error != .Truncates {
				return "", 0, false, false, value_error
			}
			rendered := make([]u8, len(rhs.text) + 8, scratch)
			if rendered == nil {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			shown, shown_error := const_render_truncation(rhs.text, rendered)
			if shown_error != .None {
				return "", 0, false, false, shown_error
			}
			emit_truncated_operand(state, count_span, spelling, shown, "uint")
			return "", 0, false, false, .None
		}
		if value > 1024 {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_shift_range(state, count_span, quoted)
			return "", 0, false, false, .None
		}
		if state.text_used + 21 > len(state.text) {
			state.exhausted = true
			return "", 0, false, false, .None
		}
		canonical := render_u64(value, state.text[state.text_used:])
		if len(canonical) == 0 {
			state.exhausted = true
			return "", 0, false, false, .None
		}
		state.text_used += len(canonical)
		return canonical, value, true, true, .None
	case .Integer:
		if rhs.signed {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_unsigned_count(state, count_span, quoted)
			return "", 0, false, false, .None
		}
		if !rhs.has_text {
			return "", 0, false, true, .None
		}
		amount, amount_ok, amount_error := check_shift_range(rhs, count_span, spelling, description, scratch, state)
		if amount_error != .None {
			return "", 0, false, false, amount_error
		}
		if !amount_ok {
			return "", 0, false, false, .None
		}
		return rhs.text, amount, true, true, .None
	case .Untyped_Bool, .Untyped_String, .Untyped_Nil, .Float, .Bool, .Enum, .String, .Bit_Set, .Other, .Invalid:
		quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
		if !quoted_ok {
			state.exhausted = true
			return "", 0, false, false, .None
		}
		emit_unsigned_count(state, count_span, quoted)
		return "", 0, false, false, .None
	}
	return "", 0, false, false, .None
}

// Parses an integer shift count against [0, 1024], naming the value in
// both diagnostics.
@(private="package", require_results)
// Validates one untyped-integer shift count against the range,
// locating findings at the count span.
check_shift_range :: proc(side: Side, count_span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (count: u64, ok: bool, error: Error) {
	shown, shown_ok := quoted_shift_count(state, side, spelling, scratch)
	if !shown_ok {
		state.exhausted = true
		return 0, false, .None
	}
	order, order_error := const_cmp(side.text, "0", scratch)
	if order_error != .None {
		return 0, false, order_error
	}
	if order < 0 {
		emit_negative_count(state, count_span, shown)
		return 0, false, .None
	}
	parsed, parsed_error := const_to_integer(side.text, false, 64, description, scratch)
	if parsed_error == .Overflow {
		emit_shift_range(state, count_span, shown)
		return 0, false, .None
	}
	if parsed_error != .None {
		return 0, false, parsed_error
	}
	if parsed > 1024 {
		emit_shift_range(state, count_span, shown)
		return 0, false, .None
	}
	return parsed, true, .None
}

// Bitwise &, |, ~ (xor), and &~ over integers, same-enum pairs,
// same-typed bit sets, and bools. Untyped negatives fold with
// infinite two's-complement semantics; typed results range-check
// against their width.
// Whether one classified side is a matrix value.
@(private="package", require_results)
is_matrix_side :: proc(artifact: Artifact, side: Side) -> bool {
	if side.type == 0 {
		return false
	}
	_, _, _, ok := matrix_shape(artifact, side.type)
	return ok
}

// Whether one type is a fixed array through transparent aliases
// and distinct bindings. Dynamic arrays, slices, and other
// composites stay with the generic path, matching nominal
// array conversion.
@(private="package", require_results)
array_shape :: proc(artifact: Artifact, id: Type_ID) -> (count: u64, elem: Type_ID, ok: bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return 0, 0, false
	}
	current := canonical
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return 0, 0, false
		}
		if info.kind == .Distinct || info.kind == .Alias {
			if info.elem_a == 0 {
				return 0, 0, false
			}
			current = info.elem_a
			continue
		}
		if info.kind != .Array {
			return 0, 0, false
		}
		return info.count, info.elem_a, true
	}
	return 0, 0, false
}

// Whether one classified side is a fixed array value.
@(private="package", require_results)
is_array_side :: proc(artifact: Artifact, side: Side) -> bool {
	if side.type == 0 {
		return false
	}
	_, _, ok := array_shape(artifact, side.type)
	return ok
}

@(private="package", require_results)
check_bitwise :: proc(artifact: Artifact, op: Binary_Op, left_input, right_input: Side, span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	lhs, rhs := left_input, right_input
	// Element-wise operands check through numeric unification,
	// where the element-wise entry owns shapes and domain
	// errors.
	if is_matrix_side(artifact, lhs) || is_matrix_side(artifact, rhs) || is_array_side(artifact, lhs) || is_array_side(artifact, rhs) {
		domain, unified := unify_numeric(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		if !unified {
			return {}, drained(state)
		}
		if domain.type == 0 {
			return {}, drained(state)
		}
		return Operand{type = domain.type}, drained(state)
	}
	// Distinct scalar types keep their identity while using their base domain.
	for side in ([?]^Side{&lhs, &rhs}) {
		if side.type == 0 {
			continue
		}
		info, info_error := type_info(artifact, side.type)
		if info_error != .None {
			return {}, state.diagnostics, info_error
		}
		if info.kind != .Distinct {
			continue
		}
		base, base_ok := unwrap_distinct(artifact, side.type)
		if !base_ok {
			return {}, state.diagnostics, .Invalid_Kind
		}
		classified, classify_error := classify(artifact, Operand{type = base, constant = side.constant}, description)
		if classify_error != .None {
			return {}, state.diagnostics, classify_error
		}
		classified.type = side.type
		side^ = classified
	}
	// Typed operands establish identity before operator-domain checks.
	if lhs.type != 0 && rhs.type != 0 && !lhs.boolean_result && !rhs.boolean_result {
		point := source.Span{span.file, span.start, span.start}
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			emit_binary_mismatch(state, point, op, lhs_spelling, rhs_spelling, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
			return {}, drained(state)
		}
		if lhs.class == .Other || lhs.class == .Float || lhs.class == .String || (lhs.class == .Bool && op == .And_Not) {
			emit_bitwise_domain(state, point, op)
			return {}, drained(state)
		}
	}
	// Untyped strings convert directly toward enum and bit-set goals.
	if (lhs.class == .Untyped_String && (rhs.class == .Enum || rhs.class == .Bit_Set)) || (rhs.class == .Untyped_String && (lhs.class == .Enum || lhs.class == .Bit_Set)) {
		goal, bad := lhs, rhs
		bad_spelling, bad_span := rhs_spelling, rhs_span
		if lhs.class == .Untyped_String {
			goal, bad = rhs, lhs
			bad_spelling, bad_span = lhs_spelling, lhs_span
		}
		shown, shown_ok := binary_shown(bad_spelling, bad, scratch)
		if !shown_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		head, head_ok := compose_convert(state, shown, assign_source_name(artifact, goal, description, scratch), untyped_name(bad))
		if !head_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		notes: []string
		if goal.class == .Enum {
			notes_ok: bool
			notes, notes_ok = compose_enum_suggest_notes(state, artifact, goal.type, true, scratch)
			if !notes_ok {
				state.exhausted = true
				return {}, drained(state)
			}
		}
		append_message(state, diagnostic.Message{"SEM009", .Error, bad_span, head, nil, notes, "Convert the value to the operand type explicitly."})
		return {}, drained(state)
	}
	// Rational constants use the reference's fractional display in conversion findings.
	if (lhs.class == .Untyped_Float && (rhs.class == .Bool || rhs.class == .String)) || (rhs.class == .Untyped_Float && (lhs.class == .Bool || lhs.class == .String)) {
		goal, bad := lhs, rhs
		bad_spelling, bad_span := rhs_spelling, rhs_span
		if lhs.class == .Untyped_Float {
			goal, bad = rhs, lhs
			bad_spelling, bad_span = lhs_spelling, lhs_span
		}
		shown, shown_ok := binary_shown(bad_spelling, bad, scratch)
		folded, fold_error := render_cast_truncation(bad.text, scratch)
		if !shown_ok || fold_error != .None {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_binary_convert_hint(state, bad_span, shown, assign_source_name(artifact, goal, description, scratch), untyped_name(bad), folded, untyped_zero_boolean_goal(artifact, goal.type, bad))
		return {}, drained(state)
	}
	if op == .And_Not && is_bool_side(lhs) && is_bool_side(rhs) {
		point := source.Span{span.file, span.start, span.start}
		emit_bitwise_domain(state, point, op)
		return {}, drained(state)
	}
	if is_bool_side(lhs) || is_bool_side(rhs) {
		return check_bitwise_bool(artifact, op, lhs, rhs, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	// Only a string against a string rejects up front: exactly one
	// string side converts like arithmetic, toward the typed side
	// or the right side when both are untyped. String sides never
	// unify, so the domain answers nothing on this path.
	if is_string_side(lhs) && is_string_side(rhs) {
		point := source.Span{span.file, span.start, span.start}
		emit_bitwise_domain(state, point, op)
		return {}, drained(state)
	}
	if is_string_side(lhs) || is_string_side(rhs) {
		_, _ = unify_numeric(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, drained(state)
	}
	// Exactly one aggregate or enum side with an untyped other
	// converts like arithmetic; every other aggregate pairing
	// keeps the legacy shape below.
	if (lhs.class == .Other || rhs.class == .Other || lhs.class == .Enum || rhs.class == .Enum) && (lhs.type == 0 || rhs.type == 0) {
		_, _ = unify_numeric(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, drained(state)
	}
	if lhs.class == .Enum || rhs.class == .Enum {
		if lhs.class != .Enum || rhs.class != .Enum {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		return fold_bitwise(artifact, op, lhs, rhs, lhs.type, lhs.signed, lhs.bits, span, description, scratch, state)
	}
	// Same-typed bit-set pairs conclude cleanly for every
	// bitwise operator: the reference accepts `|`, `&`, `~`,
	// and `&~` with no folding and no diagnostics. Mixed sets
	// keep the legacy shape below.
	if lhs.class == .Bit_Set && rhs.class == .Bit_Set {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error == .None && equal {
			return Operand{type = lhs.type}, drained(state)
		}
	}
	if lhs.class == .Bit_Set || rhs.class == .Bit_Set {
		point := source.Span{span.file, span.start, span.start}
		_, _ = unify_bit_set(artifact, op, .Binary, lhs, rhs, point, point, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, drained(state)
	}
	if (lhs.class == .Float || lhs.class == .Untyped_Float || rhs.class == .Float || rhs.class == .Untyped_Float) && (lhs.class == .Float || lhs.class == .Untyped_Float || lhs.class == .Integer || lhs.class == .Untyped_Int) && (rhs.class == .Float || rhs.class == .Untyped_Float || rhs.class == .Integer || rhs.class == .Untyped_Int) {
		point := source.Span{span.file, span.start, span.start}
		domain, unified := unify_numeric(artifact, op, .Binary, lhs, rhs, point, point, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		if !unified {
			return {}, drained(state)
		}
		if domain.float {
			emit_bitwise_domain(state, point, op)
			return {}, drained(state)
		}
		left, right := lhs, rhs
		left_text := make([]u8, len(lhs.text) + 1, scratch)
		right_text := make([]u8, len(rhs.text) + 1, scratch)
		if left_text == nil || right_text == nil {
			if left_text != nil {
				delete(left_text, scratch)
			}
			if right_text != nil {
				delete(right_text, scratch)
			}
			return {}, state.diagnostics, .Allocation_Failed
		}
		defer delete(left_text, scratch)
		defer delete(right_text, scratch)
		if left.class == .Untyped_Float {
			whole, whole_error := const_whole_text(left.text, left_text, scratch)
			if whole_error != .None {
				return {}, state.diagnostics, whole_error
			}
			left.text = whole
		}
		if right.class == .Untyped_Float {
			whole, whole_error := const_whole_text(right.text, right_text, scratch)
			if whole_error != .None {
				return {}, state.diagnostics, whole_error
			}
			right.text = whole
		}
		return fold_bitwise(artifact, op, left, right, domain.type, domain.signed, domain.bits, point, description, scratch, state)
	}
	if !is_bitwise_side(lhs) || !is_bitwise_side(rhs) {
		emit_undefined(state, span, op)
		return {}, drained(state)
	}
	domain, unified := unify_numeric(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	if domain.float {
		emit_undefined(state, span, op)
		return {}, drained(state)
	}
	return fold_bitwise(artifact, op, lhs, rhs, domain.type, domain.signed, domain.bits, span, description, scratch, state)
}

@(private="package")
emit_bitwise_domain :: proc(state: ^name_check_state, point: source.Span, op: Binary_Op) {
	if op == .And_Not {
		append_message(state, diagnostic.Message{"SEM010", .Error, point, "Operator '&~' is only allowed with integers and bit sets", nil, nil, "Use an integer or bit-set operand."})
	} else {
		emit_integers_bools_bitsets(state, point, op_text(op))
	}
}

@(private="package", require_results)
is_bitwise_side :: proc(side: Side) -> bool {
	return side.class == .Untyped_Int || side.class == .Integer
}

// Boolean bitwise operations: & is and, | is or, and ~ is inequality.
@(private="package", require_results)
check_bitwise_bool :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if !is_bool_side(lhs) || !is_bool_side(rhs) {
		convert_bool_mixed(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, drained(state)
	}
	bool_type := lhs.type
	if lhs.type == 0 || lhs.boolean_result {
		bool_type = rhs.type
	}
	flexible := (lhs.type == 0 || lhs.boolean_result) && (rhs.type == 0 || rhs.boolean_result)
	if !lhs.has_text || !rhs.has_text {
		if bool_type == 0 { bool_type = lhs.type }
		return Operand{type = bool_type, boolean_result = flexible}, drained(state)
	}
	a := lhs.text == "true"
	b := rhs.text == "true"
	held := false
	switch op {
	case .Bit_And:
		held = a && b
	case .Bit_Or:
		held = a || b
	case .Bit_Xor:
		held = a != b
	case .And_Not:
		held = a && !b
	case .Add, .Sub, .Mul, .Quo, .Rem, .Shl, .Shr, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	return record_bool(artifact, bool_type, held, state)
}

@(private="package", require_results)
is_bool_side :: proc(side: Side) -> bool {
	return side.class == .Untyped_Bool || side.class == .Bool
}

@(private="package", require_results)
is_string_side :: proc(side: Side) -> bool {
	return side.class == .Untyped_String || side.class == .String
}

// Mixed boolean/non-boolean sides: reports the failed conversion toward
// the other domain, or a clash when both sides are typed. Both-untyped
// pairs delegate to untyped unification for the diagnostic. Exactly one
// side is boolean on entry; pairs never reach this helper.
@(private="package")
// Boolean-mixed conversion toward the typed side (or the right side
// when both are untyped): the converting side keeps its written
// spelling and span. Typed goals take the `got` tail except an
// untyped boolean toward a typed integer, which keeps the plain
// untyped-value shape; unmapped goal classes keep the legacy shape.
convert_bool_mixed :: proc(artifact: Artifact, op: Binary_Op, mismatch: Mismatch_Style, lhs, rhs: Side, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) {
	boolean := lhs
	outsider := rhs
	boolean_spelling := lhs_spelling
	boolean_span := lhs_span
	outsider_spelling := rhs_spelling
	outsider_span := rhs_span
	if is_bool_side(rhs) {
		boolean = rhs
		outsider = lhs
		boolean_spelling = rhs_spelling
		boolean_span = rhs_span
		outsider_spelling = lhs_spelling
		outsider_span = lhs_span
	}
	if boolean.boolean_result && (outsider.class == .Integer || outsider.class == .Float || outsider.class == .String) {
		goal := assign_source_name(artifact, outsider, description, scratch)
		shown, shown_ok := binary_shown(boolean_spelling, boolean, scratch)
		if !shown_ok {
			state.exhausted = true
			return
		}
		emit_boolean_result_conversion(state, boolean_span, shown, goal, boolean, outsider.class == .Integer, "SEM009", "Convert the value to the operand type explicitly.")
		return
	}
	if boolean.type == 0 && outsider.type == 0 {
		_, _ = unify_untyped(op, lhs, rhs, span, lhs_spelling, lhs_span, scratch, state)
		return
	}
	if outsider.type == 0 {
		shown, shown_ok := binary_shown(outsider_spelling, outsider, scratch)
		folded, folded_ok := convert_value(outsider, scratch)
		if !shown_ok || !folded_ok {
			state.exhausted = true
			return
		}
		suggest_false := untyped_zero_boolean_goal(artifact, boolean.type, outsider)
		if suggest_false && outsider.class == .Untyped_Float {folded = "0"}
		emit_binary_convert_hint(state, outsider_span, shown, assign_source_name(artifact, boolean, description, scratch), untyped_name(outsider), folded, suggest_false)
		return
	}
	if boolean.type == 0 {
		goal := assign_source_name(artifact, outsider, description, scratch)
		shown, shown_ok := binary_shown(boolean_spelling, boolean, scratch)
		if !shown_ok {
			state.exhausted = true
			return
		}
		if outsider.class == .Integer {
			emit_convert(state, boolean_span, shown, goal, untyped_name(boolean))
			return
		}
		if outsider.class == .Float || outsider.class == .Bool || outsider.class == .String {
			folded, folded_ok := convert_value(boolean, scratch)
			if !folded_ok {
				state.exhausted = true
				return
			}
			emit_binary_convert(state, boolean_span, shown, goal, untyped_name(boolean), folded)
			return
		}
		legacy_shown, legacy_ok := binary_shown(boolean_spelling, boolean, scratch)
		if !legacy_ok {
			state.exhausted = true
			return
		}
		emit_convert(state, boolean_span, legacy_shown, assign_source_name(artifact, outsider, description, scratch), untyped_name(boolean))
		return
	}
	report_mismatch(state, mismatch, artifact, op, lhs, rhs, span, whole_span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
}

// Renders conversion of an untyped boolean expression, whether or not
// it has a constant value. Integer goals suggest a composite for constants.
@(private="package")
emit_boolean_result_conversion :: proc(state: ^name_check_state, span: source.Span, spelling, goal: string, side: Side, integer_goal: bool, code, help: string) {
	message: string
	ok: bool
	if side.has_text && !integer_goal {
		message, ok = compose_got_convert(state, spelling, goal, "untyped bool", side.text)
	} else {
		message, ok = compose_convert(state, spelling, goal, "untyped bool")
		if ok && side.has_text && side.text == "false" && integer_goal {
			message, ok = compose_message(state, message, " - Did you want '{}'?", "")
		}
	}
	if !ok { state.exhausted = true; return }
	append_message(state, diagnostic.Message{code, .Error, span, message, nil, nil, help})
}

// Diagnostic rendering of a converted value: string bytes quote with
// double quotes, float bits decode to rationals, and every other
// canonical text renders bare. Copies live in scratch for the duration
// of the check.
@(private="package", require_results)
convert_value :: proc(side: Side, scratch: mem.Allocator) -> (string, bool) {
	if side.has_fp && !side.has_text {
		class, negative, class_error := const_float_classify(side.fp_bits, side.fp_width)
		if class_error != .None {
			return "", false
		}
		if class == .Nan {
			return "NaN", true
		}
		if class == .Inf {
			if negative {
				return "-Inf", true
			}
			return "Inf", true
		}
		decoded := make([]u8, 1024, scratch)
		if decoded == nil {
			return "", false
		}
		exact, exact_error := const_float_to_rational(side.fp_bits, side.fp_width, decoded, scratch)
		if exact_error != .None {
			return "", false
		}
		return exact, true
	}
	if side.class != .Untyped_String && side.class != .String {
		return side.text, true
	}
	if !side.has_text {
		return side.text, true
	}
	quoted := make([]u8, len(side.text) + 2, scratch)
	if quoted == nil {
		return "", false
	}
	quoted[0] = '"'
	copy(quoted[1:], side.text)
	quoted[len(quoted) - 1] = '"'
	return string(quoted), true
}

// Bitwise folding with a width check for typed domains.
@(private="package", require_results)
fold_bitwise :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, result_type: Type_ID, signed: bool, bits: u16, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if !lhs.has_text || !rhs.has_text {
		return Operand{type = result_type}, drained(state)
	}
	out := make([]u8, len(lhs.text) + len(rhs.text) + 16, scratch)
	defer delete(out, scratch)
	folded: string
	fold_error: Error
	switch op {
	case .Bit_And:
		folded, fold_error = const_bit_and(lhs.text, rhs.text, out, scratch)
	case .Bit_Or:
		folded, fold_error = const_bit_or(lhs.text, rhs.text, out, scratch)
	case .Bit_Xor:
		folded, fold_error = const_bit_xor(lhs.text, rhs.text, out, scratch)
	case .And_Not:
		folded, fold_error = const_bit_and_not(lhs.text, rhs.text, out, scratch)
	case .Add, .Sub, .Mul, .Quo, .Rem, .Shl, .Shr, .And, .Or, .Eq, .Ne, .Lt, .Le, .Gt, .Ge, .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	if fold_error != .None {
		return {}, state.diagnostics, fold_error
	}
	if result_type != 0 {
		if _, fit_error := const_to_integer(folded, signed, bits, description, scratch); fit_error != .None {
			emit_representable(state, span, folded, domain_name(typed_result_side(lhs, rhs, result_type)))
			return {}, drained(state)
		}
	}
	recorded, recorded_error := artifact_constant_integer(artifact, result_type, folded)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = result_type, constant = recorded}, drained(state)
}

@(private="package", require_results)
typed_result_side :: proc(lhs, rhs: Side, result_type: Type_ID) -> Side {
	if lhs.type == result_type {
		return lhs
	}
	return rhs
}

// Logical && and || over booleans with constant folding.
@(private="package", require_results)
check_logical :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = scratch
	if lhs.type != 0 && rhs.type != 0 && (lhs.class == .Other || rhs.class == .Other) && is_boolean_goal(artifact, lhs.type) && is_boolean_goal(artifact, rhs.type) {
		left, right := lhs, rhs
		left.class, right.class = .Bool, .Bool
		return check_logical(artifact, op, left, right, bool_type, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if lhs.class == .Other && rhs.class == .Untyped_Bool && is_boolean_goal(artifact, lhs.type) {
		boolean := lhs
		boolean.class = .Bool
		return check_logical(artifact, op, boolean, rhs, bool_type, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if rhs.class == .Other && lhs.class == .Untyped_Bool && is_boolean_goal(artifact, rhs.type) {
		boolean := rhs
		boolean.class = .Bool
		return check_logical(artifact, op, lhs, boolean, bool_type, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if (lhs.class == .Other && is_boolean_goal(artifact, lhs.type) && (rhs.class == .Integer || rhs.class == .Float || rhs.class == .String)) || (rhs.class == .Other && is_boolean_goal(artifact, rhs.type) && (lhs.class == .Integer || lhs.class == .Float || lhs.class == .String)) {
		report_mismatch(state, .Binary, artifact, op, lhs, rhs, span, span, lhs_span, lhs_spelling, rhs_spelling, description, scratch)
		return {}, drained(state)
	}
	if (lhs.class == .Other && is_boolean_goal(artifact, lhs.type) && (rhs.class == .Untyped_Int || rhs.class == .Untyped_Float)) || (rhs.class == .Other && is_boolean_goal(artifact, rhs.type) && (lhs.class == .Untyped_Int || lhs.class == .Untyped_Float)) {
		_, _ = unify_other(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		return {}, drained(state)
	}
	if !is_bool_side(lhs) || !is_bool_side(rhs) {
		if is_bool_side(lhs) != is_bool_side(rhs) {
			convert_bool_mixed(artifact, op, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
			return {}, drained(state)
		}
		emit_boolean_with(state, span, op_text(op))
		return {}, drained(state)
	}
	result_type := lhs.type
	if result_type == 0 || lhs.boolean_result {
		result_type = rhs.type
	}
	if result_type == 0 { result_type = bool_type }
	flexible := (lhs.type == 0 || lhs.boolean_result) && (rhs.type == 0 || rhs.boolean_result)
	if !lhs.has_text || !rhs.has_text {
		return Operand{type = result_type, boolean_result = flexible}, drained(state)
	}
	held := false
	if op == .And {
		held = lhs.text == "true" && rhs.text == "true"
	} else {
		held = lhs.text == "true" || rhs.text == "true"
	}
	result, count, err := record_bool(artifact, result_type, held, state)
	result.boolean_result = flexible
	return result, count, err
}

@(private="package", require_results)
record_bool :: proc(artifact: Artifact, bool_type: Type_ID, held: bool, state: ^name_check_state) -> (Operand, int, Error) {
	text := "false"
	if held {
		text = "true"
	}
	recorded, recorded_error := artifact_constant_boolean(artifact, bool_type, text)
	if recorded_error != .None {
		return {}, state.diagnostics, recorded_error
	}
	return Operand{type = bool_type, constant = recorded}, drained(state)
}

// Nil comparisons: `nil` against `nil` never compares, and
// equality against a non-nilable goal converts the nil spelling
// toward the goal while nilable goals (pointers, procedures,
// maps, slices, enums, bit sets, unions, `any`, `cstring`,
// `typeid`) compare for equality with no folding. Ordered
// operators never order against `nil`: a nilable goal on the
// right of the operator names the goal itself when it is not
// simply comparable (slices, maps, right-`nil` `any`), takes
// the pairwise shape for `typeid` from either side, concludes
// cleanly for right-`nil` `cstring`, and names `nil` otherwise,
// while a non-nilable goal converts the nil spelling toward
// the goal. Incomparability locates the whole comparison and
// conversions locate the nil operand; comparison violations
// report `SEM009`. The caller routes only comparisons with at
// least one `Untyped_Nil` side here. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(private="package", require_results)
check_nil_compare :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	ordered := op == .Lt || op == .Le || op == .Gt || op == .Ge
	nil_left := lhs.class == .Untyped_Nil
	nil_right := rhs.class == .Untyped_Nil
	if nil_left && nil_right {
		emit_compare_nil(state, whole_span, op)
		return {}, drained(state)
	}
	other := rhs
	nil_side := lhs
	nil_span := lhs_span
	nil_spelling := lhs_spelling
	if nil_right && !nil_left {
		other = lhs
		nil_side = rhs
		nil_span = rhs_span
		nil_spelling = rhs_spelling
	}
	if is_array_side(artifact, other) {
		_, element, shape_ok := array_shape(artifact, other.type)
		if shape_ok {
			leaf, leaf_ok := array_leaf_type(artifact, element)
			if leaf_ok && !is_array_side(artifact, Side{type = element}) {
				kind, kind_ok := canonical_type_kind(artifact, leaf)
				if kind_ok && kind == .Union && compare_nil_accepts(artifact, leaf) {
					name := array_comparison_name(artifact, other, description, scratch)
					left_name, right_name := name, "untyped nil"
					if nil_left {left_name, right_name = right_name, left_name}
					emit_compare_mismatch(state, whole_span, left_name, right_name)
					return {}, drained(state)
				}
				if kind_ok && kind == .Union && !nil_left {
					goal := assign_goal_spelling(artifact, leaf, "", description, scratch)
					emit_convert(state, nil_span, nil_spelling, goal, untyped_name(nil_side))
					return {}, drained(state)
				}
				if kind_ok && (kind == .Slice || kind == .Map || kind == .Any) {
					name := array_comparison_name(artifact, other, description, scratch)
					emit_incomparable(state, whole_span, name, op)
					return {}, drained(state)
				}
				if kind_ok && (kind == .Pointer || kind == .Multi_Pointer || kind == .Raw_Pointer || kind == .Proc || kind == .CString || kind == .Typeid || kind == .Enum || kind == .Bit_Set) {
					if ordered {
						name := array_comparison_name(artifact, other, description, scratch)
						if rendered, ok := array_ordered_name(artifact, other.type, description, scratch, 0); ok {name = rendered}
						emit_compare_unordered(state, whole_span, op, name, name)
						return {}, drained(state)
					}
					return Operand{type = bool_type}, drained(state)
				}
			}
		}
	}
	nilable := false
	names_goal := false
	goal := ""
	if other.type != 0 {
		canonical, canonical_error := type_identity(artifact, other.type)
		if canonical_error != .None {
			return {}, state.diagnostics, canonical_error
		}
		nilable = compare_nil_accepts(artifact, canonical)
		if ordered && !nil_left && nilable && compare_nil_names_goal(artifact, canonical) {
			names_goal = true
			goal = assign_source_name(artifact, other, description, scratch)
		}
	}
	if ordered {
		if names_goal {
			emit_incomparable(state, whole_span, goal, op)
			return {}, drained(state)
		}
		// Ordered `nil` against the new plain kinds keeps each
		// kind's own shape: right-`nil` against `any` is not
		// simply comparable, `typeid` orders in the pairwise
		// shape from either side, and right-`nil` against
		// `cstring` concludes cleanly. Left-`nil` against `any`
		// or `cstring` keeps the nilable shape below; the
		// equality path accepts all three through the predicate
		// above.
		if other.type != 0 {
			if kind, kind_ok := canonical_type_kind(artifact, other.type); kind_ok {
				name := assign_source_name(artifact, other, description, scratch)
				if kind == .Union && nil_right && nilable {
					data, data_error := artifact_data(artifact)
					if data_error != .None {return {}, state.diagnostics, data_error}
					comparable, compare_error := map_key_type_rec(artifact, data, other.type, 0)
					if compare_error != .None {return {}, state.diagnostics, compare_error}
					if !comparable {
						emit_incomparable(state, whole_span, compare_pair_name(artifact, other, description, scratch), op)
						return {}, drained(state)
					}
				}
				if kind == .Any && nil_right {
					emit_incomparable(state, whole_span, name, op)
					return {}, drained(state)
				}
				if kind == .Typeid {
					emit_compare_unordered(state, whole_span, op, name, name)
					return {}, drained(state)
				}
				if kind == .CString && nil_right {
					return Operand{type = bool_type}, drained(state)
				}
			}
		}
		if nilable {
			emit_compare_nil(state, whole_span, op)
			return {}, drained(state)
		}
	} else if nilable {
		return Operand{type = bool_type}, drained(state)
	}
	goal_name := assign_source_name(artifact, other, description, scratch)
	if is_array_side(artifact, other) {goal_name = array_comparison_name(artifact, other, description, scratch)}
	if other.type != 0 {
		if kind, ok := canonical_type_kind(artifact, other.type); ok && kind == .Union {
			goal_name = assign_goal_spelling(artifact, other.type, "", description, scratch)
		}
	}
	emit_convert(state, nil_span, nil_spelling, goal_name, untyped_name(nil_side))
	return {}, drained(state)
}

// Whether a canonical comparison goal accepts `nil` for
// equality: the call-nilable goals plus unions, bit sets,
// `any`, `cstring`, and `typeid`, whose zero value is `nil`.
// Distinct bindings unwrap to their base. Kept separate from
// the call predicate because calls convert `nil` toward union
// goals through their own path.
@(private="package", require_results)
compare_nil_accepts :: proc(artifact: Artifact, canonical: Type_ID) -> bool {
	unwrapped, unwrap_ok := unwrap_distinct(artifact, canonical)
	if !unwrap_ok {
		return false
	}
	info, info_error := type_info(artifact, unwrapped)
	if info_error != .None {
		return false
	}
	#partial switch info.kind {
	case .Pointer, .Multi_Pointer, .Proc, .Map, .Slice, .Enum, .Bit_Set, .Any, .CString, .Typeid, .Raw_Pointer:
		return true
	case .Union:
		return goal_is_nilable(artifact, unwrapped)
	}
	return false
}

// Answers the canonical kind of one type for the `any`,
// `cstring`, and `typeid` checking arms: identity failures
// close the arm instead of guessing.
@(private="package", require_results)
canonical_type_kind :: proc(artifact: Artifact, id: Type_ID) -> (Type_Kind, bool) {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None || canonical == 0 {
		return .Invalid, false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return .Invalid, false
	}
	unwrapped := canonical
	if info.kind == .Distinct {
		nested, nested_ok := unwrap_distinct(artifact, canonical)
		if !nested_ok {
			return .Invalid, false
		}
		unwrapped = nested
	}
	nested_info, nested_error := type_info(artifact, unwrapped)
	if nested_error != .None {
		return .Invalid, false
	}
	return nested_info.kind, true
}

// Whether an ordered comparison with `nil` on the right names
// the goal instead of `nil`: slices and maps accept equality
// with `nil` but are not simply comparable, so ordering one
// reports the goal type at the whole comparison. Every other
// nilable goal names `nil`; `nil` on the left always names
// `nil`, so the caller checks this only for nil-right order.
@(private="package", require_results)
compare_nil_names_goal :: proc(artifact: Artifact, canonical: Type_ID) -> bool {
	unwrapped, unwrap_ok := unwrap_distinct(artifact, canonical)
	if !unwrap_ok {
		return false
	}
	info, info_error := type_info(artifact, unwrapped)
	if info_error != .None {
		return false
	}
	#partial switch info.kind {
	case .Map, .Slice:
		return true
	}
	return false
}

// Comparisons against `nil` from the driver: the driver keeps
// `nil` as an untyped marker instead of an operand, so this
// entry builds the nil side directly and classifies only the
// live side. Both-`nil` ignores the live operand and reports at
// the whole span; otherwise the nil side takes the caller's nil
// span and spelling. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_nil_comparison :: proc(artifact: Artifact, op: Binary_Op, live: Operand, live_spelling, nil_spelling: string, bool_type: Type_ID, span, whole_span, live_span, nil_span: source.Span, nil_first, both_nil: bool, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return {}, state.diagnostics, .Invalid_Kind
	}
	if fail := check_bool_type(artifact, bool_type); fail != .None {
		return {}, state.diagnostics, fail
	}
	nil_side := Side{class = .Untyped_Nil, text = nil_spelling, has_text = len(nil_spelling) > 0}
	if both_nil {
		return check_comparison(artifact, op, nil_side, nil_side, bool_type, span, whole_span, nil_span, nil_span, nil_spelling, nil_spelling, description, scratch, &state)
	}
	live_side, live_error := classify(artifact, live, description)
	if live_error != .None {
		return {}, state.diagnostics, live_error
	}
	if nil_first {
		return check_comparison(artifact, op, nil_side, live_side, bool_type, span, whole_span, nil_span, live_span, nil_spelling, live_spelling, description, scratch, &state)
	}
	return check_comparison(artifact, op, live_side, nil_side, bool_type, span, whole_span, live_span, nil_span, live_spelling, nil_spelling, description, scratch, &state)
}

// Non-comparison operators with a `nil` side from the driver:
// the driver keeps `nil` as an untyped marker instead of an
// operand, so this entry builds the nil side directly and
// classifies only the live side, mirroring check_nil_comparison.
// Both-`nil` keeps the numeric-only shape at a point at the
// operator; a typed live side converts `nil` toward its goal
// at the nil span unless the goal accepts `nil` (pointers,
// procedures, maps, slices, enums, bit sets, unions), which
// mismatches in the binary style at a point at the operator;
// an untyped live side converts toward the right side at the
// left span. Shifts aim a nil count at the untyped-integer
// count goal instead of the base type; a nil shift base
// checks only the count, since the reference reports count
// problems before base problems (a valid count reports
// nothing: the value stays untyped). Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_nil_binary :: proc(artifact: Artifact, op: Binary_Op, live: Operand, live_spelling, nil_spelling: string, op_span, live_span, nil_span: source.Span, nil_first, both_nil: bool, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return state.diagnostics, .Invalid_Kind
	}
	nil_side := Side{class = .Untyped_Nil, text = nil_spelling, has_text = len(nil_spelling) > 0}
	point := source.Span{op_span.file, op_span.start, op_span.start}
	count_goal := Side{class = .Untyped_Int}
	if both_nil {
		if op == .Shl || op == .Shr {
			shown, shown_ok := binary_shown(nil_spelling, nil_side, scratch)
			if !shown_ok {
				state.exhausted = true
				return state.diagnostics, .None
			}
			emit_convert(&state, nil_span, shown, untyped_name(count_goal), untyped_name(nil_side))
			return state.diagnostics, .None
		}
		if op == .Bit_And || op == .Bit_Or || op == .Bit_Xor || op == .And_Not {
			emit_bitwise_domain(&state, point, op)
			return drained(&state)
		}
		emit_numeric_only(&state, point, op)
		return state.diagnostics, .None
	}
	live_side, live_error := classify(artifact, live, description)
	if live_error != .None {
		return state.diagnostics, live_error
	}
	if (op == .Shl || op == .Shr) && nil_first && !both_nil {
		_, _, _, _, count_error := check_shift_count(live_side, live_span, live_spelling, description, scratch, &state, false)
		if count_error != .None {
			return state.diagnostics, count_error
		}
		return state.diagnostics, .None
	}
	if live.type == 0 {
		if nil_first {
			shown, shown_ok := binary_shown(nil_spelling, nil_side, scratch)
			if !shown_ok {
				state.exhausted = true
				return state.diagnostics, .None
			}
			emit_convert(&state, nil_span, shown, untyped_name(live_side), untyped_name(nil_side))
		} else {
			shown, shown_ok := binary_shown(live_spelling, live_side, scratch)
			if !shown_ok {
				state.exhausted = true
				return state.diagnostics, .None
			}
			emit_convert(&state, live_span, shown, untyped_name(nil_side), untyped_name(live_side))
		}
		return state.diagnostics, .None
	}
	if (op == .Shl || op == .Shr) && !nil_first {
		shown, shown_ok := binary_shown(nil_spelling, nil_side, scratch)
		if !shown_ok {
			state.exhausted = true
			return state.diagnostics, .None
		}
		emit_convert(&state, nil_span, shown, untyped_name(count_goal), untyped_name(nil_side))
		return state.diagnostics, .None
	}
	canonical, canonical_error := type_identity(artifact, live.type)
	if canonical_error != .None {
		return state.diagnostics, canonical_error
	}
	if compare_nil_accepts(artifact, canonical) {
		if nil_first {
			emit_binary_mismatch(&state, point, op, nil_spelling, live_spelling, untyped_name(nil_side), assign_source_name(artifact, live_side, description, scratch))
		} else {
			emit_binary_mismatch(&state, point, op, live_spelling, nil_spelling, assign_source_name(artifact, live_side, description, scratch), untyped_name(nil_side))
		}
		return state.diagnostics, .None
	}
	shown, shown_ok := binary_shown(nil_spelling, nil_side, scratch)
	if !shown_ok {
		state.exhausted = true
		return state.diagnostics, .None
	}
	emit_convert(&state, nil_span, shown, assign_source_name(artifact, live_side, description, scratch), untyped_name(nil_side))
	return state.diagnostics, .None
}

// Unary operators over `nil` from the driver: the driver keeps
// `nil` as an untyped marker instead of an operand, so this
// entry reports directly from the operator and the spelling.
// Signed negation and positive assertion name the spelling in
// the not-allowed shape at a point at the operator; logical
// not keeps the boolean-only shape; complement keeps the
// integers-booleans-bitsets shape. Address and dereference
// never arrive here: their own checkers own `nil` sides.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_nil_unary :: proc(op: Unary_Op, nil_spelling: string, op_span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return state.diagnostics, .Invalid_Kind
	}
	point := source.Span{op_span.file, op_span.start, op_span.start}
	switch op {
	case .Pos:
		emit_unary_nil(&state, point, "+", nil_spelling)
	case .Neg:
		emit_unary_nil(&state, point, "-", nil_spelling)
	case .Not:
		emit_boolean_only(&state, point, "!", nil_spelling, false, scratch)
	case .Complement:
		emit_integers_bools_bitsets(&state, point, "~")
	case .Invalid:
		return state.diagnostics, .Invalid_Kind
	}
	return state.diagnostics, .None
}

// Unary sign over `nil`: the reference names the written
// spelling in the not-allowed shape, so the head composes
// exactly like the call-operand shape with a correction in
// the unary voice.
@(private="package")
emit_unary_nil :: proc(state: ^name_check_state, span: source.Span, symbol, spelling: string) {
	message, message_ok := compose_unary_call_operand(state, symbol, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Use a typed operand."})
}

@(private="package")
emit_compare_nil :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_not_comparable(state, "untyped nil", op_text(op))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Compare nilable values for equality only."})
}

// Ordered comparison against a nilable goal that is not simply
// comparable: the reference names the goal type (slices, maps)
// at the whole comparison instead of `nil`.
@(private="package")
emit_incomparable :: proc(state: ^name_check_state, span: source.Span, goal: string, op: Binary_Op) {
	message, message_ok := compose_not_comparable(state, goal, op_text(op))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Ordered operators need simply comparable operands."})
}

@(private="package", require_results)
compose_not_comparable :: proc(state: ^name_check_state, type_name, symbol: string) -> (string, bool) {
	before := "Cannot compare expression. Type '"
	middle := "' is not simply comparable, so operator '"
	after := "' is not defined for it."
	need := len(before) + len(type_name) + len(middle) + len(symbol) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], type_name)
	at += len(type_name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], symbol)
	at += len(symbol)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Names one side of a same-type ordered pair for the pairwise
// shape: the declared nominal name when one exists (`Value`,
// `S`, `P`, `D`), otherwise the structural rendering
// (`[2]int`). Scratch-owned; the caller drains.
@(private="package", require_results)
compare_pair_name :: proc(artifact: Artifact, side: Side, description: target.Description, scratch: mem.Allocator) -> string {
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error == .None {
			if nominal, nominal_ok := render_member_nominal(artifact, canonical, scratch); nominal_ok {
				return nominal
			}
		}
	}
	return assign_source_name(artifact, side, description, scratch)
}

// Same-canonical-type aggregate comparisons, which keep the
// established unification below for every other pairing:
// slices and maps are never simply comparable under equality
// or order, pointers order cleanly with no folding, structs,
// unions, procedures, and arrays take the pairwise ordered
// shape with nominal names, bit sets conclude cleanly for both
// equality and order, `any` names itself incomparable for both
// alike, and integer-base distinct values order like their
// base (folding only when both sides carry text). Mixed types
// and anything unmapped answer false so the caller keeps the
// legacy paths. The caller drains emitted diagnostics;
// scratch owns the rendered names for the call.
@(private="package", require_results)
check_same_aggregate :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, whole_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (done: bool, result: Operand, error: Error) {
	ordered := op == .Lt || op == .Le || op == .Gt || op == .Ge
	if lhs.type == 0 || rhs.type == 0 {
		return false, {}, .None
	}
	same, same_error := types_equal(artifact, lhs.type, rhs.type)
	if same_error != .None {
		return false, {}, .None
	}
	structural_union := !same && anon_unions_equal(artifact, lhs.type, rhs.type, scratch)
	if !same && !structural_union && !anon_structs_equal(artifact, lhs.type, rhs.type, scratch) {return false, {}, .None}
	canonical, canonical_error := type_identity(artifact, lhs.type)
	if canonical_error != .None {
		return false, {}, .None
	}
	canonical_info, canonical_info_error := type_info(artifact, canonical)
	if canonical_info_error != .None {
		return false, {}, .None
	}
	base := canonical
	if canonical_info.kind == .Distinct {
		unwrapped, unwrap_ok := unwrap_distinct(artifact, canonical)
		if !unwrap_ok {
			return false, {}, .None
		}
		base = unwrapped
	}
	info, info_error := type_info(artifact, base)
	if info_error != .None {
		return false, {}, .None
	}
	#partial switch info.kind {
	case .Slice, .Map:
		emit_incomparable(state, whole_span, assign_source_name(artifact, lhs, description, scratch), op)
		return true, {}, .None
	case .Pointer, .Multi_Pointer, .Raw_Pointer:
		if ordered {
			return true, Operand{type = bool_type}, .None
		}
	case .Array, .Struct, .Union:
		data, data_error := artifact_data(artifact)
		if data_error != .None {return true, {}, data_error}
		comparable, comparable_error := map_key_type_rec(artifact, data, lhs.type, 0)
		if comparable_error != .None {return true, {}, comparable_error}
		if !comparable {
			name := compare_pair_name(artifact, lhs, description, scratch)
			if name == "the operand type" {
				if rendered, ok := render_member_type(artifact, lhs.type, description, scratch); ok {name = rendered}
			}
			emit_incomparable(state, whole_span, name, op)
			return true, {}, .None
		}
		if structural_union {return true, Operand{type = bool_type}, .None}
		if ordered {
			emit_compare_unordered(state, whole_span, op, compare_pair_name(artifact, lhs, description, scratch), compare_pair_name(artifact, rhs, description, scratch))
			return true, {}, .None
		}
	case .Proc:
		if ordered {
			emit_compare_unordered(state, whole_span, op, compare_pair_name(artifact, lhs, description, scratch), compare_pair_name(artifact, rhs, description, scratch))
			return true, {}, .None
		}
	// Bit sets compare cleanly for equality and order alike:
	// the reference accepts same-type `==` and `<` with no
	// folding and no diagnostics, so the arm concludes instead
	// of falling through to the legacy undefined shape.
	case .Bit_Set:
		return true, Operand{type = bool_type}, .None
	// `any` is never simply comparable: same-type equality and
	// order alike name it in the incomparable shape at the whole
	// comparison, matching the reference for `v == v` and `v < v`.
	case .Any:
		emit_incomparable(state, whole_span, assign_source_name(artifact, lhs, description, scratch), op)
		return true, {}, .None
	// `cstring` compares cleanly for equality and order alike:
	// the reference accepts `s == r` and `s < r` with no folding
	// and no diagnostics, so the arm concludes instead of
	// falling through to the legacy undefined shape.
	case .CString:
		return true, Operand{type = bool_type}, .None
	// `typeid` equality concludes cleanly while order takes the
	// pairwise shape: the reference accepts `t == u` but reports
	// `t < u` with the operator undefined between the two
	// identities at the whole comparison.
	case .Typeid:
		if ordered {
			emit_compare_unordered(state, whole_span, op, compare_pair_name(artifact, lhs, description, scratch), compare_pair_name(artifact, rhs, description, scratch))
			return true, {}, .None
		}
		return true, Operand{type = bool_type}, .None
	case .Integer:
		if ordered && canonical_info.kind == .Distinct {
			if lhs.has_text && rhs.has_text {
				folded, _, fold_error := fold_int_compare(artifact, op, lhs, rhs, bool_type, scratch, state)
				if fold_error != .None {
					return true, {}, fold_error
				}
				return true, folded, .None
			}
			return true, Operand{type = bool_type}, .None
		}
	}
	return false, {}, .None
}

// Comparisons fold across numerics, enums, and bools; strings compare
// without folding until string constants exist. Ordered comparisons
// reject booleans; NaN never equals, not even itself. `nil` sides
// check in the nil comparator above.
@(private="package", require_results)
check_comparison :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, span, whole_span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	ordered := op == .Lt || op == .Le || op == .Gt || op == .Ge
	if lhs.class == .Other && rhs.class == .Other && is_boolean_goal(artifact, lhs.type) && is_boolean_goal(artifact, rhs.type) {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None {return {}, state.diagnostics, equal_error}
		if equal {
			left, right := lhs, rhs
			left.class, right.class = .Bool, .Bool
			return check_comparison(artifact, op, left, right, bool_type, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		}
	}
	if lhs.class == .Other && rhs.class == .Untyped_Bool && is_boolean_goal(artifact, lhs.type) {
		boolean := lhs
		boolean.class = .Bool
		return check_comparison(artifact, op, boolean, rhs, bool_type, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if rhs.class == .Other && lhs.class == .Untyped_Bool && is_boolean_goal(artifact, rhs.type) {
		boolean := rhs
		boolean.class = .Bool
		return check_comparison(artifact, op, lhs, boolean, bool_type, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if lhs.class == .Untyped_Nil || rhs.class == .Untyped_Nil {
		return check_nil_compare(artifact, op, lhs, rhs, bool_type, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	}
	if is_bool_side(lhs) && is_bool_side(rhs) {
		if lhs.class != .Bool && lhs.class != .Untyped_Bool {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		if rhs.class != .Bool && rhs.class != .Untyped_Bool {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		if lhs.type != 0 && rhs.type != 0 && !lhs.boolean_result && !rhs.boolean_result {
			equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
			if equal_error != .None {
				return {}, state.diagnostics, equal_error
			}
			if !equal {
				emit_compare_mismatch(state, whole_span, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
				return {}, drained(state)
			}
		}
		if ordered {
			// Both sides boolean but ordered: the reference names
			// the operator with both domains. Untyped pairs keep
			// untyped names; any typed side lends its declared
			// name to both; incompatible fixed types were rejected above.
			left_flexible := lhs.type == 0 || lhs.boolean_result
			right_flexible := rhs.type == 0 || rhs.boolean_result
			if left_flexible && right_flexible {
				emit_compare_unordered(state, whole_span, op, "untyped bool", "untyped bool")
				return {}, drained(state)
			}
			typed := lhs
			if left_flexible {
				typed = rhs
			}
			name := assign_source_name(artifact, typed, description, scratch)
			emit_compare_unordered(state, whole_span, op, name, name)
			return {}, drained(state)
		}
		if !lhs.has_text || !rhs.has_text {
			return Operand{type = bool_type}, drained(state)
		}
		equal := lhs.text == rhs.text
		held := (op == .Eq) == equal
		return record_bool(artifact, bool_type, held, state)
	}
	if is_string_side(lhs) && is_string_side(rhs) {
		if !lhs.has_text || !rhs.has_text {
			return Operand{type = bool_type}, drained(state)
		}
		return record_bool(artifact, bool_type, compare_strings_hold(op, lhs.text, rhs.text), state)
	}
	if lhs.type != 0 && rhs.type != 0 {
		left_kind, left_ok := canonical_type_kind(artifact, lhs.type)
		right_kind, right_ok := canonical_type_kind(artifact, rhs.type)
		left_canonical, left_error := type_identity(artifact, lhs.type)
		right_canonical, right_error := type_identity(artifact, rhs.type)
		if left_ok && right_ok && left_error == .None && right_error == .None {
			left_info, left_info_error := type_info(artifact, left_canonical)
			right_info, right_info_error := type_info(artifact, right_canonical)
			if left_info_error == .None && right_info_error == .None && ((left_info.kind == .Raw_Pointer && (right_kind == .Pointer || right_kind == .Multi_Pointer || right_kind == .Raw_Pointer)) || (right_info.kind == .Raw_Pointer && (left_kind == .Pointer || left_kind == .Multi_Pointer || left_kind == .Raw_Pointer))) {
				return Operand{type = bool_type}, drained(state)
			}
		}
	}
	if done, found, same_error := check_same_aggregate(artifact, op, lhs, rhs, bool_type, whole_span, description, scratch, state); done {
		if same_error != .None {
			return {}, state.diagnostics, same_error
		}
		return found, drained(state)
	}
	if (lhs.boolean_result && lhs.constant == 0) != (rhs.boolean_result && rhs.constant == 0) {
		union_side, value_side := lhs, rhs
		value_span, spelling := rhs_span, rhs_spelling
		value_left := lhs.boolean_result && lhs.constant == 0
		if value_left {union_side, value_side = rhs, lhs; value_span, spelling = lhs_span, lhs_spelling}
		if kind, kind_ok := canonical_type_kind(artifact, union_side.type); kind_ok && kind == .Union {
			base, base_ok := unwrap_distinct(artifact, union_side.type)
			if !base_ok {return {}, state.diagnostics, .Invalid_Type}
			info, info_error := type_info(artifact, base)
			if info_error != .None {return {}, state.diagnostics, info_error}
			variants := make([dynamic]Type_ID, 0, 4, scratch)
			if variants == nil {return {}, state.diagnostics, .Allocation_Failed}
			if collect_error := collect_union_variants(artifact, info.members, &variants); collect_error != .None {return {}, state.diagnostics, collect_error}
			matches := make([dynamic]Type_ID, 0, len(variants), scratch)
			if len(variants) > 0 && matches == nil {return {}, state.diagnostics, .Allocation_Failed}
			has_any := false
			for variant in variants {
				if variant_kind, variant_ok := canonical_type_kind(artifact, variant); variant_ok && variant_kind == .Boolean {append(&matches, variant)}
				if variant_kind, variant_ok := canonical_type_kind(artifact, variant); variant_ok && variant_kind == .Any {has_any = true}
			}
			if len(matches) == 1 {
				data, data_error := artifact_data(artifact)
				if data_error != .None {return {}, state.diagnostics, data_error}
				comparable, compare_error := map_key_type_rec(artifact, data, union_side.type, 0)
				if compare_error != .None {return {}, state.diagnostics, compare_error}
				if !comparable {
					emit_incomparable(state, whole_span, compare_pair_name(artifact, union_side, description, scratch), op)
					return {}, drained(state)
				}
				if ordered {
					union_name := compare_pair_name(artifact, union_side, description, scratch)
					value_name := compare_pair_name(artifact, Side{type = matches[0]}, description, scratch)
					left_name, right_name := union_name, value_name
					if value_left {left_name, right_name = value_name, union_name}
					emit_compare_unordered(state, whole_span, op, left_name, right_name)
					return {}, drained(state)
				}
				return Operand{type = bool_type}, drained(state)
			}
			listed := variants[:]
			if len(matches) > 1 {listed = matches[:]}
			shown, shown_ok := binary_shown(spelling, value_side, scratch)
			if len(matches) == 0 && has_any {
				if !shown_ok {state.exhausted = true; return {}, drained(state)}
				emit_convert(state, value_span, shown, "any", "untyped bool")
				return {}, drained(state)
			}
			goal := compare_pair_name(artifact, union_side, description, scratch)
			head, head_ok := compose_convert(state, shown, goal, "untyped bool")
			notes, notes_ok := compare_union_notes(state, artifact, goal, listed, len(matches) > 1, description, scratch)
			if !shown_ok || !head_ok || !notes_ok {state.exhausted = true; return {}, drained(state)}
			append_message(state, diagnostic.Message{"SEM009", .Error, value_span, head, nil, notes, "Convert the value to the operand type explicitly."})
			return {}, drained(state)
		}
	}
	left_untyped := lhs.type == 0 || (lhs.boolean_result && lhs.constant != 0)
	right_untyped := rhs.type == 0 || (rhs.boolean_result && rhs.constant != 0)
	if (lhs.type != 0 && !left_untyped && right_untyped) || (rhs.type != 0 && !right_untyped && left_untyped) {
		union_side, value_side := lhs, rhs
		if left_untyped {union_side, value_side = rhs, lhs}
		if kind, kind_ok := canonical_type_kind(artifact, union_side.type); kind_ok && kind == .Union {
			trial_side := value_side
			if value_side.boolean_result {
				trial_side.type, trial_side.class, trial_side.boolean_result = 0, .Untyped_Bool, false
			}
			variant, variant_error := union_untyped_variant(artifact, union_side.type, trial_side, description, scratch)
			if variant_error != .None {return {}, state.diagnostics, variant_error}
			if variant != 0 {
				data, data_error := artifact_data(artifact)
				if data_error != .None {return {}, state.diagnostics, data_error}
				comparable, compare_error := map_key_type_rec(artifact, data, union_side.type, 0)
				if compare_error != .None {return {}, state.diagnostics, compare_error}
				if !comparable {
					emit_incomparable(state, whole_span, compare_pair_name(artifact, union_side, description, scratch), op)
					return {}, drained(state)
				}
				if ordered {
					union_name := compare_pair_name(artifact, union_side, description, scratch)
					value_name := compare_pair_name(artifact, Side{type = variant}, description, scratch)
					if value_name == "the operand type" {
						if rendered, ok := render_member_type(artifact, variant, description, scratch); ok {value_name = rendered}
					}
					left_name, right_name := union_name, value_name
					if left_untyped {left_name, right_name = value_name, union_name}
					emit_compare_unordered(state, whole_span, op, left_name, right_name)
					return {}, drained(state)
				}
				return Operand{type = bool_type}, drained(state)
			}
			if variant == 0 {
				base, base_ok := unwrap_distinct(artifact, union_side.type)
				if !base_ok {return {}, state.diagnostics, .Invalid_Type}
				data, data_error := artifact_data(artifact)
				if data_error != .None {return {}, state.diagnostics, data_error}
				conversion, conversion_error := convert_union_argument(artifact, data, base, trial_side, description, scratch)
				if conversion_error != .None {return {}, state.diagnostics, conversion_error}
				if conversion.close_variant != 0 && trial_side.class == .Untyped_Bool && is_integer_goal(artifact, conversion.close_variant) {
					value_span, spelling := rhs_span, rhs_spelling
					if left_untyped {value_span, spelling = lhs_span, lhs_spelling}
					shown, shown_ok := binary_shown(spelling, value_side, scratch)
					goal := target_spelling(artifact, conversion.close_variant, description)
					message, message_ok := compose_convert(state, shown, goal, conversion.source)
					if message_ok && value_side.text == "false" {
						message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")
					}
					if !shown_ok || !message_ok {state.exhausted = true; return {}, drained(state)}
					append_message(state, diagnostic.Message{"SEM009", .Error, value_span, message, nil, nil, "Convert the value to the operand type explicitly."})
					return {}, drained(state)
				}
				if conversion.list_variants != nil {
					value_span, spelling := rhs_span, rhs_spelling
					if left_untyped {value_span, spelling = lhs_span, lhs_spelling}
					shown, shown_ok := binary_shown(spelling, value_side, scratch)
					goal := compare_pair_name(artifact, union_side, description, scratch)
					head, head_ok := compose_convert(state, shown, goal, conversion.source)
					if head_ok && !conversion.list_ambiguous && (value_side.class == .Untyped_Int || value_side.class == .Untyped_Float) && value_side.has_text && zero_constant_text(value_side.text) {
						for listed_variant in conversion.list_variants {
							if listed_kind, listed_ok := canonical_type_kind(artifact, listed_variant); listed_ok && listed_kind == .Enum {
								head, head_ok = compose_message(state, head, " - Did you want 'nil'?", "")
								break
							}
						}
					}
					notes, notes_ok := compare_union_notes(state, artifact, goal, conversion.list_variants, conversion.list_ambiguous, description, scratch)
					if !shown_ok || !head_ok || !notes_ok {state.exhausted = true; return {}, drained(state)}
					append_message(state, diagnostic.Message{"SEM009", .Error, value_span, head, nil, notes, "Convert the value to the operand type explicitly."})
					return {}, drained(state)
				}
			}
		}
	}
	if lhs.type != 0 && rhs.type != 0 {
		left_kind, left_ok := canonical_type_kind(artifact, lhs.type)
		right_kind, right_ok := canonical_type_kind(artifact, rhs.type)
		if left_ok && right_ok && (left_kind == .Union) != (right_kind == .Union) {
			union_side, value_side := lhs, rhs
			if right_kind == .Union {union_side, value_side = rhs, lhs}
			matched, match_error := union_contains_type(artifact, union_side.type, value_side.type)
			if match_error != .None {return {}, state.diagnostics, match_error}
			if matched {
				data, data_error := artifact_data(artifact)
				if data_error != .None {return {}, state.diagnostics, data_error}
				for side in ([2]Side{lhs, rhs}) {
					comparable, compare_error := map_key_type_rec(artifact, data, side.type, 0)
					if compare_error != .None {return {}, state.diagnostics, compare_error}
					if !comparable {
						emit_incomparable(state, whole_span, compare_pair_name(artifact, side, description, scratch), op)
						return {}, drained(state)
					}
				}
				if ordered {
					emit_compare_unordered(state, whole_span, op, compare_pair_name(artifact, lhs, description, scratch), compare_pair_name(artifact, rhs, description, scratch))
					return {}, drained(state)
				}
				return Operand{type = bool_type}, drained(state)
			}
		}
	}
	if (array_has_any_leaf(artifact, lhs) && rhs.type == 0) || (array_has_any_leaf(artifact, rhs) && lhs.type == 0) {
		untyped, untyped_span, spelling := rhs, rhs_span, rhs_spelling
		if array_has_any_leaf(artifact, rhs) {untyped, untyped_span, spelling = lhs, lhs_span, lhs_spelling}
		if untyped.class == .Untyped_Int || untyped.class == .Untyped_Float || untyped.class == .Untyped_Bool {
			shown, shown_ok := binary_shown(spelling, untyped, scratch)
			if !shown_ok {state.exhausted = true; return {}, drained(state)}
			emit_convert(state, untyped_span, shown, "any", untyped_name(untyped))
			return {}, drained(state)
		}
	}
	if (array_has_any_leaf(artifact, lhs) && rhs.class == .Untyped_String) || (array_has_any_leaf(artifact, rhs) && lhs.class == .Untyped_String) {
		array_side := lhs
		if !array_has_any_leaf(artifact, lhs) {array_side = rhs}
		emit_incomparable(state, whole_span, array_comparison_name(artifact, array_side, description, scratch), op)
		return {}, drained(state)
	}
	// An `any` leaf makes an array comparison check each operand's
	// comparability before the ordinary mismatch, in source order.
	if lhs.type != 0 && rhs.type != 0 && (array_has_any_leaf(artifact, lhs) || array_has_any_leaf(artifact, rhs) || ((is_array_side(artifact, lhs) || is_array_side(artifact, rhs)) && (side_is_any(artifact, lhs) || side_is_any(artifact, rhs)))) {
		data, data_error := artifact_data(artifact)
		if data_error != .None {return {}, state.diagnostics, data_error}
		for side in ([2]Side{lhs, rhs}) {
			comparable, comparable_error := map_key_type_rec(artifact, data, side.type, 0)
			if comparable_error != .None {return {}, state.diagnostics, comparable_error}
			if !comparable {
				name := compare_pair_name(artifact, side, description, scratch)
				if is_array_side(artifact, side) {
					if rendered, ok := array_ordered_name(artifact, side.type, description, scratch, 0); ok {name = rendered}
				}
				emit_incomparable(state, whole_span, name, op)
				return {}, drained(state)
			}
		}
	}
	// An array and a matching leaf scalar reject incomparable operands
	// before broadcasting, naming the left operand's type.
	if lhs.type != 0 && rhs.type != 0 && is_array_side(artifact, lhs) != is_array_side(artifact, rhs) {
		array_side, scalar_side := lhs, rhs
		if !is_array_side(artifact, lhs) {array_side, scalar_side = rhs, lhs}
		_, elem, shape_ok := array_shape(artifact, array_side.type)
		if shape_ok {
			leaf, leaf_ok := array_leaf_type(artifact, elem)
			if leaf_ok {
				equal, equal_error := types_equal(artifact, leaf, scalar_side.type)
				if equal_error != .None {return {}, state.diagnostics, equal_error}
				if equal {
					data, data_error := artifact_data(artifact)
					if data_error != .None {return {}, state.diagnostics, data_error}
					comparable, comparable_error := map_key_type_rec(artifact, data, lhs.type, 0)
					if comparable_error != .None {return {}, state.diagnostics, comparable_error}
					if !comparable {
						name := assign_source_name(artifact, lhs, description, scratch)
						if name == "the operand type" {
							if rendered, ok := render_member_type(artifact, lhs.type, description, scratch); ok {name = rendered}
						}
						emit_incomparable(state, whole_span, name, op)
						return {}, drained(state)
					}
					if kind, kind_ok := canonical_type_kind(artifact, leaf); kind_ok && (kind == .Struct || kind == .Union || kind == .Proc) {
						if ordered {
							left_name := compare_pair_name(artifact, lhs, description, scratch)
							right_name := compare_pair_name(artifact, rhs, description, scratch)
							if is_array_side(artifact, lhs) {
								if rendered, ok := array_ordered_name(artifact, lhs.type, description, scratch, 0); ok {left_name = rendered}
							}
							if is_array_side(artifact, rhs) {
								if rendered, ok := array_ordered_name(artifact, rhs.type, description, scratch, 0); ok {right_name = rendered}
							}
							emit_compare_unordered(state, whole_span, op, left_name, right_name)
							return {}, drained(state)
						}
						return Operand{type = bool_type}, drained(state)
					}
				}
			}
		}
	}
	// `any` against any other typed side is never simply
	// comparable: the reference names the `any` side rather
	// than the left side at the whole comparison for `v == i`
	// and `i == v` alike. Untyped partners keep the conversion
	// below, so both sides must be typed here; arithmetic never
	// reaches this path and keeps its mismatch.
	if lhs.type != 0 && rhs.type != 0 {
		if kind, kind_ok := canonical_type_kind(artifact, lhs.type); kind_ok && kind == .Any {
			emit_incomparable(state, whole_span, assign_source_name(artifact, lhs, description, scratch), op)
			return {}, drained(state)
		}
		if kind, kind_ok := canonical_type_kind(artifact, rhs.type); kind_ok && kind == .Any {
			emit_incomparable(state, whole_span, assign_source_name(artifact, rhs, description, scratch), op)
			return {}, drained(state)
		}
	}
	domain, unified := unify_numeric(artifact, op, .Compare, lhs, rhs, span, whole_span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	if !lhs.has_text && !lhs.has_fp || !rhs.has_text && !rhs.has_fp {
		return Operand{type = bool_type}, drained(state)
	}
	if domain.float {
		return fold_float_compare(artifact, op, lhs, rhs, domain, bool_type, span, scratch, state)
	}
	return fold_int_compare(artifact, op, lhs, rhs, bool_type, scratch, state)
}

@(private="package", require_results)
fold_int_compare :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	order, order_error := const_cmp(lhs.text, rhs.text, scratch)
	if order_error != .None {
		return {}, state.diagnostics, order_error
	}
	return record_bool(artifact, bool_type, compare_holds(op, order), state)
}

@(private="package", require_results)
compare_holds :: proc "contextless" (op: Binary_Op, order: int) -> bool {
	switch op {
	case .Eq:
		return order == 0
	case .Ne:
		return order != 0
	case .Lt:
		return order < 0
	case .Le:
		return order <= 0
	case .Gt:
		return order > 0
	case .Ge:
		return order >= 0
	case .Add, .Sub, .Mul, .Quo, .Rem, .Shl, .Shr, .Bit_And, .Bit_Or, .Bit_Xor, .And_Not, .And, .Or, .Invalid:
		return false
	}
	return false
}

// Float comparison over exact texts and payload classes: NaN never
// equals, infinities compare by sign, finite values compare exactly.
@(private="package", require_results)
fold_float_compare :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, domain: Domain, bool_type: Type_ID, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = domain
	_ = span
	a_buffer := make([]u8, 384, scratch)
	defer delete(a_buffer, scratch)
	b_buffer := make([]u8, 384, scratch)
	defer delete(b_buffer, scratch)
	a_text, a_neg, a_class, a_ok := float_exact_text(artifact, lhs, a_buffer, scratch)
	b_text, b_neg, b_class, b_ok := float_exact_text(artifact, rhs, b_buffer, scratch)
	if !a_ok || !b_ok {
		return {}, state.diagnostics, .Invalid_Value
	}
	if a_class == .Nan || b_class == .Nan {
		return record_bool(artifact, bool_type, op == .Ne, state)
	}
	if a_class == .Inf || b_class == .Inf {
		return record_bool(artifact, bool_type, compare_inf(op, a_neg, a_class, b_neg, b_class), state)
	}
	order, order_error := const_cmp(a_text, b_text, scratch)
	if order_error != .None {
		return {}, state.diagnostics, order_error
	}
	return record_bool(artifact, bool_type, compare_holds(op, order), state)
}

// Unary plus is the identity over numerics, preserving type and value.
// Identity reuses the source constant: the type never changes. Bit sets
// take the reference spelling shape instead of the defined shape.
// Distinct bindings check through their numeric base; anything else
// non-numeric names the written operand at the operator point.
@(private="package", require_results)
check_unary_pos :: proc(artifact: Artifact, side: Side, span: source.Span, spelling: string, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = scratch
	if _, _, _, ok := matrix_shape(artifact, side.type); ok {
		return Operand{type = side.type}, drained(state)
	}
	if _, elem, ok := array_shape(artifact, side.type); ok {
		kind := array_element_kind(artifact, elem)
		if kind == .Boolean || kind == .String || kind == .Pointer || kind == .Bit_Set {
			emit_unary_not_allowed(state, span, "+", spelling)
			return {}, drained(state)
		}
		return Operand{type = side.type}, drained(state)
	}
	// Distinct bindings check through their numeric or enum base
	// when the operand carries no constant: the type answers
	// directly exactly like the unwrapped domain.
	if side.class == .Other && side.constant == 0 && !side.has_text && !side.has_fp {
		if unwrapped, unwrapped_ok := unwrap_distinct(artifact, side.type); unwrapped_ok {
			if unwrapped_info, unwrapped_error := type_info(artifact, unwrapped); unwrapped_error == .None {
				#partial switch unwrapped_info.kind {
				case .Integer, .Float, .Enum:
					return Operand{type = side.type}, drained(state)
				}
			}
		}
	}
	switch side.class {
	case .Untyped_Int, .Untyped_Float, .Integer, .Float, .Enum:
		return Operand{type = side.type, constant = side.constant}, drained(state)
	case .Bit_Set:
		emit_unary_bit_set(state, span, "+", spelling)
		return {}, drained(state)
	case .Untyped_Bool, .Bool, .Untyped_String, .String, .Other:
		emit_unary_not_allowed(state, span, "+", spelling)
		return {}, drained(state)
	case .Invalid, .Untyped_Nil:
		emit_unary_defined(state, span, "+", "numeric expressions")
		return {}, drained(state)
	}
	return {}, drained(state)
}

// Unary minus over numerics: integers and rationals negate exactly,
// float-bits flip the sign bit, and unsigned typed constants fail while
// enums and non-constants pass through. Bit sets take the reference
// spelling shape instead of the defined shape.
@(private="package", require_results)
check_unary_neg :: proc(artifact: Artifact, side: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if _, _, _, ok := matrix_shape(artifact, side.type); ok {
		return Operand{type = side.type}, drained(state)
	}
	if _, elem, ok := array_shape(artifact, side.type); ok {
		kind := array_element_kind(artifact, elem)
		if kind == .Boolean || kind == .String || kind == .Pointer || kind == .Bit_Set {
			emit_unary_not_allowed(state, span, "-", spelling)
			return {}, drained(state)
		}
		return Operand{type = side.type}, drained(state)
	}
	// Distinct bindings check through their numeric or enum base
	// when the operand carries no constant: the type answers
	// directly exactly like the unwrapped domain.
	if side.class == .Other && side.constant == 0 && !side.has_text && !side.has_fp {
		if unwrapped, unwrapped_ok := unwrap_distinct(artifact, side.type); unwrapped_ok {
			if unwrapped_info, unwrapped_error := type_info(artifact, unwrapped); unwrapped_error == .None {
				#partial switch unwrapped_info.kind {
				case .Integer, .Float, .Enum:
					return Operand{type = side.type}, drained(state)
				}
			}
		}
	}
	switch side.class {
	case .Untyped_Int, .Untyped_Float:
		if !side.has_text {
			return {}, state.diagnostics, .Invalid_Value
		}
		out := make([]u8, len(side.text) + 8, scratch)
		defer delete(out, scratch)
		negated, negated_error := const_neg(side.text, out, scratch)
		if negated_error != .None {
			return {}, state.diagnostics, negated_error
		}
		kind := Constant_Kind.Integer
		if is_rational_text(negated) {
			kind = .Rational
		}
		recorded, recorded_error := artifact_constant_text(artifact, 0, kind, negated)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{constant = recorded}, drained(state)
	case .Integer:
		if !side.has_text {
			return Operand{type = side.type}, drained(state)
		}
		if !side.signed {
			emit_unsigned_neg(state, span, side.text)
			return {}, drained(state)
		}
		out := make([]u8, len(side.text) + 8, scratch)
		defer delete(out, scratch)
		negated, negated_error := const_neg(side.text, out, scratch)
		if negated_error != .None {
			return {}, state.diagnostics, negated_error
		}
		if _, fit_error := const_to_integer(negated, true, side.bits, description, scratch); fit_error != .None {
			emit_representable(state, span, negated, domain_name(side))
			return {}, drained(state)
		}
		recorded, recorded_error := artifact_constant_integer(artifact, side.type, negated)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = side.type, constant = recorded}, drained(state)
	case .Float:
		if side.has_fp {
			payload := side.fp_bits ~ (u64(1) << float_sign_shift(side.fp_width))
			recorded, recorded_error := artifact_constant_bits(artifact, side.type, side.fp_width, payload)
			if recorded_error != .None {
				return {}, state.diagnostics, recorded_error
			}
			return Operand{type = side.type, constant = recorded}, drained(state)
		}
		if !side.has_text {
			return Operand{type = side.type}, drained(state)
		}
		out := make([]u8, len(side.text) + 8, scratch)
		defer delete(out, scratch)
		negated, negated_error := const_neg(side.text, out, scratch)
		if negated_error != .None {
			return {}, state.diagnostics, negated_error
		}
		kind := Constant_Kind.Rational
		if !is_rational_text(negated) {
			// A whole-valued negation (`-3.0`) keeps its float domain
			// with a unit denominator, matching literal recording.
			paired, paired_ok := const_unit_pair(negated, scratch)
			if !paired_ok {
				return {}, state.diagnostics, .Allocation_Failed
			}
			negated = paired
		}
		recorded, recorded_error := artifact_constant_text(artifact, side.type, kind, negated)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = side.type, constant = recorded}, drained(state)
	case .Enum:
		if !side.has_text {
			return Operand{type = side.type}, drained(state)
		}
		out := make([]u8, len(side.text) + 8, scratch)
		defer delete(out, scratch)
		negated, negated_error := const_neg(side.text, out, scratch)
		if negated_error != .None {
			return {}, state.diagnostics, negated_error
		}
		recorded, recorded_error := artifact_constant_integer(artifact, side.type, negated)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = side.type, constant = recorded}, drained(state)
	case .Bit_Set:
		emit_unary_bit_set(state, span, "-", spelling)
		return {}, drained(state)
	case .Untyped_Bool, .Bool, .Untyped_String, .String, .Other:
		emit_unary_not_allowed(state, span, "-", spelling)
		return {}, drained(state)
	case .Invalid, .Untyped_Nil:
		emit_unary_defined(state, span, "-", "numeric expressions")
		return {}, drained(state)
	}
	return {}, drained(state)
}

// Whether canonical text carries a rational slash.
@(private="package", require_results)
is_rational_text :: proc "contextless" (text: string) -> bool {
	for i in 0..<len(text) {
		if text[i] == '/' {
			return true
		}
	}
	return false
}

// Sign-bit position for a float width: mantissa plus exponent bits.
@(private="package", require_results)
float_sign_shift :: proc "contextless" (width: u16) -> u64 {
	switch width {
	case 16:
		return 15
	case 32:
		return 31
	case 64:
		return 63
	}
	return 0
}

// Logical not over booleans with constant folding. Integer
// operands take the reference suggestion notes naming the written
// spelling; every other kind keeps the head alone.
@(private="package", require_results)
check_unary_not :: proc(artifact: Artifact, input: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	side := input
	if side.class == .Other && side.type != 0 {
		if base, ok := unwrap_distinct(artifact, side.type); ok {
			if info, err := type_info(artifact, base); err == .None && info.kind == .Boolean {
				unwrapped, classify_error := classify(artifact, Operand{type = base, constant = side.constant}, description)
				if classify_error != .None { return {}, state.diagnostics, classify_error }
				side = unwrapped
			}
		}
	}
	if side.class != .Untyped_Bool && side.class != .Bool {
		integer := side.class == .Integer || side.class == .Untyped_Int
		emit_boolean_only(state, span, "!", spelling, integer, scratch)
		return {}, drained(state)
	}
	if !side.has_text {
		return Operand{type = side.type}, drained(state)
	}
	return record_bool(artifact, side.type, side.text == "false", state)
}

// Bitwise complement: typed integers flip within their width, typed
// booleans are always true, bit sets check without folding, and untyped
// constants fail naming their value.
@(private="package", require_results)
check_unary_complement :: proc(artifact: Artifact, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	switch side.class {
	case .Integer:
		if !side.has_text {
			return Operand{type = side.type}, drained(state)
		}
		out := make([]u8, len(side.text) + 16, scratch)
		defer delete(out, scratch)
		flipped, flipped_error := const_complement(side.text, side.signed, side.bits, out, scratch)
		if flipped_error != .None {
			return {}, state.diagnostics, flipped_error
		}
		recorded, recorded_error := artifact_constant_integer(artifact, side.type, flipped)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{type = side.type, constant = recorded}, drained(state)
	case .Bool:
		if !side.has_text {
			return Operand{type = side.type}, drained(state)
		}
		return record_bool(artifact, side.type, true, state)
	case .Untyped_Int, .Untyped_Float, .Untyped_String, .Untyped_Nil:
		value := side.text
		if side.class == .Untyped_String && side.has_text {
			quoted, quoted_ok := convert_value(side, scratch)
			if !quoted_ok {
				state.exhausted = true
				return {}, drained(state)
			}
			value = quoted
		}
		if !side.has_text {
			value = "?"
		}
		emit_untyped_complement(state, span, value)
		return {}, drained(state)
	case .Bit_Set:
		return Operand{type = side.type}, drained(state)
	case .Enum, .Untyped_Bool, .Float, .String, .Other, .Invalid:
		if _, _, elem, ok := matrix_shape(artifact, side.type); ok {
			if matrix_integer_elem(artifact, elem) {
				return Operand{type = side.type}, drained(state)
			}
		}
		if _, elem, ok := array_shape(artifact, side.type); ok {
			kind := array_element_kind(artifact, elem)
			if kind == .Integer || kind == .Boolean || kind == .Bit_Set {
				return Operand{type = side.type}, drained(state)
			}
		}
		emit_integers_bools_bitsets(state, span, "~")
		return {}, drained(state)
	}
	return {}, drained(state)
}

// SEM009 emitters: binary operator violations.
@(private="package")
emit_mismatch :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Mismatched types in binary expression.", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Convert one side to the other's type explicitly."})
}

// Reports one typed clash in the caller's mismatch style: binary
// wording naming the written expression with both operand domains
// at the operator span, or the comparison wording naming both
// domains across the whole binary. Binary callers pass the
// operator span as the whole span, which that style ignores.
@(private="package")
report_mismatch :: proc(state: ^name_check_state, style: Mismatch_Style, artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span, whole_span, lhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator) {
	if style == .Compare {
		left_name := assign_source_name(artifact, lhs, description, scratch)
		right_name := assign_source_name(artifact, rhs, description, scratch)
		if kind, ok := canonical_type_kind(artifact, lhs.type); ok && kind == .Union {left_name = compare_pair_name(artifact, lhs, description, scratch)}
		if kind, ok := canonical_type_kind(artifact, rhs.type); ok && kind == .Union {right_name = compare_pair_name(artifact, rhs, description, scratch)}
		emit_compare_mismatch(state, whole_span, left_name, right_name)
		return
	}
	left_name := assign_source_name(artifact, lhs, description, scratch)
	right_name := assign_source_name(artifact, rhs, description, scratch)
	if kind, ok := canonical_type_kind(artifact, lhs.type); ok && kind == .Union {left_name = compare_pair_name(artifact, lhs, description, scratch)}
	if kind, ok := canonical_type_kind(artifact, rhs.type); ok && kind == .Union {right_name = compare_pair_name(artifact, rhs, description, scratch)}
	emit_binary_mismatch(state, span, op, lhs_spelling, rhs_spelling, left_name, right_name)
}

// Typed clash outside comparisons: the reference names the written
// expression with both operand domains at a point at the operator.
// Missing spellings keep the legacy plain shape instead of
// guessing source text.
@(private="package")
emit_binary_mismatch :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op, lhs_spelling, rhs_spelling, lhs_name, rhs_name: string) {
	if len(lhs_spelling) == 0 || len(rhs_spelling) == 0 {
		emit_mismatch(state, span)
		return
	}
	message, message_ok := compose_binary_mismatch(state, lhs_spelling, op_text(op), rhs_spelling, lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Convert one side to the other's type explicitly."})
}

@(private="package", require_results)
compose_binary_mismatch :: proc(state: ^name_check_state, lhs_spelling, symbol, rhs_spelling, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Mismatched types in binary expression '"
	middle := "' : '"
	between := "' vs '"
	after := "'"
	need := len(before) + len(lhs_spelling) + 1 + len(symbol) + 1 + len(rhs_spelling) + len(middle) + len(lhs_name) + len(between) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], lhs_spelling)
	at += len(lhs_spelling)
	state.text[at] = ' '
	at += 1
	copy(state.text[at:], symbol)
	at += len(symbol)
	state.text[at] = ' '
	at += 1
	copy(state.text[at:], rhs_spelling)
	at += len(rhs_spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_compare_mismatch :: proc(state: ^name_check_state, span: source.Span, lhs_name, rhs_name: string) {
	message, message_ok := compose_compare_mismatch(state, lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Compare operands of the same type."})
}

@(private="package", require_results)
compose_compare_mismatch :: proc(state: ^name_check_state, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Cannot compare expression. Mismatched types '"
	middle := "' and '"
	after := "'."
	need := len(before) + len(lhs_name) + len(middle) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Ordered comparison over boolean sides: the reference names the
// operator with both operand domains.
@(private="package")
emit_compare_unordered :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op, lhs_name, rhs_name: string) {
	message, message_ok := compose_compare_unordered(state, op_text(op), lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Compare booleans for equality only."})
}

@(private="package", require_results)
compose_compare_unordered :: proc(state: ^name_check_state, symbol, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Cannot compare expression. Operator '"
	middle := "' not defined between the types '"
	between := "' and '"
	after := "'."
	need := len(before) + len(symbol) + len(middle) + len(lhs_name) + len(between) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], symbol)
	at += len(symbol)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_convert :: proc(state: ^name_check_state, span: source.Span, value, target, source: string) {
	message, message_ok := compose_convert(state, value, target, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Convert the value to the operand type explicitly."})
}

// Failed conversion toward a typed operand: the head quotes the
// converting side's written spelling with the typed goal and the
// untyped source, and the canonical fold follows `got`, matching
// the reference conversion shape in binary position.
@(private="package")
emit_binary_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string) {
	emit_binary_convert_hint(state, span, spelling, goal, source, folded, false)
}

@(private="package")
emit_binary_convert_hint :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Convert the value to the operand type explicitly."})
}

// Written spelling of a converting binary side for diagnostic
// heads: the driver's spelling when present, otherwise the
// canonical diagnostic rendering. The reference always quotes
// source, so the fallback keeps the historical rendering.
@(private="package", require_results)
binary_shown :: proc(spelling: string, side: Side, scratch: mem.Allocator) -> (string, bool) {
	if len(spelling) > 0 {
		return spelling, true
	}
	return convert_value(side, scratch)
}

// Failed numeric conversion toward a typed operand: the head names
// the canonical value with the written spelling, the declared goal,
// and the untyped source. Integer goals carry the bound, negative,
// and suggestion notes; float goals stay head-only. Fractional
// rationals render through the truncation renderer in the head,
// matching the reference pair form.
@(private="package")
emit_binary_numeric :: proc(state: ^name_check_state, span: source.Span, untyped: Side, spelling, goal: string, notes: []string, scratch: mem.Allocator) {
	first := untyped.text
	if untyped.class == .Untyped_Float {
		rendered, render_error := render_cast_truncation(untyped.text, scratch)
		if render_error != .None {
			state.exhausted = true
			return
		}
		first = rendered
	}
	shown, shown_ok := binary_shown(spelling, untyped, scratch)
	message, message_ok := compose_binary_numeric(state, first, shown, goal, untyped_name(untyped))
	if !shown_ok || !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, notes, "Pick a value the target type can represent."})
}

@(private="package", require_results)
compose_binary_numeric :: proc(state: ^name_check_state, first, spelling, goal, source: string) -> (string, bool) {
	before := "Cannot convert numeric value '"
	middle := "' from '"
	between := "' to '"
	domain := "' from '"
	after := "'"
	need := len(before) + len(first) + len(middle) + len(spelling) + len(between) + len(goal) + len(domain) + len(source) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], first)
	at += len(first)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], domain)
	at += len(domain)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Fractional value toward an integer goal in binary position: the
// written spelling with the truncation rendering.
@(private="package")
emit_binary_truncated :: proc(state: ^name_check_state, span: source.Span, spelling, goal, rendered: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, rendered)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Provide a whole value for the target type."})
}

@(private="package", require_results)
compose_convert :: proc(state: ^name_check_state, value, target, source: string) -> (string, bool) {
	before := "Cannot convert untyped value '"
	middle := "' to '"
	between := "' from '"
	after := "'"
	need := len(before) + len(value) + len(middle) + len(target) + len(between) + len(source) + len(after)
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
	copy(state.text[at:], target)
	at += len(target)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_undefined :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_message(state, "Operator '", op_text(op), "' is not defined for these operands.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use operands the operator accepts."})
}

// Rejected arithmetic over same-typed bit sets: the reference
// accepts `+` and `-` but reports `*` and `/` with the operator
// named against bit sets at a point at the operator.
@(private="package")
emit_bit_set_operator :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_message(state, "Operator '", op_text(op), "' is not allowed with bit sets")
	if !message_ok {
		state.exhausted = true
		return
	}
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Use '+' or '-' for bit sets."})
}

@(private="package")
DIVISION_BY_ZERO_TEXT :: "Division by zero not allowed"
@(private="package")
REMAINDER_BY_ZERO_TEXT :: "Division by zero through '%' not allowed"
@(private="package")
MODULO_BY_ZERO_TEXT :: "Division by zero through '%%' not allowed"

// Identifies division or remainder by zero in a semantic diagnostic batch.
@(require_results)
reported_zero_divisor :: proc(messages: []diagnostic.Message) -> bool {
	for message in messages {
		if message.code == "SEM009" && (message.message == DIVISION_BY_ZERO_TEXT || message.message == REMAINDER_BY_ZERO_TEXT || message.message == MODULO_BY_ZERO_TEXT) {return true}
	}
	return false
}

@(private="package")
emit_division_by_zero :: proc(state: ^name_check_state, span: source.Span, remainder: bool) {
	text := DIVISION_BY_ZERO_TEXT
	if remainder {text = REMAINDER_BY_ZERO_TEXT}
	emit_zero_divisor(state, span, text)
}

@(private="package")
emit_zero_divisor :: proc(state: ^name_check_state, span: source.Span, text: string) {
	message, message_ok := compose_message(state, text, "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Guard the divisor or use a nonzero constant."})
}

@(private="package")
emit_representable :: proc(state: ^name_check_state, span: source.Span, value, target: string) {
	message, message_ok := compose_representable(state, value, target)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Narrow the value to the operand width."})
}

@(private="package", require_results)
compose_representable :: proc(state: ^name_check_state, value, target: string) -> (string, bool) {
	before := "Numeric value '"
	middle := "' cannot be represented by '"
	after := "'."
	need := len(before) + len(value) + len(middle) + len(target) + len(after)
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
	copy(state.text[at:], target)
	at += len(target)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_integers_only :: proc(state: ^name_check_state, span: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use integer operands."})
}

@(private="package")
emit_numeric_only :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_message(state, "Operator '", op_text(op), "' is only allowed with numeric expressions")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use numeric operands."})
}

@(private="package")
emit_nonconstant_concat :: proc(state: ^name_check_state, span: source.Span, whole: bool) {
	message, message_ok := compose_message(state, "String concatenation is only allowed with constant strings", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Operator misuse locates a point at the operator, matching the
	// redeclaration point-span precedent, while a constant leading
	// side keeps the whole binary span it arrived with.
	point := span
	if !whole {
		point = source.Span{span.file, span.start, span.start}
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Concatenate constant strings only."})
}

@(private="package")
emit_shifted :: proc(state: ^name_check_state, span: source.Span, spelling: string, side: Side) {
	quoted := spelling
	if quoted == "" {
		quoted = side.text
	}
	message, message_ok := compose_message(state, "Shifted operand '", quoted, "' must be an integer")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Shift an integer value."})
}

// Exact shift of a rational pair text into the caller's buffer: left
// shifts scale the numerator, right shifts scale the denominator, so
// `3/2 << 1` folds to `6/2`. A zero numerator folds to integer zero,
// which stays a valid pool text where `0/den` would not.
@(private="package", require_results)
fold_float_shift :: proc(op: Binary_Op, text: string, count: u64, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	slash := -1
	for i in 0..<len(text) {
		if text[i] == '/' {
			slash = i
			break
		}
	}
	if slash <= 0 || slash == len(text) - 1 {
		return "", .Invalid_Value
	}
	num, num_error := parse_int(text[:slash], scratch)
	if num_error != .None {
		return "", num_error
	}
	defer big.int_destroy(&num)
	den, den_error := parse_int(text[slash + 1:], scratch)
	if den_error != .None {
		return "", den_error
	}
	defer big.int_destroy(&den)
	one: big.Int
	defer big.int_destroy(&one)
	if error := map_big_error(big.int_add_digit(&one, &one, 1, scratch)); error != .None {
		return "", error
	}
	scale: big.Int
	defer big.int_destroy(&scale)
	if error := map_big_error(big.int_shl(&scale, &one, int(count), scratch)); error != .None {
		return "", error
	}
	scaled: big.Int
	defer big.int_destroy(&scaled)
	if op == .Shl {
		if error := map_big_error(big.int_mul(&scaled, &num, &scale, scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_copy(&num, &scaled, false, scratch)); error != .None {
			return "", error
		}
	} else {
		if error := map_big_error(big.int_mul(&scaled, &den, &scale, scratch)); error != .None {
			return "", error
		}
		if error := map_big_error(big.int_copy(&den, &scaled, false, scratch)); error != .None {
			return "", error
		}
	}
	if zero, _ := big.int_is_zero(&num, scratch); zero {
		if len(out) == 0 {
			return "", .Too_Small
		}
		out[0] = '0'
		return string(out[:1]), .None
	}
	top, top_error := emit_int(&num, out, scratch)
	if top_error != .None {
		return "", top_error
	}
	if len(top) + 1 >= len(out) {
		return "", .Too_Small
	}
	bottom, bottom_error := emit_int(&den, out[len(top) + 1:], scratch)
	if bottom_error != .None {
		return "", bottom_error
	}
	out[len(top)] = '/'
	return string(out[:len(top) + 1 + len(bottom)]), .None
}

@(private="package")
emit_unsigned_count :: proc(state: ^name_check_state, span: source.Span, shown: string) {
	message, message_ok := compose_message(state, "Shift amount '", shown, "' must be an unsigned integer")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use an untyped or unsigned shift count."})
}

@(private="package")
emit_negative_count :: proc(state: ^name_check_state, span: source.Span, shown: string) {
	message, message_ok := compose_message(state, "Shift amount '", shown, "' cannot be negative")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use a non-negative shift count."})
}

@(private="package")
emit_shift_range :: proc(state: ^name_check_state, span: source.Span, shown: string) {
	message, message_ok := compose_message(state, "Shift amount '", shown, "' must be <= 1024")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use a shift count of 1024 or less."})
}

@(private="package")
emit_truncated_operand :: proc(state: ^name_check_state, span: source.Span, spelling, shown, goal: string) {
	side := spelling
	if side == "" {
		side = shown
	}
	message, message_ok := compose_truncated_value(state, side, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Shift by a whole count."})
}

@(private="package")
emit_boolean_only :: proc(state: ^name_check_state, span: source.Span, symbol, spelling: string, integer: bool, scratch: mem.Allocator) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed on boolean expressions")
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if integer && len(spelling) > 0 {
		composed, composed_ok := compose_not_suggestions(state, spelling, scratch)
		if !composed_ok {
			state.exhausted = true
			return
		}
		notes = composed
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, notes, "Use boolean operands."})
}

// `!` over an integer operand: the reference suggests comparing
// against zero with the written spelling, then the bitwise-not
// operator, before any other finding.
@(private="package", require_results)
compose_not_suggestions :: proc(state: ^name_check_state, spelling: string, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	head := "\tSuggestion: Did you mean to do one of the following?"
	tail := "\t\tUse of the bitwise not operator '~'?"
	before := "\t\t'"
	middle := " == 0'?"
	compare := make([]u8, len(before) + len(spelling) + len(middle), scratch)
	if compare == nil {
		return nil, false
	}
	at := 0
	copy(compare[at:], before)
	at += len(before)
	copy(compare[at:], spelling)
	at += len(spelling)
	copy(compare[at:], middle)
	at += len(middle)
	lines := make([dynamic]string, 0, 3, scratch)
	if lines == nil {
		return nil, false
	}
	append(&lines, head)
	append(&lines, string(compare))
	append(&lines, tail)
	return lines[:], true
}

@(private="package")
emit_boolean_with :: proc(state: ^name_check_state, span: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with boolean expressions")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use boolean operands."})
}

// SEM010 emitters: unary operator violations.
@(private="package")
emit_unary_defined :: proc(state: ^name_check_state, span: source.Span, symbol, kinds: string) {
	message, message_ok := compose_unary_defined(state, symbol, kinds)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Use an operand the operator accepts."})
}

// Rejected sign over bit sets: the reference names the written
// operand spelling in the not-allowed shape at a point at the
// operator, with no correction. The message composes exactly like
// the call-operand shape with the sign in the unary voice.
@(private="package")
emit_unary_bit_set :: proc(state: ^name_check_state, span: source.Span, symbol, spelling: string) {
	message, message_ok := compose_unary_call_operand(state, symbol, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM010", .Error, point, message, nil, nil, ""})
}

// Rejected signs over non-numeric operands: the reference names the
// written operand spelling in the not-allowed shape at a point at
// the operator, with no correction, for typed and untyped domains
// alike.
@(private="package")
emit_unary_not_allowed :: proc(state: ^name_check_state, span: source.Span, symbol, spelling: string) {
	message, message_ok := compose_unary_call_operand(state, symbol, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM010", .Error, point, message, nil, nil, ""})
}

@(private="package", require_results)
compose_unary_defined :: proc(state: ^name_check_state, symbol, kinds: string) -> (string, bool) {
	before := "Operator '"
	middle := "' is only allowed with "
	need := len(before) + len(symbol) + len(middle) + len(kinds)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], symbol)
	at += len(symbol)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], kinds)
	at += len(kinds)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one multi-result call used as a unary operand: no unary
// operator applies to several values at once, spelling the call.
@(require_results)
check_unary_call_operand :: proc(symbol, spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_unary_call_operand(&state, span, symbol, spelling)
	if state.exhausted {
		return 0, .Exhausted
	}
	return drained(&state)
}

@(private="package")
emit_unary_call_operand :: proc(state: ^name_check_state, span: source.Span, symbol, spelling: string) {
	message: string
	message_ok: bool
	switch symbol {
	case "!":
		message, message_ok = compose_message(state, "Operator '", symbol, "' is only allowed on boolean expressions")
	case "~":
		message, message_ok = compose_message(state, "Operator '", symbol, "' is only allowed with integers, booleans, or bit sets")
	case:
		message, message_ok = compose_unary_call_operand(state, symbol, spelling)
	}
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Apply the operator to a single value."})
}

@(private="package", require_results)
compose_unary_call_operand :: proc(state: ^name_check_state, symbol, spelling: string) -> (string, bool) {
	before := "Operator '"
	middle := "' is not allowed with '"
	after := "'"
	need := len(before) + len(symbol) + len(middle) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], symbol)
	at += len(symbol)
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
emit_unsigned_neg :: proc(state: ^name_check_state, span: source.Span, value: string) {
	message, message_ok := compose_message(state, "A unsigned constant cannot be negated '-", value, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Negate a signed value."})
}

@(private="package")
emit_untyped_complement :: proc(state: ^name_check_state, span: source.Span, value: string) {
	message, message_ok := compose_message(state, "Bitwise not cannot be applied to untyped constants '~", value, "'.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Convert the value to a typed integer first."})
}

@(private="package")
emit_integers_bools_bitsets :: proc(state: ^name_check_state, span: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers, booleans, or bit sets")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM010", .Error, span, message, nil, nil, "Use an integer, boolean, or bit-set operand."})
}

// Infinity comparison by sign: equal infinities match, any infinity
// beats any finite value in its direction.
@(private="package", require_results)
compare_inf :: proc "contextless" (op: Binary_Op, a_neg: bool, a_class: Float_Class, b_neg: bool, b_class: Float_Class) -> bool {
	a_rank := 1
	if a_class == .Inf {
		a_rank = 2
	}
	if a_neg {
		a_rank = -a_rank
	}
	b_rank := 1
	if b_class == .Inf {
		b_rank = 2
	}
	if b_neg {
		b_rank = -b_rank
	}
	order := 0
	if a_rank < b_rank {
		order = -1
	} else if a_rank > b_rank {
		order = 1
	}
	return compare_holds(op, order)
}

// Remainder over integer domains only: enums, floats, and the rest fail
// with the integers-only diagnostic before unification.
@(private="package", require_results)
check_remainder :: proc(artifact: Artifact, lhs, rhs: Side, span, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	// Matrices never take `%`, even with scalars; fixed arrays
	// check through numeric unification instead.
	if is_matrix_side(artifact, lhs) || is_matrix_side(artifact, rhs) {
		point := source.Span{span.file, span.start, span.start}
		emit_matrix_operator(state, point, "%")
		return {}, drained(state)
	}
	if is_array_side(artifact, lhs) || is_array_side(artifact, rhs) {
		domain, unified := unify_numeric(artifact, .Rem, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
		if !unified {
			return {}, drained(state)
		}
		if domain.type == 0 {
			return {}, drained(state)
		}
		return Operand{type = domain.type}, drained(state)
	}
	if !is_integer_side(lhs) || !is_integer_side(rhs) {
		if (is_bool_side(lhs) || is_string_side(lhs)) && (is_bool_side(rhs) || is_string_side(rhs)) {
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		}
		if (is_bool_side(lhs) || is_bool_side(rhs) || is_string_side(lhs) || is_string_side(rhs)) && (lhs.type == 0 || rhs.type == 0) {
			// Conversion candidates (true % 1, b % 1, "a" % s): unification
			// reports the failed conversion below.
		} else if (lhs.class == .Other || rhs.class == .Other) && (lhs.type == 0 || rhs.type == 0) {
			// Aggregate candidates (s % 1): unification reports the
			// failed conversion below.
		} else if lhs.type != 0 && rhs.type != 0 {
			equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
			if equal_error == .None && !equal {
				emit_binary_mismatch(state, span, .Rem, lhs_spelling, rhs_spelling, assign_source_name(artifact, lhs, description, scratch), assign_source_name(artifact, rhs, description, scratch))
				return {}, drained(state)
			}
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		} else {
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		}
	}
	domain, unified := unify_numeric(artifact, .Rem, .Binary, lhs, rhs, span, span, lhs_span, rhs_span, lhs_spelling, rhs_spelling, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	return fold_integer(artifact, .Rem, lhs, rhs, domain, span, rhs_span, description, scratch, state)
}

@(private="package", require_results)
is_integer_side :: proc(side: Side) -> bool {
	return side.class == .Untyped_Int || side.class == .Integer
}

@(private="package", require_results)
op_text :: proc "contextless" (op: Binary_Op) -> string {
	switch op {
	case .Add:
		return "+"
	case .Sub:
		return "-"
	case .Mul:
		return "*"
	case .Quo:
		return "/"
	case .Rem:
		return "%"
	case .Shl:
		return "<<"
	case .Shr:
		return ">>"
	case .Bit_And:
		return "&"
	case .Bit_Or:
		return "|"
	case .Bit_Xor:
		return "~"
	case .And_Not:
		return "&~"
	case .And:
		return "&&"
	case .Or:
		return "||"
	case .Eq:
		return "=="
	case .Ne:
		return "!="
	case .Lt:
		return "<"
	case .Le:
		return "<="
	case .Gt:
		return ">"
	case .Ge:
		return ">="
	case .Invalid:
		return "?"
	}
	return "?"
}
