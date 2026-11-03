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
// host: primitive sizes and aligns arrive in the target description.
// Nominal recursion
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

// Builds an enum over a member scope with an integer base type. The
// base may be machine-sized (bits 0), which is the untyped-enum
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
// resolving machine and pointer widths and rejecting exotic widths the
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
			fast, fast_ok := enum_successor_text(previous, scratch)
			if fast_ok {
				if stepping != nil {
					delete(stepping, scratch)
				}
				stepping = fast
				value = string(fast)
			} else {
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
			}
		} else {
			value = "0"
		}
		fits, known := enum_value_fits_text(value, base.signed, u16(width), description.pointer_bits)
		if known && !fits {
			emit_enum_value(&state, entry.span, value, .Overflow)
			continue
		}
		if !known {
			if _, fit_error := const_to_integer(value, base.signed, u16(width), description, scratch); fit_error != .None {
				// An exhausted scratch arena is a tool failure, not
				// a value property: propagating keeps the capacity
				// signal instead of misreporting "does not fit".
				if fit_error == .Allocation_Failed {
					if stepping != nil {
						delete(stepping, scratch)
					}
					return state.diagnostics, fit_error
				}
				emit_enum_value(&state, entry.span, value, fit_error)
				continue
			}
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

// Parses one plain signed 64-bit decimal (`-?[0-9]+`) without
// allocation. Anything else, including empty text and magnitudes
// past the signed 64-bit range, answers false.
@(private="package", require_results)
parse_decimal_i64 :: proc "contextless" (text: string) -> (value: i64, ok: bool) {
	digits := text
	negative := false
	if len(digits) > 0 && digits[0] == '-' {
		negative = true
		digits = digits[1:]
	}
	if len(digits) == 0 {
		return 0, false
	}
	// Signed 64-bit magnitude bound: 2^63 for negatives (whose
	// negation reaches min(i64)), 2^63 - 1 otherwise.
	limit := u64(max(i64))
	if negative {
		limit += 1
	}
	magnitude: u64
	for i := 0; i < len(digits); i += 1 {
		c := digits[i]
		if c < '0' || c > '9' {
			return 0, false
		}
		digit := u64(c - '0')
		if magnitude > (limit - digit) / 10 {
			return 0, false
		}
		magnitude = magnitude * 10 + digit
	}
	if negative {
		if magnitude == limit {
			return min(i64), true
		}
		return -i64(magnitude), true
	}
	return i64(magnitude), true
}

// Answers whether one integer value text fits a signed or unsigned
// width without big arithmetic, so long member lists never burn
// the declaration arena on their fit checks. Width 0 resolves
// through the pointer width the way the big path does; unknown
// widths and non-decimal texts answer unknown and the caller keeps
// the big-arithmetic check.
@(private="package", require_results)
enum_value_fits_text :: proc "contextless" (text: string, signed: bool, bits: u16, pointer_bits: u16) -> (fits, known: bool) {
	value, value_ok := parse_decimal_i64(text)
	if !value_ok {
		return false, false
	}
	width := bits
	if width == 0 {
		if pointer_bits == 0 {
			return false, false
		}
		width = pointer_bits
	}
	if width > 64 {
		return false, false
	}
	if !signed {
		if value < 0 {
			return false, true
		}
		if width >= 64 {
			return true, true
		}
		return u64(value) < (u64(1) << width), true
	}
	if width >= 64 {
		return true, true
	}
	shift := width - 1
	// Width 1 signed spans -1..0; larger widths are symmetric.
	low := -i64(u64(1) << shift)
	high := i64((u64(1) << shift) - 1)
	return value >= low && value <= high, true
}

// Successor text of one implicit enum value without big
// arithmetic: a plain signed 64-bit decimal steps textually into a
// scratch-owned buffer, so long member lists cost bytes per member
// instead of big-integer temporaries per member on the declaration
// arena. Anything outside signed 64-bit decimals (huge magnitudes,
// odd spellings) or an exhausted scratch arena answers false and
// the caller keeps the big-arithmetic path.
@(private="package", require_results)
enum_successor_text :: proc(previous: string, scratch: mem.Allocator) -> ([]u8, bool) {
	value, value_ok := parse_decimal_i64(previous)
	if !value_ok {
		return nil, false
	}
	if value == max(i64) {
		return nil, false
	}
	next := value + 1
	rendered: [32]u8
	text := ""
	if next < 0 {
		mag := u64(-(next + 1)) + 1
		head := render_u64(mag, rendered[1:])
		if len(head) == 0 {
			return nil, false
		}
		rendered[0] = '-'
		text = string(rendered[:len(head) + 1])
	} else {
		text = render_u64(u64(next), rendered[:])
		if len(text) == 0 {
			return nil, false
		}
	}
	owned := make([]u8, len(text), scratch)
	if owned == nil {
		return nil, false
	}
	copy(owned, text)
	return owned, true
}

// Members shown before the `... and N more ...` tail. The
// reference lists ten, with the tail appearing once ten or more
// members exist (ten shows `... and 0 more ...`).
ENUM_SUGGEST_SHOWN :: 10

// Builds one `Did you mean?` member list for an untyped-string
// conversion toward an enum goal: the suggestion header plus one
// tabbed `.Member` line per member in declaration order. Anything
// else (other sources, non-enum goals) answers no notes without
// failing, so those emitters keep their exact head-only shape;
// unreadable artifacts, foreign members, and exhausted buffers
// answer false. Member text composes into the caller's text and
// the list is scratch-owned, living as long as the diagnostics.
@(private="package", require_results)
compose_enum_suggest_notes :: proc(state: ^name_check_state, artifact: Artifact, goal: Type_ID, suggest: bool, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	if !suggest {
		return nil, true
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return nil, false
	}
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return nil, false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Enum {
		return nil, true
	}
	total := 0
	for row in data.enum_values {
		if row.owner == canonical {
			total += 1
		}
	}
	shown := min(total, ENUM_SUGGEST_SHOWN)
	out := make([dynamic]string, 0, shown + 2, scratch)
	if out == nil {
		return nil, false
	}
	if append(&out, "\tSuggestion: Did you mean?") != 1 {
		return nil, false
	}
	kept := 0
	for row in data.enum_values {
		if kept >= shown {
			break
		}
		if row.owner != canonical {
			continue
		}
		if row.symbol == 0 || u64(row.symbol) > u64(len(data.symbols)) {
			return nil, false
		}
		name := member_name(data, data.symbols[int(row.symbol) - 1])
		need := 3 + len(name)
		if len(name) == 0 || state.text_used + need > len(state.text) {
			return nil, false
		}
		at := state.text_used
		copy(state.text[at:], "\t\t.")
		at += 3
		copy(state.text[at:], name)
		at += len(name)
		state.text_used = at
		if append(&out, string(state.text[at - need:at])) != 1 {
			return nil, false
		}
		kept += 1
	}
	if total >= ENUM_SUGGEST_SHOWN {
		digits: [32]u8
		count := render_u64(u64(total - ENUM_SUGGEST_SHOWN), digits[:])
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
	case .Empty, .String, .Array, .Nil:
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

// Largest matrix dimension the reference accepts: dims past
// this report too large, measured as max(i32) over eight on the
// reference build. Rows times columns stays under 2^58, so the
// cell product below never overflows u64.
MATRIX_DIM_LIMIT :: 268435455

// Largest matrix cell count the reference accepts: wider shapes
// report the element cap instead of checking further.
MATRIX_CELL_LIMIT :: 64

// Checks one matrix dimension from its folded constant text, empty
// when the operand has no constant. An empty or non-integer text
// reports the constant-integer shape with the caller's `got` tail
// for non-constant dimensions and no tail for non-integer
// constants, matching the reference split. Negative, oversized,
// and zero dimensions report their own shapes below.
@(require_results)
check_matrix_count :: proc(text: string, span: source.Span, is_row: bool, got: string, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (count: u64, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	if len(text) == 0 || !const_is_integer(text) {
		if len(got) == 0 {
			emit_matrix_count(&state, span, "Array count must be a constant integer")
		} else {
			emit_matrix_count_tail(&state, span, "Array count must be a constant integer, got ", got)
		}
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
		emit_matrix_count_tail(&state, span, "Invalid negative array count, ", text)
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Negative_Count
	}
	parsed, parsed_error := const_to_integer(text, false, 64, target.Description{}, scratch)
	if parsed_error != .None || parsed > MATRIX_DIM_LIMIT {
		emit_matrix_count_tail(&state, span, "Array count too large, ", text)
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Overflow
	}
	if parsed == 0 {
		if is_row {
			emit_matrix_count_tail(&state, span, "Invalid matrix row count, expected 1+ rows, got ", text)
		} else {
			emit_matrix_count_tail(&state, span, "Invalid matrix column count, expected 1+ columns, got ", text)
		}
		if state.exhausted {
			return 0, state.diagnostics, .Exhausted
		}
		return 0, state.diagnostics, .Invalid_Value
	}
	if state.exhausted {
		return 0, state.diagnostics, .Exhausted
	}
	return parsed, state.diagnostics, .None
}

// Checks one matrix element cap: shapes past 64 cells report
// SEM035 naming the folded dimensions and the cell product at
// the whole matrix type span.
@(require_results)
check_matrix_cap :: proc(rows_text, cols_text: string, rows, cols: u64, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	cells := rows * cols
	cell_digits: [24]u8
	cell_text := render_u64(cells, cell_digits[:])
	if len(cell_text) == 0 {
		return state.diagnostics, .Invalid_Value
	}
	before := "Matrix types are limited to a maximum of 64 elements, got "
	middle := " by "
	after := " ("
	tail := " elements)"
	need := len(before) + len(rows_text) + len(middle) + len(cols_text) + len(after) + len(cell_text) + len(tail)
	if state.text_used + need > len(state.text) {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], rows_text)
	at += len(rows_text)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], cols_text)
	at += len(cols_text)
	copy(state.text[at:], after)
	at += len(after)
	copy(state.text[at:], cell_text)
	at += len(cell_text)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	append_message(&state, diagnostic.Message{"SEM035", .Error, span, string(state.text[at - need:at]), nil, nil, ""})
	return state.diagnostics, .None
}

// Checks one matrix element domain: integers and floats pass
// through the caller's unwrapping while every other domain
// reports SEM035 naming the rendered goal. Complex types have no
// table kind yet, so no resolvable element reaches the complex
// branch; the wording stays reference-exact regardless.
@(require_results)
check_matrix_element :: proc(artifact: Artifact, elem: Type_ID, rendered: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text_pool: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text_pool}
	current := elem
	for _ in 0..=8 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return state.diagnostics, info_error
		}
		if info.kind != .Distinct && info.kind != .Alias {
			if info.kind == .Integer || info.kind == .Float {
				return state.diagnostics, .None
			}
			break
		}
		if info.elem_a == 0 {
			return state.diagnostics, .Dangling_Reference
		}
		current = info.elem_a
	}
	emit_matrix_count_tail(&state, span, "Matrix elements types are limited to integers, floats, and complex, got ", rendered)
	if state.exhausted {
		return state.diagnostics, .Exhausted
	}
	return state.diagnostics, .Invalid_Value
}

