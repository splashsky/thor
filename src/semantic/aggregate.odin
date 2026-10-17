package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:math/big"
import "core:mem"

// Aggregate and member checking: enum values, union variants, bit-set
// bounds, array counts, layout tags, and target-explicit extents.
// Constructors record structure and fail closed on bad operands; the
// check_* procedures validate values and tag combinations against
// reference-probed rules (see aggregate-checking.md) and report
// SEM004 through SEM007 into caller buffers. Layout never consults the
// host: primitive sizes and aligns arrive in Primitive_Extents and
// pointer-sized widths in the target description. Nominal recursion
// terminates because only pointers cross back edges and their extent is
// fixed; a directly self-containing aggregate fails layout instead of
// recursing forever.

// One enum value: the Constant-kind member symbol with its integer
// constant, in declaration order. The constant carries the enum type.
Enum_Value :: struct {
	owner:  Type_ID,
	symbol: Symbol_ID,
	value:  Constant_ID,
}

// Range bounds for the interval form of a bit set. Both constants are
// integers; upper is exclusive for `..<` and inclusive for `..=`.
Bit_Set_Range :: struct {
	owner:     Type_ID,
	lower:     Constant_ID,
	upper:     Constant_ID,
	exclusive: bool,
}

// Validated layout policy for one struct or union. Absent aligns are 0;
// only attach_aggregate_policy writes rows, so stored policies already
// passed combinational validation and publish only re-checks shape.
Aggregate_Policy :: struct {
	owner:           Type_ID,
	layout:          Aggregate_Layout,
	nil_policy:      Nil_Policy,
	align:           u64,
	min_field_align: u64,
	max_field_align: u64,
}

// One enum entry from the driver: an optional explicit value constant
// of integer, rational, or float-bits kind with the entry span.
Enum_Entry :: struct {
	name:      string,
	value:     Constant_ID,
	has_value: bool,
	private:   bool,
	span:      source.Span,
}

// One union variant from the driver: the variant type with its span.
// Variants record as blank member symbols, so they never collide.
Union_Variant :: struct {
	type: Type_ID,
	span: source.Span,
}

// Raw aggregate tags from the driver, before validation. Align and
// clamp fields are u64 so out-of-range expressions fail validation
// rather than construction; has_* distinguishes an absent tag from an
// explicit zero, which the reference rejects.
Aggregate_Tags :: struct {
	packed:          bool,
	raw_union:       bool,
	no_nil:          bool,
	shared_nil:      bool,
	align:           u64,
	has_align:       bool,
	min_field_align: u64,
	has_min:         bool,
	max_field_align: u64,
	has_max:         bool,
}

// A size and align pair in bytes.
Extent :: struct {
	size:  u64,
	align: u64,
}

// Explicit primitive extents in bytes, built by the caller from target
// data. Zero means unmapped: layout over an unmapped primitive fails
// instead of falling back to host values.
Primitive_Extents :: struct {
	boolean:       Extent,
	int_8:         Extent,
	int_16:        Extent,
	int_32:        Extent,
	int_64:        Extent,
	int_128:       Extent,
	pointer_sized: Extent,
	float_16:      Extent,
	float_32:      Extent,
	float_64:      Extent,
}

// Builds an enum over a member scope with an integer base type. The
// base may be pointer-sized (bits 0), which is the untyped-enum
// default; values arrive later through check_enum_values.
@(require_results)
artifact_enum :: proc(artifact: Artifact, members: Scope_ID, base: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if members == 0 || u64(members) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	if base == 0 || u64(base) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if data.types[int(base) - 1].kind != .Integer {
		return 0, .Invalid_Kind
	}
	return append_type(data, Type_Info{kind = .Enum, members = members, elem_a = base})
}

// Builds a bit set and records its width in bits in count. Element form
// takes an enum type with no bounds; range form takes no element with
// integer lower and upper bound constants. The default backing (widths
// to 128 bits) applies when underlying is 0; an explicit underlying
// must be an integer or an array of integers covering the width.
@(require_results)
artifact_bit_set :: proc(artifact: Artifact, element: Type_ID, underlying: Type_ID, lower: Constant_ID, upper: Constant_ID, exclusive: bool, description: target.Description, scratch: mem.Allocator) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	width: u64
	if element != 0 {
		if u64(element) > u64(len(data.types)) {
			return 0, .Invalid_Type
		}
		if data.types[int(element) - 1].kind != .Enum {
			return 0, .Invalid_Type
		}
		if lower != 0 || upper != 0 {
			return 0, .Invalid_Value
		}
		measured, measure_error := enum_bit_width(data, element, scratch)
		if measure_error != .None {
			return 0, measure_error
		}
		width = measured
	} else {
		bounds, bounds_error := range_bit_width(data, lower, upper, exclusive, scratch)
		if bounds_error != .None {
			return 0, bounds_error
		}
		width = bounds
	}
	if underlying != 0 {
		if u64(underlying) > u64(len(data.types)) {
			return 0, .Invalid_Type
		}
		covered, covered_error := underlying_covers(data, underlying, width, description, scratch)
		if covered_error != .None {
			return 0, covered_error
		}
		if !covered {
			return 0, .Too_Small
		}
	} else if width > 128 {
		return 0, .Too_Small
	}
	id, id_error := append_type(data, Type_Info{kind = .Bit_Set, elem_a = element, elem_b = underlying, count = width})
	if id_error != .None {
		return 0, id_error
	}
	if element == 0 {
		if u64(len(data.bit_ranges)) >= u64(max(u32)) {
			return 0, .Too_Large
		}
		if reserve(&data.bit_ranges, len(data.bit_ranges) + 1) != nil {
			return 0, .Allocation_Failed
		}
		append(&data.bit_ranges, Bit_Set_Range{owner = id, lower = lower, upper = upper, exclusive = exclusive})
	}
	return id, .None
}

// Width in bits of an enum element: max minus min plus one, or 0 when
// no values are recorded yet.
@(private="package", require_results)
enum_bit_width :: proc(data: ^Artifact_Data, element: Type_ID, scratch: mem.Allocator) -> (u64, Error) {
	found := false
	low, high := "", ""
	for row in data.enum_values {
		if row.owner != element {
			continue
		}
		if u64(row.value) > u64(len(data.constants)) {
			return 0, .Dangling_Reference
		}
		constant := data.constants[int(row.value) - 1]
		text := pool_text(data, constant.text_off, constant.text_len)
		if !found {
			low, high, found = text, text, true
			continue
		}
		low_order, low_error := const_cmp(text, low, scratch)
		if low_error != .None {
			return 0, low_error
		}
		if low_order < 0 {
			low = text
		}
		high_order, high_error := const_cmp(text, high, scratch)
		if high_error != .None {
			return 0, high_error
		}
		if high_order > 0 {
			high = text
		}
	}
	if !found {
		return 0, .None
	}
	return range_width(high, low, false, scratch)
}

