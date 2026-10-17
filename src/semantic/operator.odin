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
// typed operands may or may not be constant.
Operand :: struct {
	type:     Type_ID,
	constant: Constant_ID,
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
		return check_arithmetic(artifact, op, left, right, span, description, scratch, &state)
	case .Rem:
		return check_remainder(artifact, left, right, span, description, scratch, &state)
	case .Shl, .Shr:
		return check_shift(artifact, op, left, right, span, lhs_spelling, rhs_spelling, description, scratch, &state)
	case .Bit_And, .Bit_Or, .Bit_Xor, .And_Not:
		return check_bitwise(artifact, op, left, right, span, description, scratch, &state)
	case .And, .Or:
		return check_logical(artifact, op, left, right, bool_type, span, scratch, &state)
	case .Eq, .Ne, .Lt, .Le, .Gt, .Ge:
		return check_comparison(artifact, op, left, right, bool_type, span, description, scratch, &state)
	case .Invalid:
		return {}, state.diagnostics, .Invalid_Kind
	}
	return {}, state.diagnostics, .Invalid_Kind
}

// Checks a unary expression, recording a folded constant when possible.
@(require_results)
check_unary :: proc(artifact: Artifact, op: Unary_Op, operand: Operand, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (result: Operand, diagnostics: int, error: Error) {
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
		return check_unary_pos(artifact, side, span, scratch, &state)
	case .Neg:
		return check_unary_neg(artifact, side, span, description, scratch, &state)
	case .Not:
		return check_unary_not(artifact, side, span, scratch, &state)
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
			return Side{class = .Untyped_Bool, constant = operand.constant, text = text, has_text = true}, .None
		case .String:
			return Side{class = .Untyped_String, constant = operand.constant, text = text, has_text = true}, .None
		case .Empty, .Float_Bits:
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
	side := Side{type = canonical, constant = operand.constant}
	switch info.kind {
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
	case .Void, .Alias, .Distinct, .Poly, .Pointer, .Slice, .Array, .Map, .Struct, .Union, .Proc, .Invalid:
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
@(private="package", require_results)
unify_numeric :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class == .Other || rhs.class == .Other {
		emit_undefined(state, span, op)
		return {}, false
	}
	if lhs.class == .Enum || rhs.class == .Enum {
		return unify_enum(artifact, lhs, rhs, span, state)
	}
	if is_string_side(lhs) || is_string_side(rhs) {
		if is_string_side(lhs) && is_string_side(rhs) {
			emit_numeric_only(state, span, op)
			return {}, false
		}
		word := lhs
		outsider := rhs
		if is_string_side(rhs) {
			word = rhs
			outsider = lhs
		}
		if word.type == 0 && outsider.type == 0 {
			return unify_untyped(op, lhs, rhs, span, scratch, state)
		}
		if outsider.type == 0 {
			value, value_ok := convert_value(outsider, scratch)
			if !value_ok {
				state.exhausted = true
				return {}, false
			}
			emit_convert(state, span, value, domain_name(word), domain_name(outsider))
			return {}, false
		}
		if word.type == 0 {
			value, value_ok := convert_value(word, scratch)
			if !value_ok {
				state.exhausted = true
				return {}, false
			}
			emit_convert(state, span, value, domain_name(outsider), domain_name(word))
			return {}, false
		}
		emit_mismatch(state, span)
		return {}, false
	}
	if lhs.class == .Bit_Set || rhs.class == .Bit_Set {
		emit_undefined(state, span, op)
		return {}, false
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
			return unify_untyped(op, lhs, rhs, span, scratch, state)
		}
		if outsider.class == .Untyped_Bool {
			emit_numeric_only(state, span, op)
			return {}, false
		}
		convert_bool_mixed(op, boolean, outsider, span, scratch, state)
		return {}, false
	}
	ltyped := lhs.class == .Integer || lhs.class == .Float
	rtyped := rhs.class == .Integer || rhs.class == .Float
	if !ltyped && !rtyped {
		return unify_untyped(op, lhs, rhs, span, scratch, state)
	}
	if ltyped && rtyped {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			emit_mismatch(state, span)
			return {}, false
		}
		if lhs.class == .Float {
			return Domain{type = lhs.type, float = true, float_w = lhs.bits}, true
		}
		return Domain{type = lhs.type, signed = lhs.signed, bits = lhs.bits}, true
	}
	typed := lhs
	untyped := rhs
	if !ltyped {
		typed = rhs
		untyped = lhs
	}
	if untyped.class == .Untyped_Bool {
		emit_convert(state, span, untyped.text, domain_name(typed), "untyped bool")
		return {}, false
	}
	if typed.class == .Float {
		if _, float_error := const_to_float(untyped.text, typed.bits, scratch); float_error != .None {
			emit_convert(state, span, untyped.text, domain_name(typed), domain_name(untyped))
			return {}, false
		}
		return Domain{type = typed.type, float = true, float_w = typed.bits}, true
	}
	if _, fit_error := const_to_integer(untyped.text, typed.signed, typed.bits, description, scratch); fit_error != .None {
		emit_convert(state, span, untyped.text, domain_name(typed), domain_name(untyped))
		return {}, false
	}
	return Domain{type = typed.type, signed = typed.signed, bits = typed.bits}, true
}