@(private="package")
emit_matrix_count :: proc(state: ^name_check_state, span: source.Span, complaint: string) {
	message, message_ok := compose_message(state, complaint, "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM035", .Error, span, message, nil, nil, ""})
}

@(private="package")
emit_matrix_count_tail :: proc(state: ^name_check_state, span: source.Span, before, value: string) {
	message, message_ok := compose_message(state, before, value, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM035", .Error, span, message, nil, nil, ""})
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

// Size and align in bytes of a type from artifact content and the
// explicit target description. Aliases and distinct
// bindings resolve transparently; composite representations use the
// explicit target metrics.
@(require_results)
type_extent :: proc "contextless" (artifact: Artifact, id: Type_ID, description: target.Description) -> (size: u64, align: u64, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, 0, data_error
	}
	return extent_rec(data, id, description, 0)
}

// Byte offset of a struct field symbol within its aggregate. Union
// variants and raw-union fields sit at the payload offset, 0.
@(require_results)
field_offset :: proc "contextless" (artifact: Artifact, struct_type: Type_ID, symbol: Symbol_ID, description: target.Description) -> (u64, Error) {	data, data_error := artifact_data(artifact)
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
	if data.retained_layout_bound && data.retained_layout != description.layout {
		return 0, .Invalid_Kind
	}
	policy, attached := find_policy(data, struct_type)
	if attached && info.retained_struct && (info.retained_struct_packed || info.retained_struct_raw_union || info.retained_struct_align != 0) {
		return 0, .Invalid_Kind
	}
	if info.kind == .Union {
		if member.kind != .Variable || member_name(data, member) != "" {
			return 0, .Invalid_Symbol
		}
		return 0, .None
	}
	if info.kind != .Struct {
		return 0, .Invalid_Kind
	}
	if policy.layout == .Raw_Union || info.retained_struct && info.retained_struct_raw_union {
		if member.kind != .Variable {return 0, .Invalid_Symbol}
		return 0, .None
	}
	offset: u64
	for candidate, i in data.symbols {
		if candidate.scope != info.members || candidate.kind == .Import_Name {
			continue
		}
		field_size, field_align, field_error := extent_rec(data, candidate.type, description, 0)
		if field_error != .None {
			return 0, field_error
		}
		effective := clamp_align(field_align, policy, policy.layout == .Packed || info.retained_struct_packed)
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

// One named-field resolution within a struct type: the cumulative
// byte offset following `using` promotion in declaration order.
// Direct members answer their layout offset; promoted fields add the
// carrier offset. Resolutions crossing a pointer carrier (or a
// pointer pointee, per the caller) answer embedded with a zero
// offset instead. Anything unresolvable (missing names, non-struct
// kinds, unreadable storage, unlayoutable members, promotion cycles)
// answers found=false without diagnostics, so the caller reports its
// own shape. Construction failures return Errors.
@(require_results)
struct_field_location :: proc(artifact: Artifact, struct_id: Type_ID, field: string, description: target.Description) -> (location: Field_Location, error: Error) {
	return field_location_rec(artifact, struct_id, field, description, 0)
}

// One resolved field position: the cumulative offset, whether the
// field resolves at all, and whether the resolution crosses a
// pointer (for which no offset exists).
Field_Location :: struct {
	offset:   u64,
	found:    bool,
	embedded: bool,
}

@(private="package", require_results)
field_location_rec :: proc(artifact: Artifact, struct_id: Type_ID, field: string, description: target.Description, depth: int) -> (Field_Location, Error) {
	if depth > 32 {
		return {}, .None
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	current, unwrap_ok := unwrap_distinct(artifact, struct_id)
	if !unwrap_ok || current == 0 || u64(current) > u64(len(data.types)) {
		return {}, .Invalid_Type
	}
	info := data.types[int(current) - 1]
	if info.kind != .Struct {
		return {}, .None
	}
	// Direct members win over promotion, in table order.
	if direct := scope_member(data, info.members, field, false); direct != 0 {
		at, offset_error := field_offset(artifact, current, direct, description)
		if offset_error != .None {
			return {}, offset_error
		}
		return Field_Location{offset = at, found = true}, .None
	}
	// Otherwise each `using` carrier contributes its offset, in
	// declaration order. Pointer carriers embed the field instead
	// of offsetting it; anything else unresolvable keeps looking.
	for edge in data.usings {
		if edge.scope != info.members || edge.symbol == 0 || u64(edge.symbol) > u64(len(data.symbols)) {
			continue
		}
		carrier := data.symbols[int(edge.symbol) - 1]
		if carrier.type == 0 {
			continue
		}
		canonical, canonical_error := type_identity(artifact, carrier.type)
		if canonical_error != .None || canonical == 0 {
			return {}, canonical_error
		}
		carrier_info, carrier_error := type_info(artifact, canonical)
		if carrier_error != .None {
			return {}, carrier_error
		}
		nested := canonical
		if carrier_info.kind == .Distinct {
			inner_unwrapped, inner_unwrap_ok := unwrap_distinct(artifact, canonical)
			if !inner_unwrap_ok || inner_unwrapped == 0 {
				continue
			}
			nested_info, nested_error := type_info(artifact, inner_unwrapped)
			if nested_error != .None {
				return {}, nested_error
			}
			nested = inner_unwrapped
			carrier_info = nested_info
		}
		if carrier_info.kind == .Pointer {
			pointed, pointed_error := type_identity(artifact, carrier_info.elem_a)
			if pointed_error != .None || pointed == 0 {
				return {}, pointed_error
			}
			inner, inner_error := field_location_rec(artifact, pointed, field, description, depth + 1)
			if inner_error != .None {
				return {}, inner_error
			}
			if inner.found {
				return Field_Location{found = true, embedded = true}, .None
			}
			continue
		}
		if carrier_info.kind != .Struct {
			continue
		}
		base, base_error := field_offset(artifact, current, edge.symbol, description)
		if base_error != .None {
			return {}, base_error
		}
		inner, inner_error := field_location_rec(artifact, nested, field, description, depth + 1)
		if inner_error != .None {
			return {}, inner_error
		}
		if !inner.found {
			continue
		}
		if inner.embedded {
			return Field_Location{found = true, embedded = true}, .None
		}
		total, total_error := add_checked(base, inner.offset)
		if total_error != .None {
			return {}, total_error
		}
		return Field_Location{offset = total, found = true}, .None
	}
	return {}, .None
}

// Tag offset and width in bytes for a union. Unions without variants
// or raw-union structs carry no tag and report zeros.
@(require_results)
union_tag :: proc "contextless" (artifact: Artifact, union_type: Type_ID, description: target.Description) -> (offset: u64, width: u64, error: Error) {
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
	payload_size, _, payload_error := union_payload(data, info, description, 0)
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
extent_rec :: proc "contextless" (data: ^Artifact_Data, id: Type_ID, description: target.Description, depth: int) -> (u64, u64, Error) {
	if data.retained_layout_bound && data.retained_layout != description.layout {
		return 0, 0, .Invalid_Kind
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return 0, 0, .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Basic:
		return primitive_extent(info, description)
	case .Boolean, .Integer, .Float, .Pointer, .Multi_Pointer, .Raw_Pointer,
	     .String, .Any, .CString, .Typeid:
		return primitive_extent(info, description)
	case .Alias, .Distinct:
		return extent_rec(data, info.elem_a, description, depth)
	case .Poly:
		return 0, 0, .Invalid_Kind
	case .Enum, .Bit_Field:
		return extent_rec(data, info.elem_a, description, depth)
	case .Array, .Enumerated_Array:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		elem_size, elem_align, elem_error := extent_rec(data, info.elem_a, description, depth + 1)
		if elem_error != .None {
			return 0, 0, elem_error
		}
		if info.count != 0 && elem_size > max(u64) / info.count {
			return 0, 0, .Overflow
		}
		return info.count * elem_size, elem_align, .None
	case .Fixed_Dynamic_Array:
		if depth >= MAX_LAYOUT_DEPTH {return 0, 0, .Invalid_Type}
		elem_size, elem_align, elem_error := extent_rec(data, info.elem_a, description, depth + 1)
		if elem_error != .None {return 0, 0, elem_error}
		integer_size := u64(description.layout.int_size)
		if integer_size == 0 {return 0, 0, .Invalid_Kind}
		if info.count != 0 && elem_size > max(u64) / info.count {return 0, 0, .Overflow}
		size, align_error := align_up(info.count * elem_size, integer_size)
		if align_error != .None {return 0, 0, align_error}
		add_error: Error
		size, add_error = add_checked(size, integer_size)
		if add_error != .None {return 0, 0, add_error}
		alignment := max(elem_align, integer_size)
		size, align_error = align_up(size, alignment)
		if align_error != .None {return 0, 0, align_error}
		return size, alignment, .None
	case .SIMD:
		if depth >= MAX_LAYOUT_DEPTH {return 0, 0, .Invalid_Type}
		elem_size, _, elem_error := extent_rec(data, info.elem_a, description, depth + 1)
		if elem_error != .None {return 0, 0, elem_error}
		limit := u64(description.layout.max_simd_align)
		if elem_size == 0 || limit == 0 {return 0, 0, .Invalid_Kind}
		if info.count != 0 && elem_size > max(u64) / info.count {return 0, 0, .Overflow}
		size := info.count * elem_size
		alignment := u64(1)
		for alignment < size && alignment < limit {alignment *= 2}
		return size, min(alignment, limit), .None
	case .Slice, .Dynamic_Array, .SOA_Pointer:
		integer_size := u64(description.layout.int_size)
		pointer_size := u64(description.layout.pointer_size)
		if integer_size == 0 || pointer_size == 0 {return 0, 0, .Invalid_Kind}
		if info.kind == .Slice || info.kind == .SOA_Pointer {return 2 * integer_size, integer_size, .None}
		return 3 * integer_size + 2 * pointer_size, integer_size, .None
	case .Map:
		pointer_size := u64(description.layout.pointer_size)
		if pointer_size == 0 {return 0, 0, .Invalid_Kind}
		return 4 * pointer_size, pointer_size, .None
	case .Proc:
		return primitive_extent(Type_Info{kind = .Raw_Pointer}, description)
	case .Matrix:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		elem_size, elem_align, elem_error := extent_rec(data, info.elem_a, description, depth + 1)
		if elem_error != .None {
			return 0, 0, elem_error
		}
		if info.retained_matrix {
			limit := u64(description.layout.max_simd_align)
			if limit == 0 {return 0, 0, .Invalid_Kind}
			elem_align = min(elem_align, limit)
		}
		if info.rows != 0 && elem_size > max(u64) / info.rows {
			return 0, 0, .Overflow
		}
		cells := info.rows * elem_size
		if info.cols != 0 && cells > max(u64) / info.cols {
			return 0, 0, .Overflow
		}
		return cells * info.cols, elem_align, .None
	case .Bit_Set:
		return bit_set_extent(data, info, description, depth)
	case .Tuple:
		return retained_tuple_extent(data, id, description, depth)
	case .Struct:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		if _, attached := find_policy(data, id); info.retained_struct && !attached {
			if info.retained_struct_raw_union {
				return retained_struct_raw_extent(data, info, description, depth + 1)
			}
			policy := Aggregate_Policy{}
			if info.retained_struct_packed {policy.layout = .Packed}
			policy.align = info.retained_struct_align
			return struct_extent(data, info, policy, description, depth + 1)
		}
		policy, _ := find_policy(data, id)
		if info.retained_struct && (info.retained_struct_packed || info.retained_struct_raw_union || info.retained_struct_align != 0) {
			return 0, 0, .Invalid_Kind
		}
		if policy.layout == .Raw_Union {
			payload_size, payload_align, payload_error := union_payload(data, info, description, depth + 1)
			if payload_error != .None {
				return 0, 0, payload_error
			}
			return payload_size, payload_align, .None
		}
		return struct_extent(data, info, policy, description, depth + 1)
	case .Union:
		if depth >= MAX_LAYOUT_DEPTH {
			return 0, 0, .Invalid_Type
		}
		if info.retained_union {
			if _, found := find_policy(data, id); found {return 0, 0, .Invalid_Kind}
			return retained_union_extent(data, info, description, depth + 1)
		}
		payload_size, payload_align, payload_error := union_payload(data, info, description, depth + 1)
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
	case .Void, .Invalid:
		return 0, 0, .Invalid_Kind
	}
	return 0, 0, .Invalid_Kind
}

@(private="package", require_results)
primitive_extent :: proc "contextless" (info: Type_Info, description: target.Description) -> (u64, u64, Error) {
	basic := target.Basic_Kind.Invalid
	switch info.kind {
	case .Basic:
		if info.basic.untyped != .Invalid {return 0, 0, .Invalid_Kind}
		basic = info.basic.typed
	case .Boolean:
		switch info.bits {
		case 0: basic = .Bool
		case 8: basic = .B8
		case 16: basic = .B16
		case 32: basic = .B32
		case 64: basic = .B64
		case: return 0, 0, .Invalid_Kind
		}
	case .Integer:
		switch info.bits {
		case 0: basic = .Int
		case UINTPTR_BITS: basic = .Uintptr
		case 8: basic = .I8
		case 16: basic = .I16
		case 32: basic = .I32
		case 64: basic = .I64
		case 128: basic = .I128
		case: return 0, 0, .Invalid_Kind
		}
	case .Float:
		switch info.bits {
		case 16: basic = .F16
		case 32: basic = .F32
		case 64: basic = .F64
		case: return 0, 0, .Invalid_Kind
		}
	case .Pointer, .Multi_Pointer, .Raw_Pointer:
		basic = .Rawptr
	case .String: basic = .String
	case .Any: basic = .Any
	case .CString: basic = .CString
	case .Typeid: basic = .Typeid
	// Matrices are composites, never primitives.
	case .Matrix:
		return 0, 0, .Invalid_Kind
	case .Void, .Alias, .Distinct, .Poly, .Slice, .Dynamic_Array, .Fixed_Dynamic_Array, .SOA_Pointer, .Array, .Enumerated_Array, .SIMD, .Tuple, .Map, .Struct, .Union, .Enum, .Bit_Set, .Bit_Field, .Proc, .Invalid:
		return 0, 0, .Invalid_Kind
	}
	extent := target.basic_layout(description, basic)
	if extent.size == 0 && extent.align == 0 {
		return 0, 0, .Invalid_Kind
	}
	return u64(extent.size), u64(extent.align), .None
}

@(private="package", require_results)
bit_set_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	if info.elem_b != 0 {
		return extent_rec(data, info.elem_b, description, depth)
	}
	basic := target.Basic_Kind.Invalid
	switch {
	case info.count <= 8: basic = .U8
	case info.count <= 16: basic = .U16
	case info.count <= 32: basic = .U32
	case info.count <= 64: basic = .U64
	case info.count <= 128: basic = .U128
	case: return 0, 0, .Too_Small
	}
	extent := target.basic_layout(description, basic)
	if extent.size == 0 && extent.align == 0 {return 0, 0, .Invalid_Kind}
	return u64(extent.size), u64(extent.align), .None
}

@(private="package", require_results)
struct_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, policy: Aggregate_Policy, description: target.Description, depth: int) -> (u64, u64, Error) {
	offset: u64
	struct_align: u64 = 1
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind == .Import_Name {
			continue
		}
		field_size, field_align, field_error := extent_rec(data, symbol.type, description, depth)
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
union_payload :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	payload: u64
	payload_align: u64 = 1
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		variant_size, variant_align, variant_error := extent_rec(data, symbol.type, description, depth)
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

// Answers one union's variant types in declaration order into the
// caller buffer, reporting how many fit. Union member scopes hold
// exactly the recorded blank variable members, so order follows
// symbol recording. Composite checking trials bare literals
// against each variant; anything else keeps its own path.
@(require_results)
union_variant_types :: proc(artifact: Artifact, id: Type_ID, out: []Type_ID) -> (count: int, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(id) - 1]
	if info.kind != .Union {
		return 0, .Invalid_Kind
	}
	count = 0
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {
			continue
		}
		if member_name(data, symbol) != "" {
			continue
		}
		if count >= len(out) {
			return count, .Too_Large
		}
		out[count] = symbol.type
		count += 1
	}
	return count, .None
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
	current := aggregate
	info: Type_Info
	for {
		canonical, canonical_error := type_identity(artifact, current)
		if canonical_error != .None { return 0, false, canonical_error }
		info, canonical_error = type_info(artifact, canonical)
		if canonical_error != .None { return 0, false, canonical_error }
		if info.kind != .Distinct { break }
		current = info.elem_a
	}
	if info.kind != .Struct { return 0, false, .None }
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
// and typed mismatches the caller place tail (` in a structure
// literal`, ` in an array literal`, ` in a map literal`).
// Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_value :: proc(artifact: Artifact, goal: Type_ID, value: Operand, span: source.Span, spelling, folded, goal_spelling, place: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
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
	if side.boolean_result && (conversion.kind == .Convert || conversion.kind == .Close) {
		emit_boolean_result_conversion(&state, span, spelling, rendered, side, is_integer_goal(artifact, goal), "SEM027", "Convert the value to the element type explicitly.")
		return drained(&state)
	}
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
		emit_convert_composite(&state, span, spelling, rendered, conversion.source, fold_or_spelling(folded, spelling), untyped_zero_boolean_goal(artifact, goal, side))
	case .Close:
		emit_enum_composite(&state, span, spelling, rendered, conversion.source)
	case .Assign:
		emit_assign_composite(&state, span, spelling, domain_name(side), rendered, place)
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

// Reports a parenthesized composite head whose inner type does not
// resolve: the illegal shape naming `invalid type` at the whole
// literal span. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_invalid_head :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_illegal_composite(&state, span, "invalid type")
	return drained(&state)
}

// Checks a composite literal over a scalar, enumeration,
// cstring, typeid, or pointer goal: empty element lists conclude
// cleanly as the zero value while valued lists report the
// reference shape (the illegal form naming the unwrapped base for
// integers, floats, booleans, strings, cstrings, and typeids, the
// invalid form naming the head spelling for enumerations and the
// rendered type for pointers) at the whole literal. Every other
// goal answers unhandled with no diagnostics so the caller keeps
// its legacy path. Composite violations report `SEM027`. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_composite_scalar :: proc(artifact: Artifact, goal: Type_ID, head_spelling: string, span: source.Span, empty: bool, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (handled: bool, diagnostics: int, error: Error) {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return false, 0, canonical_error
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return false, 0, info_error
	}
	unwrapped := canonical
	if info.kind == .Distinct {
		nested, nested_ok := unwrap_distinct(artifact, canonical)
		if !nested_ok {
			return false, 0, .None
		}
		unwrapped = nested
	}
	nested_info, nested_error := type_info(artifact, unwrapped)
	if nested_error != .None {
		return false, 0, nested_error
	}
	#partial switch nested_info.kind {
	case .Integer, .Float, .Boolean, .String, .Enum, .CString, .Typeid, .Pointer, .Raw_Pointer:
	case:
		return false, 0, .None
	}
	if empty {
		return true, 0, .None
	}
	state := name_check_state{messages = messages, labels = labels, text = text}
	if nested_info.kind == .Enum {
		emit_invalid_composite(&state, span, head_spelling)
		return true, drained(&state)
	}
	if nested_info.kind == .Pointer {
		rendered, rendered_ok := render_member_type(artifact, goal, description, scratch)
		if !rendered_ok {
			return false, 0, .None
		}
		emit_invalid_composite(&state, span, rendered)
		return true, drained(&state)
	}
	name := "the operand type"
	#partial switch nested_info.kind {
	case .Integer:
		name = integer_name(nested_info.signed, nested_info.bits)
	case .Float:
		switch nested_info.bits {
		case 16:
			name = "f16"
		case 32:
			name = "f32"
		case 64:
			name = "f64"
		}
	case .Boolean:
		name = boolean_name(nested_info.bits)
	case .String:
		name = "string"
	case .Raw_Pointer:
		name = "rawptr"
	case .CString:
		name = "cstring"
	case .Typeid:
		name = "typeid"
	}
	emit_illegal_composite(&state, span, name)
	return true, drained(&state)
}