// Width in bits of a range element from bound constant IDs.
@(private="package", require_results)
range_bit_width :: proc(data: ^Artifact_Data, lower: Constant_ID, upper: Constant_ID, exclusive: bool, scratch: mem.Allocator) -> (u64, Error) {
	if lower == 0 || upper == 0 || u64(lower) > u64(len(data.constants)) || u64(upper) > u64(len(data.constants)) {
		return 0, .Invalid_Value
	}
	low_info := data.constants[int(lower) - 1]
	high_info := data.constants[int(upper) - 1]
	if low_info.kind != .Integer || high_info.kind != .Integer {
		return 0, .Invalid_Value
	}
	low := pool_text(data, low_info.text_off, low_info.text_len)
	high := pool_text(data, high_info.text_off, high_info.text_len)
	return range_width(high, low, exclusive, scratch)
}

// Width in bits from upper and lower canonical integer texts: the
// difference plus one for inclusive bounds. An inverted range fails.
@(private="package", require_results)
range_width :: proc(high, low: string, exclusive: bool, scratch: mem.Allocator) -> (u64, Error) {
	order, order_error := const_cmp(high, low, scratch)
	if order_error != .None {
		return 0, order_error
	}
	if order < 0 {
		return 0, .Invalid_Value
	}
	out := make([]u8, len(high) + len(low) + 8, scratch)
	defer delete(out, scratch)
	difference, difference_error := const_sub(high, low, out, scratch)
	if difference_error != .None {
		return 0, difference_error
	}
	description := target.Description{}
	span, span_error := const_to_integer(difference, true, 64, description, scratch)
	if span_error != .None {
		return 0, span_error
	}
	if exclusive {
		return span, .None
	}
	if span == max(u64) {
		return 0, .Overflow
	}
	return span + 1, .None
}

// Whether an explicit underlying type covers a bit-set width: an
// integer covers when its width fits, and an array of integers covers
// when element width times count fits.
@(private="package", require_results)
underlying_covers :: proc(data: ^Artifact_Data, underlying: Type_ID, width: u64, description: target.Description, scratch: mem.Allocator) -> (bool, Error) {
	info := data.types[int(underlying) - 1]
	canonical := info
	if info.kind == .Alias {
		target_id, target_ok := canonical_id(data, underlying)
		if !target_ok {
			return false, .Dangling_Reference
		}
		canonical = data.types[int(target_id) - 1]
	}
	if canonical.kind == .Integer {
		cover, cover_error := integer_bit_count(canonical, description)
		if cover_error != .None {
			return false, cover_error
		}
		return cover >= width, .None
	}
	if canonical.kind == .Array {
		elem := data.types[int(canonical.elem_a) - 1] if canonical.elem_a != 0 && u64(canonical.elem_a) <= u64(len(data.types)) else Type_Info{}
		if elem.kind == .Alias {
			target_id, target_ok := canonical_id(data, canonical.elem_a)
			if !target_ok {
				return false, .Dangling_Reference
			}
			elem = data.types[int(target_id) - 1]
		}
		if elem.kind != .Integer {
			return false, .Invalid_Type
		}
		cover, cover_error := integer_bit_count(elem, description)
		if cover_error != .None {
			return false, cover_error
		}
		if cover != 0 && canonical.count > max(u64) / cover {
			return false, .Overflow
		}
		return canonical.count * cover >= width, .None
	}
	_ = scratch
	return false, .Invalid_Type
}

// Integer width in bits against an explicit target description,
// resolving pointer-sized integers and rejecting exotic widths the
// primitive extents cannot name.
@(private="package", require_results)
integer_bit_count :: proc "contextless" (info: Type_Info, description: target.Description) -> (u64, Error) {
	width, width_error := integer_width(info, description)
	if width_error != .None {
		return 0, width_error
	}
	switch width {
	case 8, 16, 32, 64, 128:
		return u64(width), .None
	}
	return 0, .Invalid_Kind
}