// Untyped-only domain: integers stay integers, anything float becomes
// float, and booleans fail conversion to the numeric domain.
@(private="package", require_results)
unify_untyped :: proc(op: Binary_Op, lhs, rhs: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class != .Untyped_Int && lhs.class != .Untyped_Float && lhs.class != .Untyped_Bool && lhs.class != .Untyped_String {
		emit_undefined(state, span, op)
		return {}, false
	}
	if rhs.class != .Untyped_Int && rhs.class != .Untyped_Float && rhs.class != .Untyped_Bool && rhs.class != .Untyped_String {
		emit_undefined(state, span, op)
		return {}, false
	}
	if lhs.class == .Untyped_String || rhs.class == .Untyped_String {
		word := lhs
		other := rhs
		if rhs.class == .Untyped_String {
			word = rhs
			other = lhs
		}
		value, value_ok := convert_value(word, scratch)
		if !value_ok {
			state.exhausted = true
			return {}, false
		}
		emit_convert(state, span, value, untyped_name(other), "untyped string")
		return {}, false
	}
	if lhs.class == .Untyped_Bool && rhs.class == .Untyped_Bool {
		emit_numeric_only(state, span, op)
		return {}, false
	}
	if lhs.class == .Untyped_Bool || rhs.class == .Untyped_Bool {
		bad := lhs
		if lhs.class != .Untyped_Bool {
			bad = rhs
		}
		other := rhs
		if rhs.class == .Untyped_Bool {
			other = lhs
		}
		emit_convert(state, span, bad.text, untyped_name(other), "untyped bool")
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

// Enum unification: both sides the same enum stay in it; untyped values
// never convert to an enum and typed outsiders mismatch.
@(private="package", require_results)
unify_enum :: proc(artifact: Artifact, lhs, rhs: Side, span: source.Span, state: ^name_check_state) -> (Domain, bool) {
	if lhs.class == .Enum && rhs.class == .Enum {
		equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
		if equal_error != .None || !equal {
			emit_mismatch(state, span)
			return {}, false
		}
		return Domain{type = lhs.type, enum_type = lhs.type, signed = lhs.signed, bits = lhs.bits}, true
	}
	bad := rhs
	if rhs.class == .Enum {
		bad = lhs
	}
	if bad.type == 0 {
		emit_convert(state, span, bad.text, "the operand type", domain_name(bad))
		return {}, false
	}
	emit_mismatch(state, span)
	return {}, false
}

// Rendered domain name for diagnostics: builtin spellings where known,
// "the operand type" where a printer would be needed.
@(private="package", require_results)
domain_name :: proc "contextless" (side: Side) -> string {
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
		return "bool"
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
// classification records, and a procedure value renders its
// signature from the parameter/result scopes. Aliases resolve
// through type identity; nominal types and anything unrenderable
// keep the domain_name rendering, so distinct and enum sources are
// unchanged. Procedure renderings are scratch-owned and live as long
// as the caller's diagnostics.
@(private="package", require_results)
assign_source_name :: proc(artifact: Artifact, side: Side, scratch: mem.Allocator) -> string {
	if side.type != 0 {
		canonical, canonical_error := type_identity(artifact, side.type)
		if canonical_error == .None {
			info, info_error := type_info(artifact, canonical)
			if info_error == .None && info.kind == .Integer && info.bits == 0 {
				return integer_name(info.signed, 0)
			}
			if info_error == .None && info.kind == .Proc {
				if rendered, rendered_ok := render_proc_source(artifact, info, scratch); rendered_ok {
					return rendered
				}
			}
		}
	}
	return domain_name(side)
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
// anything beyond booleans, integers, floats, and strings, or any
// unreadable scope or pool text, fails closed to the domain_name
// fallback. The `c` convention normalizes to `cdecl` and `odin`
// stays omitted per reference probes; other conventions render
// verbatim with their stored quoting stripped.
@(private="package", require_results)
render_proc_source :: proc(artifact: Artifact, info: Type_Info, scratch: mem.Allocator) -> (string, bool) {
	params: [32]Type_ID
	param_count, param_ok := proc_source_members(artifact, info.params, params[:])
	if !param_ok {
		return "", false
	}
	results: [32]Type_ID
	result_count, result_ok := proc_source_members(artifact, info.results, results[:])
	if !result_ok {
		return "", false
	}
	param_names: [32]string
	for i in 0..<param_count {
		name, name_ok := proc_source_element(artifact, params[i])
		if !name_ok {
			return "", false
		}
		param_names[i] = name
	}
	result_names: [32]string
	for i in 0..<result_count {
		name, name_ok := proc_source_element(artifact, results[i])
		if !name_ok {
			return "", false
		}
		result_names[i] = name
	}
	head, head_ok := proc_source_head(artifact, info, scratch)
	if !head_ok {
		return "", false
	}
	need := len(head) + 1
	for i in 0..<param_count {
		need += len(param_names[i]) + 2
	}
	need += 1
	tail := 0
	if result_count == 1 {
		tail = 4 + len(result_names[0])
	} else if result_count > 1 {
		tail = 5
		for i in 0..<result_count {
			tail += len(result_names[i]) + 2
		}
		tail += 1
	}
	out := make([]u8, need + tail, scratch)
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
	if result_count == 1 {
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

// Collects one procedure scope's member types in symbol order. Zero
// member types and overfull scopes fail closed.
@(private="package", require_results)
proc_source_members :: proc(artifact: Artifact, scope: Scope_ID, out: []Type_ID) -> (int, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, false
	}
	count := 0
	for symbol in data.symbols {
		if symbol.scope != scope {
			continue
		}
		if count >= len(out) || symbol.type == 0 {
			return 0, false
		}
		out[count] = symbol.type
		count += 1
	}
	return count, true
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
	case .Boolean:
		return "bool", true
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
	case .Invalid, .Void, .Alias, .Distinct, .Pointer, .Slice, .Array, .Map, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Poly:
		return "", false
	}
	return "", false
}

// Renders the `proc` head with the normalized convention and a
// trailing space: `proc`, `proc "cdecl"`, or `proc "stdcall"`. The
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
@(private="package", require_results)
check_arithmetic :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if is_string_side(lhs) && is_string_side(rhs) {
		if op == .Add {
			return fold_concat(artifact, lhs, rhs, span, scratch, state)
		}
		emit_numeric_only(state, span, op)
		return {}, drained(state)
	}
	domain, unified := unify_numeric(artifact, op, lhs, rhs, span, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	if domain.float {
		return fold_float(artifact, op, lhs, rhs, domain, span, description, scratch, state)
	}
	return fold_integer(artifact, op, lhs, rhs, domain, span, description, scratch, state)
}

// String concatenation over raw bytes: both sides must be constant,
// since the reference rejects runtime concatenation. The typed side
// wins when only one side is typed, and both untyped stay
// unconstrained.
@(private="package", require_results)
fold_concat :: proc(artifact: Artifact, lhs, rhs: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	result_type := lhs.type
	if result_type == 0 {
		result_type = rhs.type
	}
	if !lhs.has_text || !rhs.has_text {
		emit_nonconstant_concat(state, span)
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
fold_integer :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, domain: Domain, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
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
		emit_division_by_zero(state, span)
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
fold_float :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, domain: Domain, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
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
			emit_division_by_zero(state, span)
			return {}, drained(state)
		}
		if fold_error != .None {
			return {}, state.diagnostics, fold_error
		}
		recorded, recorded_error := artifact_constant_rational(artifact, 0, folded)
		if recorded_error != .None {
			return {}, state.diagnostics, recorded_error
		}
		return Operand{constant = recorded}, drained(state)
	}
	payload, fold_error := fold_float_typed(op, a_text, a_neg, a_class, b_text, b_neg, b_class, domain.float_w, scratch)
	if fold_error == .Division_By_Zero {
		emit_division_by_zero(state, span)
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
// spelling. Non-constant counts check but never fold.
@(private="package", require_results)
check_shift :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span: source.Span, lhs_spelling, rhs_spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if lhs.class == .Untyped_Bool || lhs.class == .Untyped_String {
		value, value_ok := convert_value(lhs, scratch)
		if !value_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_convert(state, span, value, "untyped integer", domain_name(lhs))
		return {}, drained(state)
	}
	if rhs.class == .Untyped_Bool || rhs.class == .Untyped_String {
		value, value_ok := convert_value(rhs, scratch)
		if !value_ok {
			state.exhausted = true
			return {}, drained(state)
		}
		emit_convert(state, span, value, "untyped integer", domain_name(rhs))
		return {}, drained(state)
	}
	if lhs.class != .Untyped_Int && lhs.class != .Untyped_Float && lhs.class != .Integer {
		emit_shifted(state, span, lhs_spelling, lhs)
		return {}, drained(state)
	}
	count_text, count, has_count, count_ok, count_error := check_shift_count(rhs, span, rhs_spelling, description, scratch, state, false)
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
// and truncate toward uint in compound assignment. Returns the count
// text for folding when the count is a known constant.
@(private="package", require_results)

check_shift_count :: proc(rhs: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, truncate_floats: bool) -> (text: string, count: u64, has_count: bool, ok: bool, error: Error) {
	switch rhs.class {
	case .Untyped_Int:
		if !rhs.has_text {
			return "", 0, false, false, .Invalid_Value
		}
		amount, amount_ok, amount_error := check_shift_range(rhs, span, spelling, description, scratch, state)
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
			emit_shift_range(state, span, quoted)
			return "", 0, false, false, .None
		}
		if value_error == .Overflow {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_shift_range(state, span, quoted)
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
			emit_truncated_operand(state, span, spelling, shown, "uint")
			return "", 0, false, false, .None
		}
		if value > 1024 {
			quoted, quoted_ok := quoted_shift_count(state, rhs, spelling, scratch)
			if !quoted_ok {
				state.exhausted = true
				return "", 0, false, false, .None
			}
			emit_shift_range(state, span, quoted)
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
			emit_unsigned_count(state, span, quoted)
			return "", 0, false, false, .None
		}
		if !rhs.has_text {
			return "", 0, false, true, .None
		}
		amount, amount_ok, amount_error := check_shift_range(rhs, span, spelling, description, scratch, state)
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
		emit_unsigned_count(state, span, quoted)
		return "", 0, false, false, .None
	}
	return "", 0, false, false, .None
}

// Parses an integer shift count against [0, 1024], naming the value in
// both diagnostics.
@(private="package", require_results)
check_shift_range :: proc(side: Side, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (count: u64, ok: bool, error: Error) {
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
		emit_negative_count(state, span, shown)
		return 0, false, .None
	}
	parsed, parsed_error := const_to_integer(side.text, false, 64, description, scratch)
	if parsed_error == .Overflow {
		emit_shift_range(state, span, shown)
		return 0, false, .None
	}
	if parsed_error != .None {
		return 0, false, parsed_error
	}
	if parsed > 1024 {
		emit_shift_range(state, span, shown)
		return 0, false, .None
	}
	return parsed, true, .None
}

// Bitwise &, |, ~ (xor), and &~ over integers, same-enum pairs, and
// bools. Untyped negatives fold with infinite two's-complement
// semantics; typed results range-check against their width.
@(private="package", require_results)
check_bitwise :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if is_bool_side(lhs) || is_bool_side(rhs) {
		return check_bitwise_bool(artifact, op, lhs, rhs, span, scratch, state)
	}
	if is_string_side(lhs) || is_string_side(rhs) {
		emit_integers_bools_bitsets(state, span, op_text(op))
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
	if !is_bitwise_side(lhs) || !is_bitwise_side(rhs) {
		emit_undefined(state, span, op)
		return {}, drained(state)
	}
	domain, unified := unify_numeric(artifact, op, lhs, rhs, span, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	if domain.float {
		emit_undefined(state, span, op)
		return {}, drained(state)
	}
	return fold_bitwise(artifact, op, lhs, rhs, domain.type, domain.signed, domain.bits, span, description, scratch, state)
}

@(private="package", require_results)
is_bitwise_side :: proc(side: Side) -> bool {
	return side.class == .Untyped_Int || side.class == .Integer
}

// Boolean bitwise as logic: & is and, | is or, ~ (xor) is inequality,
// and &~ masks with negation.
@(private="package", require_results)
check_bitwise_bool :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if !is_bool_side(lhs) || !is_bool_side(rhs) {
		convert_bool_mixed(op, lhs, rhs, span, scratch, state)
		return {}, drained(state)
	}
	bool_type := lhs.type
	if lhs.type == 0 {
		bool_type = rhs.type
	}
	if !lhs.has_text || !rhs.has_text {
		return Operand{type = bool_type}, drained(state)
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
convert_bool_mixed :: proc(op: Binary_Op, lhs, rhs: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) {
	boolean := lhs
	outsider := rhs
	if is_bool_side(rhs) {
		boolean = rhs
		outsider = lhs
	}
	if boolean.type == 0 && outsider.type == 0 {
		_, _ = unify_untyped(op, lhs, rhs, span, scratch, state)
		return
	}
	if outsider.type == 0 {
		value, value_ok := convert_value(outsider, scratch)
		if !value_ok {
			state.exhausted = true
			return
		}
		emit_convert(state, span, value, "bool", domain_name(outsider))
		return
	}
	if boolean.type == 0 {
		value, value_ok := convert_value(boolean, scratch)
		if !value_ok {
			state.exhausted = true
			return
		}
		emit_convert(state, span, value, domain_name(outsider), domain_name(boolean))
		return
	}
	emit_mismatch(state, span)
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
check_logical :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = scratch
	if !is_bool_side(lhs) || !is_bool_side(rhs) {
		if is_bool_side(lhs) != is_bool_side(rhs) {
			convert_bool_mixed(op, lhs, rhs, span, scratch, state)
			return {}, drained(state)
		}
		emit_boolean_with(state, span, op_text(op))
		return {}, drained(state)
	}
	if !lhs.has_text || !rhs.has_text {
		return Operand{type = bool_type}, drained(state)
	}
	held := false
	if op == .And {
		held = lhs.text == "true" && rhs.text == "true"
	} else {
		held = lhs.text == "true" || rhs.text == "true"
	}
	return record_bool(artifact, bool_type, held, state)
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

// Comparisons fold across numerics, enums, and bools; strings compare
// without folding until string constants exist. Ordered comparisons
// reject booleans; NaN never equals, not even itself.
@(private="package", require_results)
check_comparison :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Side, bool_type: Type_ID, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	ordered := op == .Lt || op == .Le || op == .Gt || op == .Ge
	if is_bool_side(lhs) && is_bool_side(rhs) {
		if lhs.class != .Bool && lhs.class != .Untyped_Bool {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		if rhs.class != .Bool && rhs.class != .Untyped_Bool {
			emit_mismatch(state, span)
			return {}, drained(state)
		}
		if ordered {
			emit_unordered_bool(state, span, op)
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
	domain, unified := unify_numeric(artifact, op, lhs, rhs, span, description, scratch, state)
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
// Identity reuses the source constant: the type never changes.
@(private="package", require_results)
check_unary_pos :: proc(artifact: Artifact, side: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = artifact
	_ = scratch
	switch side.class {
	case .Untyped_Int, .Untyped_Float, .Integer, .Float, .Enum:
		return Operand{type = side.type, constant = side.constant}, drained(state)
	case .Untyped_Bool, .Bool, .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		emit_unary_defined(state, span, "+", "numeric expressions")
		return {}, drained(state)
	}
	return {}, drained(state)
}

// Unary minus over numerics: integers and rationals negate exactly,
// float-bits flip the sign bit, and unsigned typed constants fail while
// enums and non-constants pass through.
@(private="package", require_results)
check_unary_neg :: proc(artifact: Artifact, side: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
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
			kind = .Integer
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
	case .Untyped_Bool, .Bool, .Untyped_String, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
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

// Logical not over booleans with constant folding.
@(private="package", require_results)
check_unary_not :: proc(artifact: Artifact, side: Side, span: source.Span, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	_ = scratch
	if side.class != .Untyped_Bool && side.class != .Bool {
		emit_boolean_only(state, span, "!")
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

@(private="package")
emit_convert :: proc(state: ^name_check_state, span: source.Span, value, target, source: string) {
	message, message_ok := compose_convert(state, value, target, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Convert the value to the operand type explicitly."})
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

@(private="package")
emit_division_by_zero :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Division by zero not allowed.", "", "")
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
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use integer operands."})
}

@(private="package")
emit_numeric_only :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_message(state, "Operator '", op_text(op), "' is only allowed with numeric expressions.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use numeric operands."})
}

@(private="package")
emit_nonconstant_concat :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "String concatenation is only allowed with constant strings", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Concatenate constant strings only."})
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
emit_boolean_only :: proc(state: ^name_check_state, span: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed on boolean expressions.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use boolean operands."})
}

@(private="package")
emit_boolean_with :: proc(state: ^name_check_state, span: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with boolean expressions.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Use boolean operands."})
}

@(private="package")
emit_unordered_bool :: proc(state: ^name_check_state, span: source.Span, op: Binary_Op) {
	message, message_ok := compose_message(state, "Operator '", op_text(op), "' is not defined between booleans.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, span, message, nil, nil, "Compare booleans for equality only."})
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

@(private="package", require_results)
compose_unary_defined :: proc(state: ^name_check_state, symbol, kinds: string) -> (string, bool) {
	before := "Operator '"
	middle := "' is only allowed with "
	after := "."
	need := len(before) + len(symbol) + len(middle) + len(kinds) + len(after)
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
	copy(state.text[at:], after)
	at += len(after)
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
	message, message_ok := compose_unary_call_operand(state, symbol, spelling)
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
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers, booleans, or bit sets.")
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
check_remainder :: proc(artifact: Artifact, lhs, rhs: Side, span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (Operand, int, Error) {
	if !is_integer_side(lhs) || !is_integer_side(rhs) {
		if (is_bool_side(lhs) || is_string_side(lhs)) && (is_bool_side(rhs) || is_string_side(rhs)) {
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		}
		if (is_bool_side(lhs) || is_bool_side(rhs) || is_string_side(lhs) || is_string_side(rhs)) && (lhs.type == 0 || rhs.type == 0) {
			// Conversion candidates (true % 1, b % 1, "a" % s): unification
			// reports the failed conversion below.
		} else if lhs.type != 0 && rhs.type != 0 {
			equal, equal_error := types_equal(artifact, lhs.type, rhs.type)
			if equal_error == .None && !equal {
				emit_mismatch(state, span)
				return {}, drained(state)
			}
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		} else {
			emit_integers_only(state, span, "%")
			return {}, drained(state)
		}
	}
	domain, unified := unify_numeric(artifact, .Rem, lhs, rhs, span, description, scratch, state)
	if !unified {
		return {}, drained(state)
	}
	return fold_integer(artifact, .Rem, lhs, rhs, domain, span, description, scratch, state)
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