// Checks positional arity against the field count: too many
// reports at the first excess value span, too few at the closing
// brace. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
// Checks one bit-set literal entry toward the element type:
// typed values must match the element exactly, untyped values
// convert through the shared composite entry, and integer
// constants over range-form sets must sit inside the recorded
// bounds. Range and keyed entries never reach here: the driver
// rejects them first. Duplicates stay clean. Bit-set violations
// report `SEM027`. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_bit_set_value :: proc(artifact: Artifact, bitset, elem: Type_ID, elem_spelling, value_spelling, value_folded, value_type_spelling: string, value: Operand, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return 0, side_error
	}
	if side.type != 0 {
		equal, equal_error := types_equal(artifact, side.type, elem)
		if equal_error != .None {
			return 0, equal_error
		}
		if !equal {
			state := name_check_state{messages = messages, labels = labels, text = text}
			emit_bit_set_assign(&state, span, value_spelling, value_type_spelling, elem_spelling)
			return drained(&state)
		}
	} else {
		found, convert_error := check_composite_value(artifact, elem, value, span, value_spelling, value_folded, elem_spelling, "", description, scratch, messages, labels, text)
		if convert_error != .None {
			return found, convert_error
		}
		if found > 0 {
			return found, .None
		}
	}
	return check_bit_set_bounds(artifact, bitset, side, value_spelling, value_folded, span, scratch, messages, labels, text)
}