// Checks enum entries in order, recording each convertible value as a
// member symbol with its integer constant and an Enum_Value row.
// Implicit values start at 0 and continue from the last recorded value;
// a failed value reports SEM004 and sequencing restarts after it, since
// the reference aborts the whole declaration and never shows a cascade.
@(require_results)
check_enum_values :: proc(artifact: Artifact, enum_type: Type_ID, entries: []Enum_Entry, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if enum_type == 0 || u64(enum_type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(enum_type) - 1]
	if info.kind != .Enum {
		return 0, .Invalid_Kind
	}
	base := data.types[int(info.elem_a) - 1]
	width, width_error := integer_bit_count(base, description)
	if width_error != .None {
		return 0, width_error
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	previous := ""
	have_previous := false
	// Scratch stepping buffer owned by this procedure: each implicit
	// value replaces the last, and every exit frees the live one.
	stepping: []u8
	for entry in entries {
		if state.exhausted {
			break
		}
		value := ""
		if entry.has_value {
			explicit, explicit_error := enum_explicit_text(data, entry.value, scratch)
			if explicit_error != .None {
				if stepping != nil {
				delete(stepping, scratch)
			}
				return state.diagnostics, explicit_error
			}
			value = explicit
		} else if have_previous {
			next := make([]u8, len(previous) + 2, scratch)
			stepped, stepped_error := const_add(previous, "1", next, scratch)
			if stepped_error != .None {
				delete(next, scratch)
				if stepping != nil {
				delete(stepping, scratch)
			}
				return state.diagnostics, stepped_error
			}
			if stepping != nil {
				delete(stepping, scratch)
			}
			stepping, value = next, stepped
		} else {
			value = "0"
		}
		if _, fit_error := const_to_integer(value, base.signed, u16(width), description, scratch); fit_error != .None {
			emit_enum_value(&state, entry.span, value, fit_error)
			continue
		}
		symbol, symbol_error := artifact_symbol(artifact, entry.name, info.members, .Constant, enum_type, entry.private, entry.span)
		if symbol_error != .None {
			if stepping != nil {
				delete(stepping, scratch)
			}
			return state.diagnostics, symbol_error
		}
		recorded, recorded_error := artifact_constant_integer(artifact, enum_type, value)
		if recorded_error != .None {
			if stepping != nil {
				delete(stepping, scratch)
			}
			return state.diagnostics, recorded_error
		}
		if row_error := append_enum_value(data, enum_type, symbol, recorded); row_error != .None {
			if stepping != nil {
				delete(stepping, scratch)
			}
			return state.diagnostics, row_error
		}
		previous, have_previous = value, true
	}
	if stepping != nil {
		delete(stepping, scratch)
	}
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

// Canonical integer text for an explicit enum value constant. Integer
// and rational constants contribute their text directly (rationals fail
// conversion later); float-bits constants decode exactly and fail when
// the value is not integral.
@(private="package", require_results)
enum_explicit_text :: proc(data: ^Artifact_Data, id: Constant_ID, scratch: mem.Allocator) -> (string, Error) {
	if id == 0 || u64(id) > u64(len(data.constants)) {
		return "", .Invalid_Constant
	}
	constant := data.constants[int(id) - 1]
	switch constant.kind {
	case .Integer, .Rational, .Boolean:
		return pool_text(data, constant.text_off, constant.text_len), .None
	case .Float_Bits:
		out := make([]u8, 512, scratch)
		return float_bits_to_integer(constant.payload, constant.float_width, out, scratch)
	case .Empty, .String:
		return "", .Invalid_Value
	}
	return "", .Invalid_Value
}

// Exact integer text of a float-bits payload, or Truncates when the
// value has a fractional part. NaN and infinities are not values.
@(private="package", require_results)
float_bits_to_integer :: proc(payload: u64, width: u16, out: []u8, scratch: mem.Allocator) -> (string, Error) {
	context.allocator = scratch
	mbits: int
	bias: int
	switch width {
	case 16:
		mbits, bias = 10, 15
	case 32:
		mbits, bias = 23, 127
	case 64:
		mbits, bias = 52, 1023
	case:
		return "", .Invalid_Kind
	}
	bits := uint(exponent_bits(width))
	negative := (payload >> u64(mbits + exponent_bits(width)) & 1) == 1
	raw_exponent := int(payload >> u64(mbits)) & (int(u64(1) << bits) - 1)
	mantissa := payload & ((u64(1) << u64(mbits)) - 1)
	if raw_exponent == int(u64(1) << bits) - 1 {
		return "", .Invalid_Value
	}
	shift: int
	if raw_exponent == 0 {
		shift = 1 - bias - mbits
	} else {
		mantissa |= u64(1) << u64(mbits)
		shift = raw_exponent - bias - mbits
	}
	magnitude: big.Int
	defer big.int_destroy(&magnitude)
	// Accumulate the mantissa nibble by nibble with same-source
	// operations only, mirroring the literal parser's proven shapes.
	for nibble_index := 15; nibble_index >= 0; nibble_index -= 1 {
		if error := map_big_error(big.int_mul_digit(&magnitude, &magnitude, 16, scratch)); error != .None {
			return "", error
		}
		nibble := big.DIGIT((mantissa >> u64(nibble_index * 4)) & 0xF)
		if error := map_big_error(big.int_add_digit(&magnitude, &magnitude, nibble, scratch)); error != .None {
			return "", error
		}
	}
	// Each stage owns a fresh value released by its own defer; final
	// selects among them without moves or manual destroys.
	final := &magnitude
	up: big.Int
	kept: big.Int
	negated: big.Int
	defer big.int_destroy(&up)
	defer big.int_destroy(&kept)
	defer big.int_destroy(&negated)
	if shift >= 0 {
		if error := shifted_product(&up, &magnitude, shift, scratch); error != .None {
			return "", error
		}
		final = &up
	} else {
		places := -shift
		if error := arithmetic_shr(&kept, &magnitude, places, scratch); error != .None {
			return "", error
		}
		// The value is integral only when shifting back restores it.
		restored: big.Int
		defer big.int_destroy(&restored)
		if error := shifted_product(&restored, &kept, places, scratch); error != .None {
			return "", error
		}
		if order, order_error := compare_ints(&restored, &magnitude, scratch); order_error != .None {
			return "", order_error
		} else if order != 0 {
			return "", .Truncates
		}
		final = &kept
	}
	if negative {
		if error := map_big_error(big.int_neg(&negated, final, scratch)); error != .None {
			return "", error
		}
		final = &negated
	}
	return emit_int(final, out, scratch)
}

// Multiplies a value by 2^bits into a fresh product. Every bigint has
// one owner released by its own defer; nothing moves or destroys live
// storage.
@(private="package", require_results)
shifted_product :: proc(product, value: ^big.Int, bits: int, scratch: mem.Allocator) -> Error {
	// Big frees through context.allocator, so it must match scratch.
	context.allocator = scratch
	if bits == 0 {
		return map_big_error(big.int_copy(product, value, false, scratch))
	}
	two: big.Int
	defer big.int_destroy(&two)
	factor: big.Int
	defer big.int_destroy(&factor)
	if error := map_big_error(big.int_add_digit(&two, &two, 2, scratch)); error != .None {
		return error
	}
	if error := map_big_error(big.int_pow(&factor, &two, bits, scratch)); error != .None {
		return error
	}
	return map_big_error(big.int_mul(product, value, &factor, scratch))
}

@(private="package", require_results)
exponent_bits :: proc "contextless" (width: u16) -> int {
	switch width {
	case 16:
		return 5
	case 32:
		return 8
	}
	return 11
}

@(private="package", require_results)
append_enum_value :: proc(data: ^Artifact_Data, owner: Type_ID, symbol: Symbol_ID, value: Constant_ID) -> Error {
	if u64(len(data.enum_values)) >= u64(max(u32)) {
		return .Too_Large
	}
	if reserve(&data.enum_values, len(data.enum_values) + 1) != nil {
		return .Allocation_Failed
	}
	append(&data.enum_values, Enum_Value{owner, symbol, value})
	return .None
}

// Checks union variants in order, recording each as a blank member
// symbol. A variant duplicating an earlier one reports SEM005; under a
// '#shared_nil' policy a non-pointer variant reports SEM006 instead.
// Both skip recording and checking continues with the next variant.
@(require_results)
check_union_variants :: proc(artifact: Artifact, union_type: Type_ID, variants: []Union_Variant, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if union_type == 0 || u64(union_type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(union_type) - 1]
	if info.kind != .Union {
		return 0, .Invalid_Kind
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	shared := false
	if policy, found := find_policy(data, union_type); found {
		shared = policy.nil_policy == .Shared_Nil
	}
	for variant in variants {
		if state.exhausted {
			break
		}
		if variant.type == 0 || u64(variant.type) > u64(len(data.types)) {
			return state.diagnostics, .Invalid_Type
		}
		duplicate := find_duplicate_variant(artifact, data, info.members, variant.type)
		if duplicate != 0 {
			emit_duplicate_variant(&state, variant.span, data.symbols[int(duplicate) - 1].span)
			continue
		}
		if shared && !is_nilable_variant(data, artifact, variant.type) {
			emit_shared_nil_variant(&state, variant.span)
			continue
		}
		if _, symbol_error := artifact_symbol(artifact, "_", info.members, .Variable, variant.type, false, variant.span); symbol_error != .None {
			return state.diagnostics, symbol_error
		}
	}
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

// First blank variable member of a scope whose type equals the given
// type, or 0. Union member scopes hold exactly the recorded variants.
@(private="package", require_results)
find_duplicate_variant :: proc(artifact: Artifact, data: ^Artifact_Data, scope: Scope_ID, id: Type_ID) -> Symbol_ID {
	for symbol, i in data.symbols {
		if symbol.scope != scope || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		same, same_error := types_equal(artifact, id, symbol.type)
		if same_error != .None {
			continue
		}
		if same {
			return Symbol_ID(i + 1)
		}
	}
	return 0
}

// Whether a union variant accepts 'nil': pointer-kind canonical types
// for now; optional and union compositions belong to later checking.
@(private="package", require_results)
is_nilable_variant :: proc(data: ^Artifact_Data, artifact: Artifact, id: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, id)
	if canonical_error != .None {
		return false
	}
	if canonical == 0 || u64(canonical) > u64(len(data.types)) {
		return false
	}
	return data.types[int(canonical) - 1].kind == .Pointer
}

@(private="package")
emit_duplicate_variant :: proc(state: ^name_check_state, span, previous: source.Span) {
	message, message_ok := compose_message(state, "Duplicate variant type in this union.", "", "")
	label, label_ok := reserve_label(state)
	if !message_ok || !label_ok {
		state.exhausted = true
		return
	}
	state.labels[label] = diagnostic.Label{previous, "First declared here."}
	append_message(state, diagnostic.Message{"SEM005", .Error, span, message, state.labels[label:label + 1], nil, "Remove the repeated variant type."})
}

@(private="package")
emit_shared_nil_variant :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Each variant of a union with '#shared_nil' must have a 'nil' value.", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM006", .Error, span, message, nil, nil, "Keep only variants that accept 'nil', such as pointers."})
}

@(private="package")
emit_enum_value :: proc(state: ^name_check_state, span: source.Span, value: string, cause: Error) {
	detail := "overflows"
	if cause == .Truncates {
		detail = "is not an integer"
	}
	message, message_ok := compose_message(state, "Enum value '", value, "' does not fit the base type.")
	label, label_ok := reserve_label(state)
	if !message_ok || !label_ok {
		state.exhausted = true
		return
	}
	help, _ := compose_message(state, "The value ", detail, "; narrow it to the base width.")
	state.labels[label] = diagnostic.Label{span, "Declared here."}
	append_message(state, diagnostic.Message{"SEM004", .Error, span, message, state.labels[label:label + 1], nil, help})
}

// Materializes pooled text without copying. The view borrows the pool.
@(private="package", require_results)
pool_text :: proc "contextless" (data: ^Artifact_Data, off, length: u32) -> string {
	if u64(off) + u64(length) > u64(len(data.pool)) {
		return ""
	}
	return string(data.pool[off:off + length])
}

// Attaches validated layout policy to a struct or union. Each owner
// takes exactly one policy; combinational violations report SEM007 and
// leave the owner without a policy while checking continues.
@(require_results)
attach_aggregate_policy :: proc(artifact: Artifact, owner: Type_ID, tags: Aggregate_Tags, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if owner == 0 || u64(owner) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(owner) - 1]
	if info.kind != .Struct && info.kind != .Union {
		return 0, .Invalid_Kind
	}
	if _, found := find_policy(data, owner); found {
		return 0, .Invalid_Value
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	policy := Aggregate_Policy{owner = owner, layout = .Plain, nil_policy = .Tagged}
	if tags.packed {
		policy.layout = .Packed
	}
	if tags.raw_union {
		if info.kind != .Struct {
			emit_policy(&state, span, "The '#raw_union' tag applies to structs.")
			return drained(&state)
		}
		if policy.layout != .Plain {
			emit_policy(&state, span, "'#raw_union' cannot be applied with '#packed'.")
			return drained(&state)
		}
		policy.layout = .Raw_Union
	}
	if tags.no_nil || tags.shared_nil {
		if info.kind != .Union {
			emit_policy(&state, span, "Nil policies apply to unions.")
			return drained(&state)
		}
		policy.nil_policy = .Shared_Nil if tags.shared_nil else .No_Nil
	}
	if tags.has_align {
		if policy.layout == .Packed {
			emit_policy(&state, span, "'#align' cannot be applied with '#packed'.")
			return drained(&state)
		}
		if !is_pow2(tags.align) {
			emit_policy_value(&state, span, "'#align' must be a power of 2, got ", tags.align)
			return drained(&state)
		}
		policy.align = tags.align
	}
	if tags.has_min {
		if !is_pow2(tags.min_field_align) {
			emit_policy_value(&state, span, "'#min_field_align' must be a power of 2, got ", tags.min_field_align)
			return drained(&state)
		}
		policy.min_field_align = tags.min_field_align
	}
	if tags.has_max {
		if !is_pow2(tags.max_field_align) {
			emit_policy_value(&state, span, "'#max_field_align' must be a power of 2, got ", tags.max_field_align)
			return drained(&state)
		}
		policy.max_field_align = tags.max_field_align
	}
	if policy.min_field_align != 0 && policy.max_field_align != 0 && policy.min_field_align > policy.max_field_align {
		emit_policy_clamp(&state, span, policy.min_field_align, policy.max_field_align)
		return drained(&state)
	}
	if policy.nil_policy == .Shared_Nil {
		for symbol in data.symbols {
			if symbol.scope != info.members || symbol.kind != .Variable {
				continue
			}
			if member_name(data, symbol) != "" {
				continue
			}
			if !is_nilable_variant(data, artifact, symbol.type) {
				emit_shared_nil_variant(&state, symbol.span)
				return drained(&state)
			}
		}
	}
	if u64(len(data.policies)) >= u64(max(u32)) {
		return state.diagnostics, .Too_Large
	}
	if reserve(&data.policies, len(data.policies) + 1) != nil {
		return state.diagnostics, .Allocation_Failed
	}
	append(&data.policies, policy)
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

// Policy row for an owner, or 0 when none attached yet.
@(private="package", require_results)
find_policy :: proc "contextless" (data: ^Artifact_Data, owner: Type_ID) -> (Aggregate_Policy, bool) {
	for policy in data.policies {
		if policy.owner == owner {
			return policy, true
		}
	}
	return {}, false
}

@(private="package", require_results)
is_pow2 :: proc "contextless" (value: u64) -> bool {
	return value != 0 && (value & (value - 1)) == 0
}

// Diagnostic count with buffer exhaustion mapped to Exhausted, matching
// the validate_names convention that a short buffer never drops findings
// silently.
@(private="package", require_results)
drained :: proc(state: ^name_check_state) -> (int, Error) {
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .None
}

@(private="package")
emit_policy :: proc(state: ^name_check_state, span: source.Span, complaint: string) {
	message, message_ok := compose_message(state, complaint, "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM007", .Error, span, message, nil, nil, "Drop or correct the conflicting layout tag."})
}