// Reports one keyed entry in a bit-set literal: designators never
// belong there. Bit-set violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_bit_set_keyed :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "'field = value' in a bit_set literal is not allowed", "", "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "List plain values instead."})
	return drained(&state)
}

// Reports one range entry in a bit-set literal, quoting the
// operator spelling. Bit-set violations report `SEM027`. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_bit_set_operator :: proc(op: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Unknown operator '", op, "'")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "List plain values instead."})
	return drained(&state)
}

// Reports one `nil` entry in a bit-set literal: with no goal
// type the nil has nothing to convert toward. Bit-set violations
// report `SEM027`. Borrows caller diagnostic buffers for the call
// and retains nothing.
@(require_results)
check_bit_set_nil :: proc(spelling, goal: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_convert(&state, spelling, goal, "untyped nil")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a value of the element type."})
	return drained(&state)
}

// Checks one converted entry constant against its range-form
// bit-set bounds: non-constant values and enum-form sets stay
// clean, while out-of-range integer constants report with the
// written spelling, the folded value, and the inclusive display
// range. Unreadable bounds keep the unchecked path. Bit-set
// violations report `SEM027`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_bit_set_bounds :: proc(artifact: Artifact, bitset: Type_ID, side: Side, spelling, folded: string, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if side.constant == 0 {
		return drained(&state)
	}
	info, info_error := constant_info(artifact, side.constant)
	if info_error != .None {
		return state.diagnostics, info_error
	}
	if info.kind != .Integer {
		return drained(&state)
	}
	value, value_error := constant_text(artifact, side.constant)
	if value_error != .None {
		return state.diagnostics, value_error
	}
	lower, upper, exclusive, range_ok := bit_set_range(artifact, bitset)
	if !range_ok {
		return drained(&state)
	}
	low, low_error := constant_text(artifact, lower)
	if low_error != .None {
		return state.diagnostics, low_error
	}
	high, high_error := constant_text(artifact, upper)
	if high_error != .None {
		return state.diagnostics, high_error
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
			return 0, .Allocation_Failed
		}
		// Scratch-owned: the difference escapes into the composed
		// message and lives as long as the caller's diagnostics,
		// like composed text.
		decremented, sub_error := const_sub(high, "1", room, scratch)
		if sub_error != .None {
			return drained(&state)
		}
		top = decremented
	}
	low_order, cmp_low_error := const_cmp(value, low, scratch)
	if cmp_low_error != .None {
		return drained(&state)
	}
	high_order, cmp_error := const_cmp(value, top, scratch)
	if cmp_error != .None {
		return drained(&state)
	}
	if low_order >= 0 && high_order <= 0 {
		return drained(&state)
	}
	emit_bit_set_bounds(&state, span, spelling, fold_or_spelling(folded, spelling), low, top)
	return drained(&state)
}