@(private="package")
emit_policy_value :: proc(state: ^name_check_state, span: source.Span, before: string, value: u64) {
	digits: [32]u8
	rendered := render_u64(value, digits[:])
	message, message_ok := compose_message(state, before, rendered, ".")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM007", .Error, span, message, nil, nil, "Use a power-of-two alignment."})
}

@(private="package")
emit_policy_clamp :: proc(state: ^name_check_state, span: source.Span, minimum, maximum: u64) {
	small: [32]u8
	large: [32]u8
	low := render_u64(minimum, small[:])
	high := render_u64(maximum, large[:])
	// Both renders borrow disjoint stack buffers, so composing them is safe.
	message, message_ok := compose_clamp(state, low, high)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM007", .Error, span, message, nil, nil, "Narrow the minimum or widen the maximum."})
}

@(private="package", require_results)
compose_clamp :: proc(state: ^name_check_state, low, high: string) -> (string, bool) {
	before := "'#min_field_align' ("
	middle := ") is greater than '#max_field_align' ("
	after := ")."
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

// Renders a u64 into a caller buffer without imports. The view borrows
// the buffer and stays valid until it is reused.
@(private="package", require_results)
render_u64 :: proc "contextless" (value: u64, out: []u8) -> string {
	if len(out) == 0 {
		return ""
	}
	width := 1
	scaled := value
	for scaled >= 10 {
		width += 1
		scaled /= 10
	}
	if width > len(out) {
		return ""
	}
	rest := value
	for i := width - 1; i >= 0; i -= 1 {
		out[i] = u8(rest % 10) + '0'
		rest /= 10
	}
	return string(out[:width])
}

// Checks an array count expression from its canonical constant text. A
// non-integer count reports SEM008 with Invalid_Value, a negative one
// with Negative_Count, and a count past 64 bits with Overflow.
@(require_results)
check_array_count :: proc(text: string, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (count: u64, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	if !const_is_integer(text) {
		emit_count(&state, span, "Array count must be a constant integer.")
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Invalid_Value
	}
	order, order_error := const_cmp(text, "0", scratch)
	if order_error != .None {
		return 0, state.diagnostics, order_error
	}
	if order < 0 {
		emit_count_value(&state, span, "Invalid negative array count, ", text)
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Negative_Count
	}
	description := target.Description{}
	parsed, parsed_error := const_to_integer(text, false, 64, description, scratch)
	if parsed_error != .None {
		emit_count(&state, span, "Array count is too large.")
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Overflow
	}
	if state.exhausted {
		return 0, state.diagnostics, .Exhausted
	}
	return parsed, state.diagnostics, .None
}

@(private="package")
emit_count :: proc(state: ^name_check_state, span: source.Span, complaint: string) {
	message, message_ok := compose_message(state, complaint, "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM008", .Error, span, message, nil, nil, "Use a non-negative constant integer count."})
}

@(private="package")
emit_count_value :: proc(state: ^name_check_state, span: source.Span, before, value: string) {
	message, message_ok := compose_message(state, before, value, ".")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM008", .Error, span, message, nil, nil, "Use a non-negative constant integer count."})
}

// Maximum nesting for layout recursion. Valid programs only recurse
// through pointers, whose extent is fixed; deeper walks are directly
// self-containing aggregates and fail instead of recursing forever.
MAX_LAYOUT_DEPTH :: 64

// Size and align in bytes of a type from artifact content, explicit
// primitive extents, and the target description. Aliases and distinct
// bindings resolve transparently; slices, maps, and procedures have
// lowering-owned representations and fail here.
@(require_results)
type_extent :: proc "contextless" (artifact: Artifact, id: Type_ID, prims: Primitive_Extents, description: target.Description) -> (size: u64, align: u64, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, 0, data_error
	}
	return extent_rec(data, id, prims, description, 0)
}

// Byte offset of a struct field symbol within its aggregate. Union
// variants and raw-union fields sit at the payload offset, 0.
@(require_results)
field_offset :: proc "contextless" (artifact: Artifact, struct_type: Type_ID, symbol: Symbol_ID, prims: Primitive_Extents, description: target.Description) -> (u64, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if u64(struct_type) > u64(len(data.types)) || struct_type == 0 {
		return 0, .Invalid_Type
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	info := data.types[int(struct_type) - 1]
	member := data.symbols[int(symbol) - 1]
	if member.scope != info.members {
		return 0, .Invalid_Symbol
	}
	policy, _ := find_policy(data, struct_type)
	if info.kind == .Union || policy.layout == .Raw_Union {
		if member.kind != .Variable || member_name(data, member) != "" {
			return 0, .Invalid_Symbol
		}
		return 0, .None
	}
	if info.kind != .Struct {
		return 0, .Invalid_Kind
	}
	offset: u64
	for candidate, i in data.symbols {
		if candidate.scope != info.members || candidate.kind == .Import_Name {
			continue
		}
		field_size, field_align, field_error := extent_rec(data, candidate.type, prims, description, 0)
		if field_error != .None {
			return 0, field_error
		}
		effective := clamp_align(field_align, policy, false)
		at, align_error := align_up(offset, effective)
		if align_error != .None {
			return 0, align_error
		}
		if Symbol_ID(i + 1) == symbol {
			return at, .None
		}
		next, next_error := add_checked(at, field_size)
		if next_error != .None {
			return 0, next_error
		}
		offset = next
	}
	return 0, .Invalid_Symbol
}

// Tag offset and width in bytes for a union. Unions without variants
// or raw-union structs carry no tag and report zeros.
@(require_results)
union_tag :: proc "contextless" (artifact: Artifact, union_type: Type_ID, prims: Primitive_Extents, description: target.Description) -> (offset: u64, width: u64, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, 0, data_error
	}
	if union_type == 0 || u64(union_type) > u64(len(data.types)) {
		return 0, 0, .Invalid_Type
	}
	info := data.types[int(union_type) - 1]
	policy, _ := find_policy(data, union_type)
	if info.kind == .Struct && policy.layout == .Raw_Union {
		return 0, 0, .None
	}
	if info.kind != .Union {
		return 0, 0, .Invalid_Kind
	}
	payload_size, _, payload_error := union_payload(data, info, prims, description, 0)
	if payload_error != .None {
		return 0, 0, payload_error
	}
	variants := count_variants(data, info.members)
	if variants == 0 {
		return 0, 0, .None
	}
	tag := tag_width(variants)
	at, align_error := align_up(payload_size, tag)
	if align_error != .None {
		return 0, 0, align_error
	}
	return at, tag, .None
}

@(private="package", require_results)
extent_rec :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, prims: Primitive_Extents, description: target.Description, depth: int) -> (u64, u64, Error) {
	if id == 0 || u64(id) > u64(len(data.types)) {
		return 0, 0, .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Boolean, .Integer, .Float, .Pointer:
		return primitive_extent(info, prims, description)
	case .Alias, .Distinct:
		return extent_rec(data, info.elem_a, prims, description, depth)
	case .Poly:
		return 0, 0, .Invalid_Kind
	case .Enum:
		base := data.types[int(info.elem_a) - 1] if info.elem_a != 0 && u64(info.elem_a) <= u64(len(data.types)) else Type_Info{}
		return primitive_extent(base, prims, description)
	case .Array:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		elem_size, elem_align, elem_error := extent_rec(data, info.elem_a, prims, description, depth + 1)
		if elem_error != .None {
			return 0, 0, elem_error
		}
		if info.count != 0 && elem_size > max(u64) / info.count {
			return 0, 0, .Overflow
		}
		return info.count * elem_size, elem_align, .None
	case .Bit_Set:
		return bit_set_extent(data, info, prims, description, depth)
	case .Struct:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		policy, _ := find_policy(data, id)
		if policy.layout == .Raw_Union {
			payload_size, payload_align, payload_error := union_payload(data, info, prims, description, depth + 1)
			if payload_error != .None {
				return 0, 0, payload_error
			}
			return payload_size, payload_align, .None
		}
		return struct_extent(data, info, policy, prims, description, depth + 1)
	case .Union:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		payload_size, payload_align, payload_error := union_payload(data, info, prims, description, depth + 1)
		if payload_error != .None {
			return 0, 0, payload_error
		}
		variants := count_variants(data, info.members)
		if variants == 0 {
			return 0, 0, .None
		}
		tag := tag_width(variants)
		tag_at, tag_error := align_up(payload_size, tag)
		if tag_error != .None {
			return 0, 0, tag_error
		}
		if tag_at > max(u64) - tag {
			return 0, 0, .Overflow
		}
		end := tag_at + tag
		size, size_error := align_up(end, payload_align)
		if size_error != .None {
			return 0, 0, size_error
		}
		return size, payload_align, .None
	case .Void, .Slice, .Map, .String, .Proc, .Invalid:
		return 0, 0, .Invalid_Kind
	}
	return 0, 0, .Invalid_Kind
}

@(private="package", require_results)
primitive_extent :: proc "contextless" (info: Type_Info, prims: Primitive_Extents, description: target.Description) -> (u64, u64, Error) {
	extent := Extent{}
	switch info.kind {
	case .Boolean:
		extent = prims.boolean
	case .Integer:
		width, width_error := integer_bit_count(info, description)
		if width_error != .None {
			return 0, 0, width_error
		}
		switch width {
		case 8:
			extent = prims.int_8
		case 16:
			extent = prims.int_16
		case 32:
			extent = prims.int_32
		case 64:
			extent = prims.int_64
		case 128:
			extent = prims.int_128
		}
	case .Float:
		switch info.bits {
		case 16:
			extent = prims.float_16
		case 32:
			extent = prims.float_32
		case 64:
			extent = prims.float_64
		}
	case .Pointer:
		extent = prims.pointer_sized
	case .Void, .Alias, .Distinct, .Poly, .Slice, .Array, .Map, .Struct, .Union, .Enum, .Bit_Set, .String, .Proc, .Invalid:
		return 0, 0, .Invalid_Kind
	}
	if extent.size == 0 && extent.align == 0 {
		return 0, 0, .Invalid_Kind
	}
	return extent.size, extent.align, .None
}

@(private="package", require_results)
bit_set_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, prims: Primitive_Extents, description: target.Description, depth: int) -> (u64, u64, Error) {
	if info.elem_b != 0 {
		return extent_rec(data, info.elem_b, prims, description, depth)
	}
	switch {
	case info.count <= 8:
		return 1, 1, .None
	case info.count <= 16:
		return 2, 2, .None
	case info.count <= 32:
		return 4, 4, .None
	case info.count <= 64:
		return 8, 8, .None
	case info.count <= 128:
		return 16, 16, .None
	}
	return 0, 0, .Too_Small
}

@(private="package", require_results)
struct_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, policy: Aggregate_Policy, prims: Primitive_Extents, description: target.Description, depth: int) -> (u64, u64, Error) {
	offset: u64
	struct_align: u64 = 1
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind == .Import_Name {
			continue
		}
		field_size, field_align, field_error := extent_rec(data, symbol.type, prims, description, depth)
		if field_error != .None {
			return 0, 0, field_error
		}
		effective := clamp_align(field_align, policy, policy.layout == .Packed)
		if effective > struct_align && policy.align == 0 {
			struct_align = effective
		}
		at, align_error := align_up(offset, effective)
		if align_error != .None {
			return 0, 0, align_error
		}
		if at > max(u64) - field_size {
			return 0, 0, .Overflow
		}
		offset = at + field_size
	}
	if policy.align != 0 {
		struct_align = policy.align
	}
	size, size_error := align_up(offset, struct_align)
	if size_error != .None {
		return 0, 0, size_error
	}
	return size, struct_align, .None
}