// Answers one range-form bit set's bound constants with its
// exclusivity. Enum-form sets and broken links answer unhappy.
@(private="package", require_results)
bit_set_range :: proc(artifact: Artifact, bitset: Type_ID) -> (lower, upper: Constant_ID, exclusive: bool, ok: bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, 0, false, false
	}
	for row in data.bit_ranges {
		if row.owner == bitset {
			return row.lower, row.upper, row.exclusive, true
		}
	}
	return 0, 0, false, false
}

@(private="package")
emit_bit_set_assign :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string) {
	message, message_ok := compose_bit_set_assign(state, spelling, source, goal)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a value of the element type."})
}

@(private="package", require_results)
compose_bit_set_assign :: proc(state: ^name_check_state, spelling, source, goal: string) -> (string, bool) {
	before := "Cannot assign value '"
	middle := "' of type '"
	between := "' to '"
	after := "' in a bit_set literal"
	need := len(before) + len(spelling) + len(middle) + len(source) + len(between) + len(goal) + len(after)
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
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_bit_set_bounds :: proc(state: ^name_check_state, span: source.Span, spelling, folded, low, high: string) {
	message, message_ok := compose_bit_set_bounds(state, spelling, folded, low, high)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a value inside the bit-set range."})
}

@(private="package", require_results)
compose_bit_set_bounds :: proc(state: ^name_check_state, spelling, folded, low, high: string) -> (string, bool) {
	before := "Bit field value out of bounds, "
	middle := " ("
	between := ") not in the range "
	mid := " .. "
	need := len(before) + len(spelling) + len(middle) + len(folded) + len(between) + len(low) + len(mid) + len(high)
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
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], low)
	at += len(low)
	copy(state.text[at:], mid)
	at += len(mid)
	copy(state.text[at:], high)
	at += len(high)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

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