@(private="package", require_results)
union_payload :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, prims: Primitive_Extents, description: target.Description, depth: int) -> (u64, u64, Error) {
	payload: u64
	payload_align: u64 = 1
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		variant_size, variant_align, variant_error := extent_rec(data, symbol.type, prims, description, depth)
		if variant_error != .None {
			return 0, 0, variant_error
		}
		if variant_size > payload {
			payload = variant_size
		}
		if variant_align > payload_align {
			payload_align = variant_align
		}
	}
	return payload, payload_align, .None
}

@(private="package", require_results)
count_variants :: proc "contextless" (data: ^Artifact_Data, scope: Scope_ID) -> int {
	count := 0
	for symbol in data.symbols {
		if symbol.scope != scope || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		count += 1
	}
	return count
}

// Tag width in bytes: the smallest of 1, 2, 4, or 8 covering the
// variant count plus one for nil.
@(private="package", require_results)
tag_width :: proc "contextless" (variants: int) -> u64 {
	need := u64(variants) + 1
	switch {
	case need <= 256:
		return 1
	case need <= 65536:
		return 2
	case need <= 4294967296:
		return 4
	}
	return 8
}

@(private="package", require_results)
clamp_align :: proc "contextless" (natural: u64, policy: Aggregate_Policy, packed: bool) -> u64 {
	if packed {
		return 1
	}
	effective := natural
	if policy.min_field_align != 0 && effective < policy.min_field_align {
		effective = policy.min_field_align
	}
	if policy.max_field_align != 0 && effective > policy.max_field_align {
		effective = policy.max_field_align
	}
	return effective
}

@(private="package", require_results)
align_up :: proc "contextless" (offset, align: u64) -> (u64, Error) {
	if align == 0 {
		return 0, .Invalid_Kind
	}
	head := offset / align * align
	if head != offset {
		head += align
		if head < offset {
			return 0, .Overflow
		}
	}
	return head, .None
}

@(private="package", require_results)
add_checked :: proc "contextless" (a, b: u64) -> (u64, Error) {
	if a > max(u64) - b {
		return 0, .Overflow
	}
	return a + b, .None
}

// Range bounds compare by canonical text and exclusivity: equal width
// alone never merges distinct ranges.
@(private="package", require_results)
bit_ranges_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID) -> bool {
	a_found, b_found := false, false
	a_lower, a_upper, b_lower, b_upper := "", "", "", ""
	a_exclusive, b_exclusive := false, false
	for row in data.bit_ranges {
		if row.owner != a_id && row.owner != b_id {
			continue
		}
		if u64(row.lower) > u64(len(data.constants)) || u64(row.upper) > u64(len(data.constants)) {
			return false
		}
		low := data.constants[int(row.lower) - 1]
		high := data.constants[int(row.upper) - 1]
		lower := pool_text(data, low.text_off, low.text_len)
		upper := pool_text(data, high.text_off, high.text_len)
		if row.owner == a_id {
			if a_found {
				return false
			}
			a_found = true
			a_lower, a_upper, a_exclusive = lower, upper, row.exclusive
		} else {
			if b_found {
				return false
			}
			b_found = true
			b_lower, b_upper, b_exclusive = lower, upper, row.exclusive
		}
	}
	if !a_found || !b_found {
		return false
	}
	return a_lower == b_lower && a_upper == b_upper && a_exclusive == b_exclusive
}

// Re-checks aggregate tables at publish: enum values pair Constant
// member symbols of the owning scope with integer constants, range rows
// belong to range-form bit sets, and policies match their owner's kind
// with power-of-two aligns and ordered clamps. One range row and one
// policy row per owner; enum values pair each symbol once.
@(private="package", require_results)
validate_aggregates :: proc "contextless" (data: ^Artifact_Data) -> Error {
	for row, i in data.enum_values {
		if u64(row.owner) > u64(len(data.types)) || row.owner == 0 {
			return .Dangling_Reference
		}
		owner := data.types[int(row.owner) - 1]
		if owner.kind != .Enum {
			return .Invalid_Kind
		}
		if u64(row.symbol) > u64(len(data.symbols)) || row.symbol == 0 {
			return .Dangling_Reference
		}
		symbol := data.symbols[int(row.symbol) - 1]
		if symbol.kind != .Constant || symbol.scope != owner.members {
			return .Invalid_Kind
		}
		if u64(row.value) > u64(len(data.constants)) || row.value == 0 {
			return .Dangling_Reference
		}
		if data.constants[int(row.value) - 1].kind != .Integer {
			return .Invalid_Kind
		}
		for j in 0..<i {
			if data.enum_values[j].symbol == row.symbol {
				return .Invalid_Kind
			}
		}
	}
	for row, i in data.bit_ranges {
		if u64(row.owner) > u64(len(data.types)) || row.owner == 0 {
			return .Dangling_Reference
		}
		owner := data.types[int(row.owner) - 1]
		if owner.kind != .Bit_Set || owner.elem_a != 0 {
			return .Invalid_Kind
		}
		if u64(row.lower) > u64(len(data.constants)) || row.lower == 0 {
			return .Dangling_Reference
		}
		if u64(row.upper) > u64(len(data.constants)) || row.upper == 0 {
			return .Dangling_Reference
		}
		if data.constants[int(row.lower) - 1].kind != .Integer || data.constants[int(row.upper) - 1].kind != .Integer {
			return .Invalid_Kind
		}
		for j in 0..<i {
			if data.bit_ranges[j].owner == row.owner {
				return .Invalid_Kind
			}
		}
	}
	for policy, i in data.policies {
		if u64(policy.owner) > u64(len(data.types)) || policy.owner == 0 {
			return .Dangling_Reference
		}
		owner := data.types[int(policy.owner) - 1]
		if owner.kind != .Struct && owner.kind != .Union {
			return .Invalid_Kind
		}
		if policy.layout == .Raw_Union && owner.kind != .Struct {
			return .Invalid_Kind
		}
		if policy.layout != .Plain && policy.layout != .Packed && policy.layout != .Raw_Union {
			return .Invalid_Kind
		}
		if policy.nil_policy != .Tagged && owner.kind != .Union {
			return .Invalid_Kind
		}
		if policy.nil_policy != .Tagged && policy.nil_policy != .No_Nil && policy.nil_policy != .Shared_Nil {
			return .Invalid_Kind
		}
		if policy.align != 0 && !is_pow2(policy.align) {
			return .Invalid_Kind
		}
		if policy.min_field_align != 0 && !is_pow2(policy.min_field_align) {
			return .Invalid_Kind
		}
		if policy.max_field_align != 0 && !is_pow2(policy.max_field_align) {
			return .Invalid_Kind
		}
		if policy.min_field_align != 0 && policy.max_field_align != 0 && policy.min_field_align > policy.max_field_align {
			return .Invalid_Kind
		}
		for j in 0..<i {
			if data.policies[j].owner == policy.owner {
				return .Invalid_Kind
			}
		}
	}
	return .None
}