// Checks one `any` literal's arity: empty and exact pairs conclude
// cleanly, single entries report the shortage at the closing brace
// point, and long lists report at the first excess entry span.
// Composite violations report `SEM027`. Borrows caller diagnostic
// buffers for the call and retains nothing.
@(require_results)
check_any_arity :: proc(got: int, brace, excess: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if got == 2 || got == 0 {
		return drained(&state)
	}
	if got > 2 {
		emit_many_any(&state, excess)
	} else {
		emit_few_any(&state, brace, got)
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
emit_illegal_composite :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Illegal compound literal, ", name, " cannot be used as a compound literal with fields")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a conversion instead of a literal."})
}

@(private="package")
emit_invalid_composite :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Invalid compound literal type '", name, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a struct, array, slice, or map goal."})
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
	// The reference points the shortage at the closing brace: the
	// incoming brace span collapses to a point at its start.
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM027", .Error, point, message, nil, nil, "Add the missing values."})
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

// Checks one `any` literal entry value against its positional slot:
// slot 0 takes the rawptr goal, any other slot the typeid goal.
// Pointers (multi-pointers and distinct-based pointers included)
// fit the rawptr slot and typeids fit the typeid slot. Typed
// mismatches take the assign shape naming the value source text
// with the ` in an 'any' literal` tail; untyped constants take the
// `got` convert shape. Nil never reaches this checker: the driver
// concludes nil entries cleanly before calling. Composite
// violations report `SEM027`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_any_slot :: proc(artifact: Artifact, slot: int, value: Operand, span: source.Span, spelling, folded: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	goal := "typeid"
	if slot == 0 {
		goal = "rawptr"
	}
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return state.diagnostics, side_error
	}
	if side.type != 0 {
		if any_slot_accepts(artifact, side.type, slot) {
			return drained(&state)
		}
		emit_assign_composite(&state, span, spelling, assign_source_name(artifact, side, description, scratch), goal, " in an 'any' literal")
		return drained(&state)
	}
	emit_convert_composite(&state, span, spelling, goal, domain_name(side), fold_or_spelling(folded, spelling), false)
	return drained(&state)
}