// One struct field for composite literals, in declaration order.
Composite_Field :: struct {
	name:  string,
	field: Type_ID,
}

// Answers ordered struct fields into the caller buffer. The count
// reports every field even when the buffer holds fewer; the driver
// keeps wider shapes on the unchecked path. Non-struct types
// answer no fields without findings. Field order follows symbol
// append order, which matches declaration order.
@(require_results)
composite_fields :: proc(artifact: Artifact, aggregate: Type_ID, out: []Composite_Field) -> (count: int, is_struct: bool, error: Error) {
	if aggregate == 0 {
		return 0, false, .None
	}
	canonical, canonical_error := type_identity(artifact, aggregate)
	if canonical_error != .None {
		return 0, false, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return 0, false, info_error
	}
	if info.kind != .Struct {
		return 0, false, .None
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, false, data_error
	}
	for symbol, i in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {
			continue
		}
		if count < len(out) {
			name, name_error := symbol_name(artifact, Symbol_ID(i + 1))
			if name_error != .None {
				return 0, false, name_error
			}
			out[count] = Composite_Field{name = name, field = symbol.type}
		}
		count += 1
	}
	return count, true, .None
}

// Checks one keyed composite entry name: unknown fields and repeats
// report, and the field type answers for value conversion. Known
// fields answer even on repeats so values still convert.
// Composite violations report `SEM027`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_composite_field :: proc(artifact: Artifact, fields: []Composite_Field, name: string, name_span: source.Span, seen: bool, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (field: Type_ID, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	for entry in fields {
		if entry.name != name {
			continue
		}
		if seen {
			emit_duplicate_composite_field(&state, name_span, name)
		}
		return entry.field, drained(&state)
	}
	emit_unknown_composite_field(&state, name_span, name)
	return 0, drained(&state)
}

// Converts one composite entry value toward its field type with the
// shared conversion rules. Untyped failures take the `got` shape,
// integer overflow the numeric shape with the violated bound,
// truncation the truncation shape, enum goals the legacy shape,
// and typed mismatches the structure-literal tail. Composite
// violations report `SEM027`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_composite_value :: proc(artifact: Artifact, goal: Type_ID, value: Operand, span: source.Span, spelling, folded, goal_spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return state.diagnostics, data_error
	}
	conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return state.diagnostics, .None
	}
	rendered := type_spelling_or(goal_spelling, artifact, goal, description)
	switch conversion.kind {
	case .Fits:
		return drained(&state)
	case .Truncates:
		emit_truncated_composite(&state, span, spelling, rendered, conversion.shown)
	case .Convert:
		if goal_is_enum(artifact, goal) {
			emit_enum_composite(&state, span, spelling, rendered, conversion.source)
			return drained(&state)
		}
		if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && side.class == .Untyped_Int {
			emit_numeric_composite(&state, span, spelling, folded, rendered, signed, bits, scratch)
			return drained(&state)
		}
		emit_convert_composite(&state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling))
	case .Close:
		emit_enum_composite(&state, span, spelling, rendered, conversion.source)
	case .Assign:
		emit_assign_composite(&state, span, spelling, domain_name(side), rendered)
	}
	return drained(&state)
}

// Reports a keyed entry where a positional one belongs or the
// reverse. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_mixture :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_mixture_composite(&state, span)
	return drained(&state)
}

// Reports a positional entry after a keyed one in a positional
// literal. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_after :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_after_composite(&state, span)
	return drained(&state)
}

// Checks positional arity against the field count: too many
// reports at the first excess value span, too few at the closing
// brace. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_arity :: proc(expected, got: int, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if got == expected {
		return drained(&state)
	}
	if got > expected {
		emit_many_composite(&state, span, expected, got)
	} else {
		emit_few_composite(&state, span, expected, got)
	}
	return drained(&state)
}

// SEM027 emitters: composite literal violations.
@(private="package")
emit_unknown_composite_field :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Unknown field '", name, "' in structure literal")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Name a field of the structure."})
}

@(private="package")
emit_duplicate_composite_field :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Duplicate field '", name, "' in structure literal")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the repeated field."})
}

@(private="package")
emit_mixture_composite :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Mixture of 'field = value' and value elements in a literal is not allowed", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use one element style in the literal."})
}

@(private="package")
emit_after_composite :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Value elements cannot be used after a 'field = value'", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Move value elements before 'field = value' elements."})
}

@(private="package")
emit_few_composite :: proc(state: ^name_check_state, span: source.Span, expected, got: int) {
	expected_digits: [32]u8
	got_digits: [32]u8
	message, message_ok := compose_few_composite(state, render_u64(u64(expected), expected_digits[:]), render_u64(u64(got), got_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Add the missing values."})
}

@(private="package", require_results)
compose_few_composite :: proc(state: ^name_check_state, expected, got: string) -> (string, bool) {
	before := "Too few values in structure literal, expected "
	middle := ", got "
	need := len(before) + len(expected) + len(middle) + len(got)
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
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_many_composite :: proc(state: ^name_check_state, span: source.Span, expected, got: int) {
	expected_digits: [32]u8
	got_digits: [32]u8
	message, message_ok := compose_many_composite(state, render_u64(u64(expected), expected_digits[:]), render_u64(u64(got), got_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the extra values."})
}

@(private="package", require_results)
compose_many_composite :: proc(state: ^name_check_state, expected, got: string) -> (string, bool) {
	before := "Too many values in structure literal, expected "
	middle := ", got "
	need := len(before) + len(expected) + len(middle) + len(got)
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
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_truncated_composite :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Write a whole value for the field type."})
}

@(private="package")
emit_numeric_composite :: proc(state: ^name_check_state, span: source.Span, spelling, folded, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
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
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Write a value the field type can represent."})
}

@(private="package")
emit_convert_composite :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string) {
	message, message_ok := compose_got_convert(state, spelling, goal, source, folded)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Convert the value to the field type explicitly."})
}

@(private="package")
emit_enum_composite :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Convert the value to the field type explicitly."})
}

@(private="package")
emit_assign_composite :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in a structure literal")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Convert the value to the field type explicitly."})
}