// Whether a typed `any` literal entry fits its positional slot:
// the rawptr slot takes pointers, multi-pointers, and distinct
// types built over them; the typeid slot takes typeids only.
// Anything unresolvable answers false so the caller reports.
@(private="package", require_results)
any_slot_accepts :: proc(artifact: Artifact, id: Type_ID, slot: int) -> bool {
	if slot != 0 {
		info, info_error := type_info(artifact, id)
		if info_error != .None {
			return false
		}
		return info.kind == .Typeid
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return false
	}
	current := id
	for _ in 0..=len(data.types) {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return false
		}
		#partial switch info.kind {
		case .Pointer, .Multi_Pointer:
			return true
		case .Distinct:
			nested, nested_ok := unwrap_distinct(artifact, current)
			if !nested_ok || nested == 0 {
				return false
			}
			current = nested
		case:
			return false
		}
	}
	return false
}

// Reports a keyed entry where a positional one belongs or the
// reverse inside an `any` literal, naming the literal. Composite
// violations report `SEM027`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_any_mixture :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_mixture_any(&state, span)
	return drained(&state)
}

// Reports one `any` literal keyed entry name: unknown fields and
// repeats report at the entry span. Composite violations report
// `SEM027`. Borrows caller diagnostic buffers for the call and
// retains nothing.
@(require_results)
check_any_field :: proc(span: source.Span, name: string, duplicate: bool, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if duplicate {
		emit_duplicate_any(&state, span, name)
	} else {
		emit_unknown_any(&state, span, name)
	}
	return drained(&state)
}

@(private="package")
emit_mixture_any :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Mixture of 'field = value' and value elements in a 'any' literal is not allowed", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use one element style in the literal."})
}

@(private="package")
emit_unknown_any :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Unknown field '", name, "' in 'any' literal")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Name a field of the 'any' literal."})
}

@(private="package")
emit_duplicate_any :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Duplicate field '", name, "' in 'any' literal")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the repeated field."})
}

@(private="package")
emit_few_any :: proc(state: ^name_check_state, span: source.Span, got: int) {
	got_digits: [32]u8
	message, message_ok := compose_few_any(state, render_u64(u64(got), got_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	// The reference points the shortage at the closing brace: the
	// incoming brace span collapses to a point at its start.
	point := source.Span{span.file, span.start, span.start}
	append_message(state, diagnostic.Message{"SEM027", .Error, point, message, nil, nil, "Add the missing values."})
}

@(private="package", require_results)
compose_few_any :: proc(state: ^name_check_state, got: string) -> (string, bool) {
	before := "Too few values in 'any' literal, expected 2, got "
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

@(private="package")
emit_many_any :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_many_any(state)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the extra values."})
}

@(private="package", require_results)
compose_many_any :: proc(state: ^name_check_state) -> (string, bool) {
	text := "Too many values in 'any' literal, expected 2"
	if state.text_used + len(text) > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], text)
	at += len(text)
	state.text_used = at
	return string(state.text[at - len(text):at]), true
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

// Checks fixed-array arity against the element count: too few
// reports at the whole literal. Counts are element positions;
// the goal count fits in sixty-four bits. Composite violations
// report `SEM027`. Borrows caller diagnostic buffers for the
// call and retains nothing.
@(require_results)
check_array_few :: proc(expected: u64, got: int, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if got < 0 || u64(got) >= expected {
		return drained(&state)
	}
	expected_digits: [32]u8
	got_digits: [32]u8
	emit_few_array(&state, span, render_u64(expected, expected_digits[:]), render_u64(u64(got), got_digits[:]))
	return drained(&state)
}

// Reports one positional value past the fixed-array count at
// the extra value span. Indices count from zero; the count fits
// in sixty-four bits. Composite violations report `SEM027`.
// Borrows caller diagnostic buffers for the call and retains
// nothing.
@(require_results)
check_array_extra :: proc(index, count: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	index_digits: [32]u8
	count_digits: [32]u8
	emit_extra_array(&state, span, render_u64(index, index_digits[:]), render_u64(count, count_digits[:]))
	return drained(&state)
}

// Reports one matrix literal with too few values at the whole
// literal span. Composite violations report `SEM027`. Borrows
// caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_matrix_few :: proc(expected, got: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	expected_digits: [24]u8
	got_digits: [24]u8
	emit_few_matrix(&state, span, render_u64(expected, expected_digits[:]), render_u64(got, got_digits[:]))
	return drained(&state)
}

// Reports one matrix literal entry past the cell count at the
// entry span. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_matrix_extra :: proc(index, count: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	index_digits: [24]u8
	count_digits: [24]u8
	emit_extra_matrix(&state, span, render_u64(index, index_digits[:]), render_u64(count, count_digits[:]))
	return drained(&state)
}

// Reports one matrix designator outside `0..<count` at the whole
// entry span. The magnitude is the wrapped sixty-four-bit index
// with a separate sign. Composite violations report `SEM027`.
// Borrows caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_matrix_designator :: proc(negative: bool, magnitude, count: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	index_digits: [24]u8
	count_digits: [24]u8
	emit_designator_matrix(&state, span, negative, render_u64(magnitude, index_digits[:]), render_u64(count, count_digits[:]))
	return drained(&state)
}

// Reports one repeated matrix designator index at the repeated
// entry span, reusing the shared duplicate shape with the matrix
// kind. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_matrix_duplicate :: proc(index: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	return check_array_duplicate(index, "matrix", span, messages, labels, text)
}

// Reports one union goal that no variant of a bare composite
// literal matches at the whole literal span. Composite violations
// report `SEM027`. Borrows caller diagnostic buffers for the call
// and retains nothing.
@(require_results)
check_union_no_variant :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "No variant of the union '", name, "' matches this compound literal")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Name the intended variant explicitly."})
	return drained(&state)
}

// Reports one union-headed composite literal at the whole literal
// span, naming the written head. Composite violations report
// `SEM027`. Borrows caller diagnostic buffers for the call and
// retains nothing.
@(require_results)
check_union_invalid_head :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_invalid_composite(&state, span, name)
	return drained(&state)
}

// Reports one bare composite literal without a goal type at the
// whole literal span. Composite violations report `SEM027`.
// Borrows caller diagnostic buffers for the call and retains nothing.
@(require_results)
check_missing_composite_type :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Missing type in compound literal", "", "")
	if !message_ok {
		state.exhausted = true
		return state.diagnostics, .Exhausted
	}
	append_message(&state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Name the literal type explicitly."})
	return drained(&state)
}

// Reports one bare composite literal elaborating against an
// invalid goal type at the whole literal span. Composite
// violations report `SEM027`. Borrows caller diagnostic buffers
// for the call and retains nothing.
@(require_results)
check_composite_invalid_goal :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_illegal_composite(&state, span, "invalid type")
	return drained(&state)
}

// Reports one array designator outside `0..<count` at the whole
// entry span. The magnitude is the wrapped sixty-four-bit index
// with a separate sign, so negative designators render signed.
// Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_array_designator :: proc(negative: bool, magnitude, count: u64, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	index_digits: [32]u8
	count_digits: [32]u8
	emit_designator_array(&state, span, negative, render_u64(magnitude, index_digits[:]), render_u64(count, count_digits[:]))
	return drained(&state)
}

// Reports one array designator key that is not a constant
// integer at the whole entry span. Composite violations report
// `SEM027`. Borrows caller diagnostic buffers for the call and
// retains nothing.
@(require_results)
check_array_field :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_field_array(&state, span)
	return drained(&state)
}

// Reports one repeated array designator index at the repeated
// entry span. The index is the wrapped sixty-four-bit value the
// designator selected; the kind names the literal (`array` or
// `slice`). Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_array_duplicate :: proc(index: u64, kind: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	index_digits: [32]u8
	emit_duplicate_array(&state, span, render_u64(index, index_digits[:]), kind)
	return drained(&state)
}

// Reports one positional value in a map literal at the value
// span. Composite violations report `SEM027`. Borrows caller
// diagnostic buffers for the call and retains nothing.
@(require_results)
check_map_positional :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_positional_map(&state, span)
	return drained(&state)
}

// SEM027 emitters: array and map literal violations.
@(private="package")
emit_few_array :: proc(state: ^name_check_state, span: source.Span, expected, got: string) {
	message, message_ok := compose_few_array(state, expected, got)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Add the missing values."})
}

@(private="package", require_results)
compose_few_array :: proc(state: ^name_check_state, expected, got: string) -> (string, bool) {
	before := "Expected "
	middle := " values for this array literal, got "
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
emit_extra_array :: proc(state: ^name_check_state, span: source.Span, index, count: string) {
	message, message_ok := compose_extra_array(state, index, count)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the extra values."})
}

@(private="package", require_results)
compose_extra_array :: proc(state: ^name_check_state, index, count: string) -> (string, bool) {
	before := "Index "
	middle := " is out of bounds (>= "
	after := ") for array literal"
	need := len(before) + len(index) + len(middle) + len(count) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], index)
	at += len(index)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], count)
	at += len(count)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_designator_array :: proc(state: ^name_check_state, span: source.Span, negative: bool, index, count: string) {
	message, message_ok := compose_designator_array(state, negative, index, count)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use an index inside the bounds."})
}

@(private="package", require_results)
compose_designator_array :: proc(state: ^name_check_state, negative: bool, index, count: string) -> (string, bool) {
	before := "Index "
	middle := " is out of bounds (0..<"
	after := ") for array literal"
	sign := 0
	if negative {
		sign = 1
	}
	need := len(before) + sign + len(index) + len(middle) + len(count) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	if negative {
		state.text[at] = '-'
		at += 1
	}
	copy(state.text[at:], index)
	at += len(index)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], count)
	at += len(count)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_field_array :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Expected a constant integer as an array field", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use a constant integer index."})
}

@(private="package")
emit_duplicate_array :: proc(state: ^name_check_state, span: source.Span, index, kind: string) {
	message, message_ok := compose_duplicate_array(state, index, kind)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the repeated field."})
}

@(private="package", require_results)
compose_duplicate_array :: proc(state: ^name_check_state, index, kind: string) -> (string, bool) {
	before := "Duplicate field index "
	middle := " for "
	after := " literal"
	need := len(before) + len(index) + len(middle) + len(kind) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], index)
	at += len(index)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], kind)
	at += len(kind)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_positional_map :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Only 'field = value' elements are allowed in a map literal", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use 'field = value' elements."})
}

// SEM027 emitters: matrix literal violations mirror the array
// shapes with the matrix noun.

@(private="package")
emit_few_matrix :: proc(state: ^name_check_state, span: source.Span, expected, got: string) {
	message, message_ok := compose_few_matrix(state, expected, got)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Add the missing values."})
}

@(private="package", require_results)
compose_few_matrix :: proc(state: ^name_check_state, expected, got: string) -> (string, bool) {
	before := "Expected "
	middle := " values for this matrix literal, got "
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
emit_extra_matrix :: proc(state: ^name_check_state, span: source.Span, index, count: string) {
	message, message_ok := compose_extra_matrix(state, index, count)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Remove the extra values."})
}

@(private="package", require_results)
compose_extra_matrix :: proc(state: ^name_check_state, index, count: string) -> (string, bool) {
	before := "Index "
	middle := " is out of bounds (>= "
	after := ") for matrix literal"
	need := len(before) + len(index) + len(middle) + len(count) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], index)
	at += len(index)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], count)
	at += len(count)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_designator_matrix :: proc(state: ^name_check_state, span: source.Span, negative: bool, index, count: string) {
	message, message_ok := compose_designator_matrix(state, negative, index, count)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Use an index inside the bounds."})
}

@(private="package", require_results)
compose_designator_matrix :: proc(state: ^name_check_state, negative: bool, index, count: string) -> (string, bool) {
	before := "Index "
	middle := " is out of bounds (0..<"
	after := ") for matrix literal"
	sign := 0
	if negative {
		sign = 1
	}
	need := len(before) + sign + len(index) + len(middle) + len(count) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	if negative {
		state.text[at] = '-'
		at += 1
	}
	copy(state.text[at:], index)
	at += len(index)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], count)
	at += len(count)
	copy(state.text[at:], after)
	at += len(after)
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
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, head, nil, notes, "Write a value the field type can represent."})
}

@(private="package")
emit_convert_composite :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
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
emit_assign_composite :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal, place: string) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, place)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM027", .Error, span, message, nil, nil, "Convert the value to the field type explicitly."})
}
