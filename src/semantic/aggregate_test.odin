package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"
import "core:testing"

@(private="package")
aggregate_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [1024]u8,
}

@(private="package")
test_description :: proc() -> target.Description {
	return target.windows_amd64()
}

@(private="package")
aggregate_member_scope :: proc(t: ^testing.T, artifact: Artifact) -> Scope_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, error := artifact_scope(artifact, root, .Block)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return fields
}

@(test)
enum_values_sequence_implicit_and_explicit :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, enum_error := artifact_enum(artifact, fields, base)
	testing.expect_value(t, enum_error, Error.None)
	if fields == 0 || base == 0 || enumeration == 0 {
		return
	}
	five, _ := artifact_constant_integer(artifact, 0, "5")
	entries := [?]Enum_Entry{
		{name = "A", span = {}},
		{name = "B", span = {}},
		{name = "C", value = five, has_value = true, span = {}},
		{name = "D", span = {}},
	}
	diagnostics: aggregate_case
	found, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	texts := [?]string{"0", "1", "5", "6"}
	data, _ := artifact_data(artifact)
	testing.expect(t, data != nil, "artifact data must be readable")
	if data == nil {
		return
	}
	testing.expect_value(t, len(data.enum_values), 4)
	for row, i in data.enum_values {
		constant := data.constants[int(row.value) - 1]
		got := string(data.pool[constant.text_off:constant.text_off + constant.text_len])
		testing.expect_value(t, got, texts[i])
		testing.expect_value(t, row.owner, enumeration)
		symbol := data.symbols[int(row.symbol) - 1]
		testing.expect_value(t, symbol.kind, Symbol_Kind.Constant)
		testing.expect_value(t, symbol.scope, fields)
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
enum_values_reject_overflow_and_restart :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, false, 8)
	enumeration, _ := artifact_enum(artifact, fields, base)
	if fields == 0 || base == 0 || enumeration == 0 {
		return
	}
	huge, _ := artifact_constant_integer(artifact, 0, "300")
	entries := [?]Enum_Entry{
		{name = "A", value = huge, has_value = true, span = {}},
		{name = "B", span = {}},
	}
	diagnostics: aggregate_case
	found, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM004")
	data, _ := artifact_data(artifact)
	if data == nil || len(data.enum_values) != 1 {
		testing.expect(t, false, "one value survives the overflow")
		return
	}
	constant := data.constants[int(data.enum_values[0].value) - 1]
	got := string(data.pool[constant.text_off:constant.text_off + constant.text_len])
	testing.expect_value(t, got, "0")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
enum_construction_rejects_non_integer_base :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	if fields == 0 || boolean == 0 {
		return
	}
	_, kind_error := artifact_enum(artifact, fields, boolean)
	testing.expect_value(t, kind_error, Error.Invalid_Kind)
	_, scope_error := artifact_enum(artifact, 99, boolean)
	testing.expect_value(t, scope_error, Error.Invalid_Scope)
	diagnostics: aggregate_case
	_, check_error := check_enum_values(artifact, boolean, nil, test_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.Invalid_Kind)
}

@(test)
float_bits_convert_to_integers_exactly :: proc(t: ^testing.T) {
	scratch := context.allocator
	out: [512]u8
	two, two_error := float_bits_to_integer(0x4000000000000000, 64, out[:], scratch)
	testing.expect_value(t, two_error, Error.None)
	testing.expect_value(t, two, "2")
	negative, negative_error := float_bits_to_integer(0xC0400000, 32, out[:], scratch)
	testing.expect_value(t, negative_error, Error.None)
	testing.expect_value(t, negative, "-3")
	_, fractional := float_bits_to_integer(0x3FF8000000000000, 64, out[:], scratch)
	testing.expect_value(t, fractional, Error.Truncates)
	_, unbounded := float_bits_to_integer(0x7FF0000000000000, 64, out[:], scratch)
	testing.expect_value(t, unbounded, Error.Invalid_Value)
}

@(private="package")
aggregate_enum_fixture :: proc(t: ^testing.T, artifact: Artifact, lower, upper: string) -> Type_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	scope, _ := artifact_scope(artifact, root, .Block)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, scope, base)
	if base == 0 || enumeration == 0 {
		return 0
	}
	scratch := context.allocator
	low, _ := artifact_constant_integer(artifact, 0, lower)
	high, _ := artifact_constant_integer(artifact, 0, upper)
	if low == 0 || high == 0 {
		return 0
	}
	entries := [?]Enum_Entry{
		{name = "LOW", value = low, has_value = true, span = {}},
		{name = "HIGH", value = high, has_value = true, span = {}},
	}
	diagnostics: aggregate_case
	_, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	if !testing.expect_value(t, check_error, Error.None) {
		return 0
	}
	return enumeration
}

@(test)
bit_sets_measure_widths_and_backing :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	mixed := aggregate_enum_fixture(t, artifact, "5", "11")
	if mixed == 0 {
		return
	}
	description := test_description()
	narrow, narrow_error := artifact_bit_set(artifact, mixed, 0, 0, 0, false, description, scratch)
	testing.expect_value(t, narrow_error, Error.None)
	info, _ := type_info(artifact, narrow)
	testing.expect_value(t, info.count, u64(7))
	size, align, _ := type_extent(artifact, narrow, description)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, align, u64(1))
	low, _ := artifact_constant_integer(artifact, 0, "0")
	high, _ := artifact_constant_integer(artifact, 0, "63")
	word, word_error := artifact_bit_set(artifact, 0, 0, low, high, false, description, scratch)
	testing.expect_value(t, word_error, Error.None)
	wide_size, wide_align, _ := type_extent(artifact, word, description)
	testing.expect_value(t, wide_size, u64(8))
	testing.expect_value(t, wide_align, u64(8))
	big_low, _ := artifact_constant_integer(artifact, 0, "0")
	big_high, _ := artifact_constant_integer(artifact, 0, "100")
	big, big_error := artifact_bit_set(artifact, 0, 0, big_low, big_high, false, description, scratch)
	testing.expect_value(t, big_error, Error.None)
	huge_size, huge_align, _ := type_extent(artifact, big, description)
	testing.expect_value(t, huge_size, u64(16))
	testing.expect_value(t, huge_align, u64(16))
	same, _ := types_equal(artifact, narrow, narrow)
	testing.expect(t, same, "a bit set always equals itself")
	twin, _ := artifact_bit_set(artifact, mixed, 0, 0, 0, false, description, scratch)
	equal, _ := types_equal(artifact, narrow, twin)
	testing.expect(t, equal, "bit sets over the same enumeration compare equal")
	other := aggregate_enum_fixture(t, artifact, "0", "3")
	other_set, _ := artifact_bit_set(artifact, other, 0, 0, 0, false, description, scratch)
	different, _ := types_equal(artifact, narrow, other_set)
	testing.expect(t, !different, "bit sets over different enums never compare equal")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
bit_sets_reject_bad_elements_and_backing :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	float, _ := artifact_float(artifact, 32)
	words, _ := artifact_integer(artifact, false, 64)
	narrow_int, _ := artifact_integer(artifact, false, 8)
	big_enum := aggregate_enum_fixture(t, artifact, "0", "63")
	if float == 0 || words == 0 || narrow_int == 0 || big_enum == 0 {
		return
	}
	description := test_description()
	_, element_error := artifact_bit_set(artifact, float, 0, 0, 0, false, description, scratch)
	testing.expect_value(t, element_error, Error.Invalid_Type)
	low, _ := artifact_constant_integer(artifact, 0, "0")
	high, _ := artifact_constant_integer(artifact, 0, "63")
	_, mixed_error := artifact_bit_set(artifact, big_enum, 0, low, high, false, description, scratch)
	testing.expect_value(t, mixed_error, Error.Invalid_Value)
	_, small_error := artifact_bit_set(artifact, 0, narrow_int, low, high, false, description, scratch)
	testing.expect_value(t, small_error, Error.Too_Small)
	covered, covered_error := artifact_bit_set(artifact, 0, words, low, high, false, description, scratch)
	testing.expect_value(t, covered_error, Error.None)
	testing.expect(t, covered != 0, "a covering underlying must record")
	_, string_error := artifact_bit_set(artifact, 0, float, low, high, false, description, scratch)
	testing.expect_value(t, string_error, Error.Invalid_Type)
	huge_low, _ := artifact_constant_integer(artifact, 0, "0")
	huge_high, _ := artifact_constant_integer(artifact, 0, "200")
	_, huge_error := artifact_bit_set(artifact, 0, 0, huge_low, huge_high, false, description, scratch)
	testing.expect_value(t, huge_error, Error.Too_Small)
	_, inverted_error := artifact_bit_set(artifact, 0, 0, high, low, false, description, scratch)
	testing.expect_value(t, inverted_error, Error.Invalid_Value)
}

@(test)
union_variants_reject_duplicates :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	first, _ := artifact_struct(artifact, fields)
	second, _ := artifact_struct(artifact, fields)
	small, _ := artifact_integer(artifact, false, 8)
	tagged, _ := artifact_union(artifact, fields)
	if fields == 0 || first == 0 || second == 0 || small == 0 || tagged == 0 {
		return
	}
	diagnostics: aggregate_case
	variants := [?]Union_Variant{
		{type = small, span = {}},
		{type = first, span = {}},
		{type = second, span = {}},
		{type = small, span = {}},
	}
	found, check_error := check_union_variants(artifact, tagged, variants[:], diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM005")
	testing.expect(t, diagnostics.messages[0].labels != nil, "duplicates carry the previous variant as a label")
}

@(test)
union_shared_nil_rejects_non_pointers :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	small, _ := artifact_integer(artifact, false, 8)
	tagged, _ := artifact_union(artifact, fields)
	if fields == 0 || small == 0 || tagged == 0 {
		return
	}
	pointer, _ := artifact_pointer(artifact, small)
	diagnostics: aggregate_case
	policy_found, policy_error := attach_aggregate_policy(artifact, tagged, Aggregate_Tags{shared_nil = true}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, policy_error, Error.None)
	testing.expect_value(t, policy_found, 0)
	plain_variants := [?]Union_Variant{{type = small, span = {}}}
	variant_diagnostics: aggregate_case
	variant_found, variant_error := check_union_variants(artifact, tagged, plain_variants[:], variant_diagnostics.messages[:], variant_diagnostics.labels[:], variant_diagnostics.text[:])
	testing.expect_value(t, variant_error, Error.None)
	testing.expect_value(t, variant_found, 1)
	testing.expect_value(t, variant_diagnostics.messages[0].code, "SEM006")
	pointer_variants := [?]Union_Variant{{type = pointer, span = {}}}
	pointer_diagnostics: aggregate_case
	pointer_found, pointer_error := check_union_variants(artifact, tagged, pointer_variants[:], pointer_diagnostics.messages[:], pointer_diagnostics.labels[:], pointer_diagnostics.text[:])
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(private="package")
attach_policy_case :: proc(t: ^testing.T, artifact: Artifact, owner: Type_ID, tags: Aggregate_Tags) -> aggregate_case {
	diagnostics: aggregate_case
	found, error := attach_aggregate_policy(artifact, owner, tags, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, 1)
	return diagnostics
}

@(test)
aggregate_policies_validate_tag_combinations :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	tagged, _ := artifact_union(artifact, fields)
	if fields == 0 || tagged == 0 {
		return
	}
	raw := attach_policy_case(t, artifact, tagged, Aggregate_Tags{raw_union = true})
	testing.expect_value(t, raw.messages[0].code, "SEM007")
	packed := attach_policy_case(t, artifact, tagged, Aggregate_Tags{packed = true, align = 8, has_align = true})
	testing.expect_value(t, packed.messages[0].code, "SEM007")
	testing.expect_value(t, packed.messages[0].message, "'#align' cannot be applied with '#packed'.")
	odd := attach_policy_case(t, artifact, tagged, Aggregate_Tags{align = 3, has_align = true})
	testing.expect_value(t, odd.messages[0].code, "SEM007")
	testing.expect_value(t, odd.messages[0].message, "'#align' must be a power of 2, got 3.")
	inverted := attach_policy_case(t, artifact, tagged, Aggregate_Tags{min_field_align = 8, has_min = true, max_field_align = 2, has_max = true})
	testing.expect_value(t, inverted.messages[0].code, "SEM007")
	nil_struct, _ := artifact_struct(artifact, fields)
	plain := attach_policy_case(t, artifact, nil_struct, Aggregate_Tags{no_nil = true})
	testing.expect_value(t, plain.messages[0].code, "SEM007")
	diagnostics: aggregate_case
	_, duplicate_error := attach_aggregate_policy(artifact, tagged, Aggregate_Tags{}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, duplicate_error, Error.None)
	second: aggregate_case
	_, attached_twice := attach_aggregate_policy(artifact, tagged, Aggregate_Tags{}, {}, second.messages[:], second.labels[:], second.text[:])
	testing.expect_value(t, attached_twice, Error.Invalid_Value)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
array_counts_split_negative_and_shape_errors :: proc(t: ^testing.T) {
	scratch := context.allocator
	diagnostics: aggregate_case
	count, found, count_error := check_array_count("4", {}, scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, u64(4))
	testing.expect_value(t, found, 0)
	negative: aggregate_case
	_, negative_found, negative_error := check_array_count("-4", {}, scratch, negative.messages[:], negative.labels[:], negative.text[:])
	testing.expect_value(t, negative_error, Error.Negative_Count)
	testing.expect_value(t, negative_found, 1)
	testing.expect_value(t, negative.messages[0].code, "SEM008")
	testing.expect_value(t, negative.messages[0].message, "Invalid negative array count, -4.")
	shapeless: aggregate_case
	_, _, shape_error := check_array_count("3/2", {}, scratch, shapeless.messages[:], shapeless.labels[:], shapeless.text[:])
	testing.expect_value(t, shape_error, Error.Invalid_Value)
	large: aggregate_case
	_, _, large_error := check_array_count("18446744073709551616", {}, scratch, large.messages[:], large.labels[:], large.text[:])
	testing.expect_value(t, large_error, Error.Overflow)
}

@(test)
matrix_counts_check_shape_range_and_size :: proc(t: ^testing.T) {
	scratch := context.allocator
	diagnostics: aggregate_case
	count, found, count_error := check_matrix_count("4", {}, true, "", scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, u64(4))
	testing.expect_value(t, found, 0)
	tailed: aggregate_case
	_, tailed_found, tailed_error := check_matrix_count("", {}, true, "n", scratch, tailed.messages[:], tailed.labels[:], tailed.text[:])
	testing.expect_value(t, tailed_error, Error.Invalid_Value)
	testing.expect_value(t, tailed_found, 1)
	testing.expect_value(t, tailed.messages[0].code, "SEM035")
	testing.expect_value(t, tailed.messages[0].message, "Array count must be a constant integer, got n")
	plain: aggregate_case
	_, plain_found, plain_error := check_matrix_count("5/2", {}, true, "", scratch, plain.messages[:], plain.labels[:], plain.text[:])
	testing.expect_value(t, plain_error, Error.Invalid_Value)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, plain.messages[0].message, "Array count must be a constant integer")
	negative: aggregate_case
	_, negative_found, negative_error := check_matrix_count("-4", {}, true, "", scratch, negative.messages[:], negative.labels[:], negative.text[:])
	testing.expect_value(t, negative_error, Error.Negative_Count)
	testing.expect_value(t, negative_found, 1)
	testing.expect_value(t, negative.messages[0].message, "Invalid negative array count, -4")
	large: aggregate_case
	_, _, large_error := check_matrix_count("268435456", {}, true, "", scratch, large.messages[:], large.labels[:], large.text[:])
	testing.expect_value(t, large_error, Error.Overflow)
	testing.expect_value(t, large.messages[0].message, "Array count too large, 268435456")
	bound: aggregate_case
	_, _, bound_error := check_matrix_count("268435455", {}, true, "", scratch, bound.messages[:], bound.labels[:], bound.text[:])
	testing.expect_value(t, bound_error, Error.None)
	zeroed: aggregate_case
	_, _, zero_error := check_matrix_count("0", {}, false, "", scratch, zeroed.messages[:], zeroed.labels[:], zeroed.text[:])
	testing.expect_value(t, zero_error, Error.Invalid_Value)
	testing.expect_value(t, zeroed.messages[0].message, "Invalid matrix column count, expected 1+ columns, got 0")
	rowed: aggregate_case
	_, _, row_error := check_matrix_count("0", {}, true, "", scratch, rowed.messages[:], rowed.labels[:], rowed.text[:])
	testing.expect_value(t, row_error, Error.Invalid_Value)
	testing.expect_value(t, rowed.messages[0].message, "Invalid matrix row count, expected 1+ rows, got 0")
	capped: aggregate_case
	_, cap_error := check_matrix_cap("10", "20", 10, 20, {}, scratch, capped.messages[:], capped.labels[:], capped.text[:])
	testing.expect_value(t, cap_error, Error.None)
	testing.expect_value(t, capped.messages[0].code, "SEM035")
	testing.expect_value(t, capped.messages[0].message, "Matrix types are limited to a maximum of 64 elements, got 10 by 20 (200 elements)")
}

@(test)
matrix_elements_accept_integers_and_floats :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	integer, _ := artifact_integer(artifact, true, 32)
	float, _ := artifact_float(artifact, 64)
	aliased, _ := artifact_alias(artifact, integer)
	pointed, _ := artifact_pointer(artifact, integer)
	if boolean == 0 || integer == 0 || float == 0 || aliased == 0 || pointed == 0 {
		return
	}
	clean: aggregate_case
	clean_found, clean_error := check_matrix_element(artifact, float, "f64", {}, clean.messages[:], clean.labels[:], clean.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	through: aggregate_case
	_, through_error := check_matrix_element(artifact, aliased, "int", {}, through.messages[:], through.labels[:], through.text[:])
	testing.expect_value(t, through_error, Error.None)
	rejected: aggregate_case
	_, reject_error := check_matrix_element(artifact, boolean, "bool", {}, rejected.messages[:], rejected.labels[:], rejected.text[:])
	testing.expect_value(t, reject_error, Error.Invalid_Value)
	testing.expect_value(t, rejected.messages[0].code, "SEM035")
	testing.expect_value(t, rejected.messages[0].message, "Matrix elements types are limited to integers, floats, and complex, got bool")
	structured: aggregate_case
	_, structured_error := check_matrix_element(artifact, pointed, "^int", {}, structured.messages[:], structured.labels[:], structured.text[:])
	testing.expect_value(t, structured_error, Error.Invalid_Value)
	testing.expect_value(t, structured.messages[0].message, "Matrix elements types are limited to integers, floats, and complex, got ^int")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(private="package")
aggregate_struct_fixture :: proc(artifact: Artifact, byte_type, word_type, quad_type: Type_ID) -> (Type_ID, Scope_ID, Symbol_ID, Symbol_ID, Symbol_ID) {
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	node, _ := artifact_struct(artifact, fields)
	a, _ := artifact_symbol(artifact, "a", fields, .Variable, byte_type, false, {})
	b, _ := artifact_symbol(artifact, "b", fields, .Variable, word_type, false, {})
	c, _ := artifact_symbol(artifact, "c", fields, .Variable, quad_type, false, {})
	if fields == 0 || node == 0 || a == 0 || b == 0 || c == 0 {
		return 0, 0, 0, 0, 0
	}
	return node, fields, a, b, c
}

@(test)
struct_field_location_follows_using :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	byte_type, _ := artifact_integer(artifact, false, 8)
	word_type, _ := artifact_integer(artifact, false, 32)
	inner, inner_fields, _, _, _ := aggregate_struct_fixture(artifact, byte_type, word_type, byte_type)
	if inner == 0 || inner_fields == 0 {
		return
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	outer_fields, _ := artifact_scope(artifact, root, .Block)
	outer, _ := artifact_struct(artifact, outer_fields)
	carrier, _ := artifact_symbol(artifact, "i", outer_fields, .Variable, inner, false, {})
	direct, _ := artifact_symbol(artifact, "w", outer_fields, .Variable, byte_type, false, {})
	pointed, _ := artifact_pointer(artifact, inner)
	plain_fields, _ := artifact_scope(artifact, root, .Block)
	plain_outer, _ := artifact_struct(artifact, plain_fields)
	ptr_carrier, _ := artifact_symbol(artifact, "p", plain_fields, .Variable, pointed, false, {})
	distinct_inner, _ := artifact_distinct(artifact, inner)
	if outer == 0 || carrier == 0 || direct == 0 || pointed == 0 || plain_outer == 0 || ptr_carrier == 0 || distinct_inner == 0 {
		return
	}
	using_error := artifact_using(artifact, outer_fields, inner_fields, carrier, {})
	testing.expect_value(t, using_error, Error.None)
	ptr_using_error := artifact_using(artifact, plain_fields, inner_fields, ptr_carrier, {})
	testing.expect_value(t, ptr_using_error, Error.None)
	description := test_description()
	// Direct members answer their layout offset; promoted fields
	// add the carrier offset, and distinct bindings unwrap
	// transparently. Pointer carriers embed instead of
	// offsetting, and unknown names stay missing.
	plain, plain_error := struct_field_location(artifact, inner, "b", description)
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain.found, true)
	testing.expect_value(t, plain.embedded, false)
	testing.expect_value(t, plain.offset, u64(4))
	promoted, promoted_error := struct_field_location(artifact, outer, "b", description)
	testing.expect_value(t, promoted_error, Error.None)
	testing.expect_value(t, promoted.found, true)
	testing.expect_value(t, promoted.embedded, false)
	testing.expect_value(t, promoted.offset, u64(4))
	held, held_error := struct_field_location(artifact, outer, "i", description)
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, held.found, true)
	testing.expect_value(t, held.offset, u64(0))
	wrapped, wrapped_error := struct_field_location(artifact, distinct_inner, "b", description)
	testing.expect_value(t, wrapped_error, Error.None)
	testing.expect_value(t, wrapped.found, true)
	testing.expect_value(t, wrapped.offset, u64(4))
	through, through_error := struct_field_location(artifact, plain_outer, "b", description)
	testing.expect_value(t, through_error, Error.None)
	testing.expect_value(t, through.found, true)
	testing.expect_value(t, through.embedded, true)
	missing, missing_error := struct_field_location(artifact, outer, "zzz", description)
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing.found, false)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
struct_layout_matches_reference_probes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	byte_type, _ := artifact_integer(artifact, false, 8)
	word_type, _ := artifact_integer(artifact, false, 32)
	node, _, a, b, c := aggregate_struct_fixture(artifact, byte_type, word_type, byte_type)
	if node == 0 {
		return
	}
	description := test_description()
	size, align, extent_error := type_extent(artifact, node, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, align, u64(4))
	offset_a, _ := field_offset(artifact, node, a, description)
	testing.expect_value(t, offset_a, u64(0))
	offset_b, _ := field_offset(artifact, node, b, description)
	testing.expect_value(t, offset_b, u64(4))
	offset_c, _ := field_offset(artifact, node, c, description)
	testing.expect_value(t, offset_c, u64(8))
	packed, _, _, _, _ := aggregate_struct_fixture(artifact, byte_type, word_type, byte_type)
	diagnostics: aggregate_case
	_, policy_error := attach_aggregate_policy(artifact, packed, Aggregate_Tags{packed = true}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, policy_error, Error.None)
	packed_size, packed_align, _ := type_extent(artifact, packed, description)
	testing.expect_value(t, packed_size, u64(6))
	testing.expect_value(t, packed_align, u64(1))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
union_layout_matches_reference_probes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	word_type, _ := artifact_integer(artifact, false, 32)
	double_type, _ := artifact_float(artifact, 64)
	if fields == 0 || word_type == 0 || double_type == 0 {
		return
	}
	tagged, _ := artifact_union(artifact, fields)
	diagnostics: aggregate_case
	variants := [?]Union_Variant{{type = word_type, span = {}}, {type = double_type, span = {}}}
	_, variant_error := check_union_variants(artifact, tagged, variants[:], diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, variant_error, Error.None)
	description := test_description()
	size, align, extent_error := type_extent(artifact, tagged, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, align, u64(8))
	tag_at, tag_width_bytes, tag_error := union_tag(artifact, tagged, description)
	testing.expect_value(t, tag_error, Error.None)
	testing.expect_value(t, tag_at, u64(8))
	testing.expect_value(t, tag_width_bytes, u64(1))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
matrix_extents_multiply_rows_columns_element :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	float, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, float, 2, 3)
	if made == 0 {
		return
	}
	description := test_description()
	size, align, extent_error := type_extent(artifact, made, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(24))
	testing.expect_value(t, align, u64(4))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
layout_uses_injected_basic_type_extents :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	word, _ := artifact_uintptr(artifact)
	fixed, _ := artifact_integer(artifact, true, 32)
	description := target.windows_amd64()
	description.layout.int_size = 4
	description.layout.basic.machine_int = {4, 4}
	description.layout.basic.integer_32 = {4, 2}
	int_info, _ := type_info(artifact, integer)
	word_info, _ := type_info(artifact, word)
	int_width, int_error := integer_width(int_info, description)
	word_width, word_error := integer_width(word_info, description)
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, int_width, u16(32))
	testing.expect_value(t, word_width, u16(64))
	size, alignment, error := type_extent(artifact, integer, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, alignment, u64(4))
	size, alignment, error = type_extent(artifact, word, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	size, alignment, error = type_extent(artifact, fixed, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, alignment, u64(2))
}

@(test)
layout_consumes_explicit_tables :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	untyped, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, untyped)
	if untyped == 0 || pointer == 0 {
		return
	}
	small := target.windows_amd64()
	small.pointer_bits = 32
	small.layout.pointer_size = 4
	small.layout.int_size = 4
	small.layout.basic.pointer = {4, 4}
	small.layout.basic.machine_int = {4, 4}
	size, align, extent_error := type_extent(artifact, untyped, small)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, align, u64(4))
	pointer_size, _, _ := type_extent(artifact, pointer, small)
	testing.expect_value(t, pointer_size, u64(4))
	small.layout.basic.machine_int = {}
	_, _, missing_error := type_extent(artifact, untyped, small)
	testing.expect_value(t, missing_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
layout_composites_use_target_int_and_pointer_metrics :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	slice, _ := artifact_slice(artifact, integer)
	mapping, _ := artifact_map(artifact, integer, integer)
	dynamic_array, _ := retained_dynamic_array(artifact, integer)
	description := target.windows_amd64()
	description.layout.int_size = 4
	size, align, error := type_extent(artifact, slice, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, align, u64(4))
	size, align, error = type_extent(artifact, mapping, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(32))
	testing.expect_value(t, align, u64(8))
	size, align, error = type_extent(artifact, dynamic_array, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(28))
	testing.expect_value(t, align, u64(4))
	size, error = transmute_size(artifact, mapping, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(32))
	size, error = transmute_size(artifact, slice, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(8))
	description = target.windows_amd64()
	scope, _ := artifact_scope(artifact, 0, .Block)
	record, _ := artifact_struct(artifact, scope)
	byte_type, _ := artifact_integer(artifact, false, 8)
	_, _ = artifact_symbol(artifact, "head", scope, .Variable, byte_type, false, {})
	map_field, _ := artifact_symbol(artifact, "table", scope, .Variable, mapping, false, {})
	slice_field, _ := artifact_symbol(artifact, "tail", scope, .Variable, slice, false, {})
	size, align, error = type_extent(artifact, record, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(56))
	testing.expect_value(t, align, u64(8))
	offset, offset_error := field_offset(artifact, record, map_field, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(8))
	offset, offset_error = field_offset(artifact, record, slice_field, description)
	testing.expect_value(t, offset_error, Error.None)
	testing.expect_value(t, offset, u64(40))
	basic_kinds := [?]Type_Kind{.String, .Any, .CString, .Typeid}
	for basic_kind in basic_kinds {
		id, _ := artifact_type(artifact, basic_kind)
		expected := target.basic_layout(description, retained_legacy_basic(Type_Info{kind = basic_kind}))
		size, align, error = type_extent(artifact, id, description)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, size, u64(expected.size))
		testing.expect_value(t, align, u64(expected.align))
	}
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	procedure, _ := artifact_proc(artifact, params, results, "")
	size, align, error = type_extent(artifact, procedure, description)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, size, u64(description.layout.basic.pointer.size))
	testing.expect_value(t, align, u64(description.layout.basic.pointer.align))
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	description.layout.pointer_size = 0
	_, _, error = type_extent(artifact, dynamic_array, description)
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(private="package")
composite_struct_fixture :: proc(t: ^testing.T, artifact: Artifact) -> Type_ID {
	byte_type, _ := artifact_integer(artifact, true, 0)
	if byte_type == 0 {
		return 0
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	node, _ := artifact_struct(artifact, fields)
	x, _ := artifact_symbol(artifact, "x", fields, .Variable, byte_type, false, {})
	y, _ := artifact_symbol(artifact, "y", fields, .Variable, byte_type, false, {})
	if fields == 0 || node == 0 || x == 0 || y == 0 {
		return 0
	}
	return node
}

@(test)
composites_answer_ordered_fields :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node := composite_struct_fixture(t, artifact)
	if node == 0 {
		return
	}
	entries: [4]Composite_Field
	count, is_struct, fields_error := composite_fields(artifact, node, entries[:])
	testing.expect_value(t, fields_error, Error.None)
	testing.expect_value(t, is_struct, true)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, entries[0].name, "x")
	testing.expect_value(t, entries[1].name, "y")
	int_type, _ := artifact_integer(artifact, true, 0)
	plain_count, plain_struct, plain_error := composite_fields(artifact, int_type, entries[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_struct, false)
	testing.expect_value(t, plain_count, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_check_entry_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node := composite_struct_fixture(t, artifact)
	if node == 0 {
		return
	}
	entries: [4]Composite_Field
	count, _, _ := composite_fields(artifact, node, entries[:])
	diagnostics: aggregate_case
	field, found, field_error := check_composite_field(artifact, entries[:count], "x", {}, false, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, field != 0, true)
	missing_diagnostics: aggregate_case
	missing, missing_found, missing_error := check_composite_field(artifact, entries[:count], "z", {}, false, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 1)
	testing.expect_value(t, missing, Type_ID(0))
	testing.expect_value(t, missing_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, missing_diagnostics.messages[0].message, "Unknown field 'z' in structure literal")
	repeat_diagnostics: aggregate_case
	repeat, repeat_found, repeat_error := check_composite_field(artifact, entries[:count], "x", {}, true, repeat_diagnostics.messages[:], repeat_diagnostics.labels[:], repeat_diagnostics.text[:])
	testing.expect_value(t, repeat_error, Error.None)
	testing.expect_value(t, repeat_found, 1)
	testing.expect_value(t, repeat != 0, true)
	testing.expect_value(t, repeat_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, repeat_diagnostics.messages[0].message, "Duplicate field 'x' in structure literal")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_convert_entry_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node := composite_struct_fixture(t, artifact)
	int_type, _ := artifact_integer(artifact, true, 0)
	if node == 0 || int_type == 0 {
		return
	}
	entries: [4]Composite_Field
	field_count, _, fields_error := composite_fields(artifact, node, entries[:])
	testing.expect_value(t, fields_error, Error.None)
	testing.expect_value(t, field_count, 2)
	diagnostics: aggregate_case
	clean_found, clean_error := check_composite_value(artifact, entries[0].field, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, "1", "1", "", " in a structure literal", test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	convert_diagnostics: aggregate_case
	convert_found, convert_error := check_composite_value(artifact, entries[0].field, Operand{constant = operator_string_const(t, artifact, 0, "s")}, {}, "\"s\"", "\"s\"", "", " in a structure literal", test_description(), scratch, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_found, 1)
	testing.expect_value(t, convert_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, convert_diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	typed_diagnostics: aggregate_case
	string_type := operator_string(t, artifact)
	typed_found, typed_error := check_composite_value(artifact, entries[0].field, Operand{type = string_type}, {}, "s", "s", "", " in a structure literal", test_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value 's' of type 'string' to 'int' in a structure literal")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_check_mixture_and_arity :: proc(t: ^testing.T) {
	mix_diagnostics: aggregate_case
	mix_found, mix_error := check_composite_mixture({}, mix_diagnostics.messages[:], mix_diagnostics.labels[:], mix_diagnostics.text[:])
	testing.expect_value(t, mix_error, Error.None)
	testing.expect_value(t, mix_found, 1)
	testing.expect_value(t, mix_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, mix_diagnostics.messages[0].message, "Mixture of 'field = value' and value elements in a literal is not allowed")
	after_diagnostics: aggregate_case
	after_found, after_error := check_composite_after({}, after_diagnostics.messages[:], after_diagnostics.labels[:], after_diagnostics.text[:])
	testing.expect_value(t, after_error, Error.None)
	testing.expect_value(t, after_found, 1)
	testing.expect_value(t, after_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, after_diagnostics.messages[0].message, "Value elements cannot be used after a 'field = value'")
	few_diagnostics: aggregate_case
	few_found, few_error := check_composite_arity(2, 1, {}, few_diagnostics.messages[:], few_diagnostics.labels[:], few_diagnostics.text[:])
	testing.expect_value(t, few_error, Error.None)
	testing.expect_value(t, few_found, 1)
	testing.expect_value(t, few_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, few_diagnostics.messages[0].message, "Too few values in structure literal, expected 2, got 1")
	many_diagnostics: aggregate_case
	many_found, many_error := check_composite_arity(2, 3, {}, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, many_diagnostics.messages[0].message, "Too many values in structure literal, expected 2, got 3")
	even_diagnostics: aggregate_case
	even_found, even_error := check_composite_arity(2, 2, {}, even_diagnostics.messages[:], even_diagnostics.labels[:], even_diagnostics.text[:])
	testing.expect_value(t, even_error, Error.None)
	testing.expect_value(t, even_found, 0)
}

@(test)
composites_check_array_and_map_shapes :: proc(t: ^testing.T) {
	few_diagnostics: aggregate_case
	few_found, few_error := check_array_few(3, 2, {}, few_diagnostics.messages[:], few_diagnostics.labels[:], few_diagnostics.text[:])
	testing.expect_value(t, few_error, Error.None)
	testing.expect_value(t, few_found, 1)
	testing.expect_value(t, few_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, few_diagnostics.messages[0].message, "Expected 3 values for this array literal, got 2")
	full_diagnostics: aggregate_case
	full_found, full_error := check_array_few(3, 3, {}, full_diagnostics.messages[:], full_diagnostics.labels[:], full_diagnostics.text[:])
	testing.expect_value(t, full_error, Error.None)
	testing.expect_value(t, full_found, 0)
	extra_diagnostics: aggregate_case
	extra_found, extra_error := check_array_extra(3, 3, {}, extra_diagnostics.messages[:], extra_diagnostics.labels[:], extra_diagnostics.text[:])
	testing.expect_value(t, extra_error, Error.None)
	testing.expect_value(t, extra_found, 1)
	testing.expect_value(t, extra_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, extra_diagnostics.messages[0].message, "Index 3 is out of bounds (>= 3) for array literal")
	designator_diagnostics: aggregate_case
	designator_found, designator_error := check_array_designator(false, 5, 3, {}, designator_diagnostics.messages[:], designator_diagnostics.labels[:], designator_diagnostics.text[:])
	testing.expect_value(t, designator_error, Error.None)
	testing.expect_value(t, designator_found, 1)
	testing.expect_value(t, designator_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, designator_diagnostics.messages[0].message, "Index 5 is out of bounds (0..<3) for array literal")
	signed_diagnostics: aggregate_case
	signed_found, signed_error := check_array_designator(true, 1, 3, {}, signed_diagnostics.messages[:], signed_diagnostics.labels[:], signed_diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, signed_found, 1)
	testing.expect_value(t, signed_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, signed_diagnostics.messages[0].message, "Index -1 is out of bounds (0..<3) for array literal")
	field_diagnostics: aggregate_case
	field_found, field_error := check_array_field({}, field_diagnostics.messages[:], field_diagnostics.labels[:], field_diagnostics.text[:])
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, field_found, 1)
	testing.expect_value(t, field_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, field_diagnostics.messages[0].message, "Expected a constant integer as an array field")
	duplicate_diagnostics: aggregate_case
	duplicate_found, duplicate_error := check_array_duplicate(1, "array", {}, duplicate_diagnostics.messages[:], duplicate_diagnostics.labels[:], duplicate_diagnostics.text[:])
	testing.expect_value(t, duplicate_error, Error.None)
	testing.expect_value(t, duplicate_found, 1)
	testing.expect_value(t, duplicate_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, duplicate_diagnostics.messages[0].message, "Duplicate field index 1 for array literal")
	positional_diagnostics: aggregate_case
	positional_found, positional_error := check_map_positional({}, positional_diagnostics.messages[:], positional_diagnostics.labels[:], positional_diagnostics.text[:])
	testing.expect_value(t, positional_error, Error.None)
	testing.expect_value(t, positional_found, 1)
	testing.expect_value(t, positional_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, positional_diagnostics.messages[0].message, "Only 'field = value' elements are allowed in a map literal")
}

@(test)
enum_successor_text_steps_small_decimals :: proc(t: ^testing.T) {
	scratch := context.allocator
	// Tabs separate input from expected text; an empty expected
	// text means the big-arithmetic fallback must answer.
	cases := [?]string{
		"0\t1", "7\t8", "99\t100", "-3\t-2", "-1\t0",
		"-0\t1", "007\t8", "9223372036854775806\t9223372036854775807",
		"9223372036854775807\t", "9223372036854775808\t",
		"-9223372036854775808\t-9223372036854775807",
		"-9223372036854775809\t", "\t", "abc\t", "1/2\t", "0x10\t",
	}
	for entry in cases {
		tab := 0
		for tab < len(entry) && entry[tab] != '\t' {
			tab += 1
		}
		if !testing.expect(t, tab < len(entry), "case must carry a tab") {
			continue
		}
		previous := entry[:tab]
		want := entry[tab + 1:]
		owned, ok := enum_successor_text(previous, scratch)
		if len(want) == 0 {
			testing.expect(t, !ok, "out-of-range text must take the fallback")
			continue
		}
		if !testing.expect(t, ok, "small decimal must step textually") {
			continue
		}
		testing.expect_value(t, string(owned), want)
		delete(owned, scratch)
	}
}

@(test)
enum_value_fits_text_matches_widths :: proc(t: ^testing.T) {
	// Input, signed, bits, and whether the value fits; widths
	// past 64 bits and non-decimals stay unknown to the caller.
	fits_cases := [?][2]string{
		{"255", "true"}, {"0", "true"}, {"256", "false"}, {"-1", "false"},
	}
	for entry in fits_cases {
		fits, known := enum_value_fits_text(entry[0], false, 8, 64)
		testing.expect(t, known, "u8 decimals must decide without big arithmetic")
		testing.expect_value(t, fits, entry[1] == "true")
	}
	signed_cases := [?][2]string{
		{"127", "true"}, {"-128", "true"}, {"0", "true"},
		{"128", "false"}, {"-129", "false"},
	}
	for entry in signed_cases {
		fits, known := enum_value_fits_text(entry[0], true, 8, 64)
		testing.expect(t, known, "i8 decimals must decide without big arithmetic")
		testing.expect_value(t, fits, entry[1] == "true")
	}
	pointer_fits, pointer_known := enum_value_fits_text("0", true, 0, 64)
	testing.expect(t, pointer_known, "zero width resolves through the pointer width")
	testing.expect_value(t, pointer_fits, true)
	big_fits, big_known := enum_value_fits_text("9223372036854775808", true, 64, 64)
	testing.expect(t, !big_known, "magnitudes past i64 keep the big path")
	testing.expect_value(t, big_fits, false)
	_, odd_known := enum_value_fits_text("1/2", true, 64, 64)
	testing.expect(t, !odd_known, "non-decimals keep the big path")
	_, no_width_known := enum_value_fits_text("1", true, 0, 0)
	testing.expect(t, !no_width_known, "unknown widths keep the big path")
}

@(test)
enum_suggest_notes_lists_members_in_order :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, fields, base)
	if fields == 0 || base == 0 || enumeration == 0 {
		return
	}
	entries := [?]Enum_Entry{
		{name = "A", span = {}},
		{name = "B", span = {}},
		{name = "C", span = {}},
		{name = "D", span = {}},
	}
	diagnostics: aggregate_case
	found, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	state := name_check_state{messages = diagnostics.messages[:], labels = diagnostics.labels[:], text = diagnostics.text[:]}
	notes, notes_ok := compose_enum_suggest_notes(&state, artifact, enumeration, true, scratch)
	testing.expect(t, notes_ok, "recorded members must suggest")
	want := [?]string{
		"\tSuggestion: Did you mean?",
		"\t\t.A", "\t\t.B", "\t\t.C", "\t\t.D",
	}
	testing.expect_value(t, len(notes), len(want))
	for note, i in notes {
		if i < len(want) {
			testing.expect_value(t, note, want[i])
		}
	}
	quiet, quiet_ok := compose_enum_suggest_notes(&state, artifact, enumeration, false, scratch)
	testing.expect(t, quiet_ok, "other sources keep the head-only shape")
	testing.expect_value(t, len(quiet), 0)
	int_type, _ := artifact_integer(artifact, true, 32)
	plain, plain_ok := compose_enum_suggest_notes(&state, artifact, int_type, true, scratch)
	testing.expect(t, plain_ok, "non-enum goals keep the head-only shape")
	testing.expect_value(t, len(plain), 0)
}

@(test)
enum_suggest_notes_caps_long_lists :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, fields, base)
	if fields == 0 || base == 0 || enumeration == 0 {
		return
	}
	names: [12][8]u8
	entries: [12]Enum_Entry
	for i in 0..<12 {
		digits: [8]u8
		width := render_u64(u64(i), digits[:])
		names[i][0] = 'M'
		copy(names[i][1:], width)
		entries[i] = Enum_Entry{name = string(names[i][:len(width) + 1])}
	}
	diagnostics: aggregate_case
	found, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	state := name_check_state{messages = diagnostics.messages[:], labels = diagnostics.labels[:], text = diagnostics.text[:]}
	notes, notes_ok := compose_enum_suggest_notes(&state, artifact, enumeration, true, scratch)
	testing.expect(t, notes_ok, "long lists must cap with a tail")
	testing.expect_value(t, len(notes), 12)
	if len(notes) == 12 {
		testing.expect_value(t, notes[0], "\tSuggestion: Did you mean?")
		testing.expect_value(t, notes[10], "\t\t.M9")
		testing.expect_value(t, notes[11], "\t\t... and 2 more ...")
	}
}

@(test)
enum_values_sequence_scales_on_small_scratch :: proc(t: ^testing.T) {
	// Forty implicit members on a 4KB arena: big-arithmetic
	// stepping and fitting burn kilobytes per member and exhaust
	// this budget, while the textual paths cost bytes each.
	arena_bytes: [4096]u8
	arena: mem.Arena
	mem.arena_init(&arena, arena_bytes[:])
	scratch := mem.arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, fields, base)
	if fields == 0 || base == 0 || enumeration == 0 {
		return
	}
	names: [40][8]u8
	entries: [40]Enum_Entry
	for i in 0..<40 {
		digits: [8]u8
		width := render_u64(u64(i), digits[:])
		names[i][0] = 'M'
		copy(names[i][1:], width)
		entries[i] = Enum_Entry{name = string(names[i][:len(width) + 1])}
	}
	diagnostics: aggregate_case
	found, check_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	data, _ := artifact_data(artifact)
	if !testing.expect(t, data != nil, "artifact data must be readable") {
		return
	}
	testing.expect_value(t, len(data.enum_values), 40)
	for row, i in data.enum_values {
		constant := data.constants[int(row.value) - 1]
		got := string(data.pool[constant.text_off:constant.text_off + constant.text_len])
		digits: [8]u8
		testing.expect_value(t, got, render_u64(u64(i), digits[:]))
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}



@(test)
composites_reject_scalar_goals :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	enumeration := operator_enum(t, artifact, "0", "1")
	if int_type == 0 || boolean == 0 || enumeration == 0 {
		return
	}
	whole := source.Span{1, 5, 13}
	// Valued integer lists report the illegal shape naming the base.
	int_diagnostics: aggregate_case
	handled, int_found, int_error := check_composite_scalar(artifact, int_type, "int", whole, false, test_description(), context.allocator, int_diagnostics.messages[:], int_diagnostics.labels[:], int_diagnostics.text[:])
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, handled, true)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, int_diagnostics.messages[0].message, "Illegal compound literal, int cannot be used as a compound literal with fields")
	testing.expect_value(t, int_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, int_diagnostics.messages[0].primary.end, u64(13))
	// Valued boolean lists name their own base the same way.
	bool_diagnostics: aggregate_case
	bool_handled, bool_found, bool_error := check_composite_scalar(artifact, boolean, "bool", whole, false, test_description(), context.allocator, bool_diagnostics.messages[:], bool_diagnostics.labels[:], bool_diagnostics.text[:])
	testing.expect_value(t, bool_error, Error.None)
	testing.expect_value(t, bool_handled, true)
	testing.expect_value(t, bool_found, 1)
	testing.expect_value(t, bool_diagnostics.messages[0].message, "Illegal compound literal, bool cannot be used as a compound literal with fields")
	// Valued enumerations take the invalid shape naming the head spelling.
	enum_diagnostics: aggregate_case
	enum_handled, enum_found, enum_error := check_composite_scalar(artifact, enumeration, "E", whole, false, test_description(), context.allocator, enum_diagnostics.messages[:], enum_diagnostics.labels[:], enum_diagnostics.text[:])
	testing.expect_value(t, enum_error, Error.None)
	testing.expect_value(t, enum_handled, true)
	testing.expect_value(t, enum_found, 1)
	testing.expect_value(t, enum_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, enum_diagnostics.messages[0].message, "Invalid compound literal type 'E'")
	// Empty lists conclude cleanly with no diagnostics.
	empty_diagnostics: aggregate_case
	empty_handled, empty_found, empty_error := check_composite_scalar(artifact, int_type, "int", whole, true, test_description(), context.allocator, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_handled, true)
	testing.expect_value(t, empty_found, 0)
	// Valued pointer lists take the invalid shape naming the
	// rendered type.
	pointer, pointer_error := artifact_pointer(artifact, int_type)
	if !testing.expect_value(t, pointer_error, Error.None) || pointer == 0 {
		return
	}
	other_diagnostics: aggregate_case
	other_handled, other_found, other_error := check_composite_scalar(artifact, pointer, "P", whole, false, test_description(), context.allocator, other_diagnostics.messages[:], other_diagnostics.labels[:], other_diagnostics.text[:])
	testing.expect_value(t, other_error, Error.None)
	testing.expect_value(t, other_handled, true)
	testing.expect_value(t, other_found, 1)
	testing.expect_value(t, other_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, other_diagnostics.messages[0].message, "Invalid compound literal type '^int'")
	testing.expect_value(t, other_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, other_diagnostics.messages[0].primary.end, u64(13))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_invalid_head :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	span := source.Span{1, 37, 47}
	diagnostics: aggregate_case
	found, found_error := check_composite_invalid_head(span, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, diagnostics.messages[0].message, "Illegal compound literal, invalid type cannot be used as a compound literal with fields")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(37))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(47))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_any_arity :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	brace := source.Span{1, 40, 41}
	excess := source.Span{1, 42, 43}
	// Exact pairs conclude cleanly with no diagnostics.
	even_diagnostics: aggregate_case
	even_found, even_error := check_any_arity(2, brace, excess, even_diagnostics.messages[:], even_diagnostics.labels[:], even_diagnostics.text[:])
	testing.expect_value(t, even_error, Error.None)
	testing.expect_value(t, even_found, 0)
	// Empty lists conclude cleanly with no diagnostics.
	empty_diagnostics: aggregate_case
	empty_found, empty_error := check_any_arity(0, brace, excess, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_found, 0)
	// Short lists report the shortage at the brace point.
	few_diagnostics: aggregate_case
	few_found, few_error := check_any_arity(1, brace, excess, few_diagnostics.messages[:], few_diagnostics.labels[:], few_diagnostics.text[:])
	testing.expect_value(t, few_error, Error.None)
	testing.expect_value(t, few_found, 1)
	testing.expect_value(t, few_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, few_diagnostics.messages[0].message, "Too few values in 'any' literal, expected 2, got 1")
	testing.expect_value(t, few_diagnostics.messages[0].primary.start, u64(40))
	testing.expect_value(t, few_diagnostics.messages[0].primary.end, u64(40))
	// Long lists report at the first excess entry span.
	many_diagnostics: aggregate_case
	many_found, many_error := check_any_arity(3, brace, excess, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].message, "Too many values in 'any' literal, expected 2")
	testing.expect_value(t, many_diagnostics.messages[0].primary.start, u64(42))
	testing.expect_value(t, many_diagnostics.messages[0].primary.end, u64(43))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_any_slots :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type, _ := artifact_integer(artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	typeid_type, _ := artifact_type(artifact, .Typeid)
	one, _ := artifact_constant_integer(artifact, 0, "1")
	if int_type == 0 || pointer == 0 || typeid_type == 0 || one == 0 {
		return
	}
	span := source.Span{1, 42, 43}
	// Pointers fit the rawptr slot and typeids the typeid slot.
	clean_diagnostics: aggregate_case
	clean_found, clean_error := check_any_slot(artifact, 0, Operand{type = pointer}, span, "p", "", test_description(), context.allocator, clean_diagnostics.messages[:], clean_diagnostics.labels[:], clean_diagnostics.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	typed_diagnostics: aggregate_case
	typed_found, typed_error := check_any_slot(artifact, 1, Operand{type = typeid_type}, span, "v", "", test_description(), context.allocator, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	// Typed mismatches take the assign shape naming the goal.
	assign_diagnostics: aggregate_case
	assign_found, assign_error := check_any_slot(artifact, 0, Operand{type = int_type}, span, "v", "", test_description(), context.allocator, assign_diagnostics.messages[:], assign_diagnostics.labels[:], assign_diagnostics.text[:])
	testing.expect_value(t, assign_error, Error.None)
	testing.expect_value(t, assign_found, 1)
	testing.expect_value(t, assign_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, assign_diagnostics.messages[0].message, "Cannot assign value 'v' of type 'int' to 'rawptr' in an 'any' literal")
	// Untyped constants take the `got` convert shape.
	convert_diagnostics: aggregate_case
	convert_found, convert_error := check_any_slot(artifact, 0, Operand{constant = one}, span, "1", "1", test_description(), context.allocator, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_found, 1)
	testing.expect_value(t, convert_diagnostics.messages[0].message, "Cannot convert '1' to 'rawptr' from 'untyped integer', got 1")
	// Mixture, unknown, and duplicate names take the any-named shapes.
	mix_diagnostics: aggregate_case
	mix_found, mix_error := check_any_mixture(span, mix_diagnostics.messages[:], mix_diagnostics.labels[:], mix_diagnostics.text[:])
	testing.expect_value(t, mix_error, Error.None)
	testing.expect_value(t, mix_found, 1)
	testing.expect_value(t, mix_diagnostics.messages[0].message, "Mixture of 'field = value' and value elements in a 'any' literal is not allowed")
	unknown_diagnostics: aggregate_case
	unknown_found, unknown_error := check_any_field(span, "foo", false, unknown_diagnostics.messages[:], unknown_diagnostics.labels[:], unknown_diagnostics.text[:])
	testing.expect_value(t, unknown_error, Error.None)
	testing.expect_value(t, unknown_found, 1)
	testing.expect_value(t, unknown_diagnostics.messages[0].message, "Unknown field 'foo' in 'any' literal")
	duplicate_diagnostics: aggregate_case
	duplicate_found, duplicate_error := check_any_field(span, "data", true, duplicate_diagnostics.messages[:], duplicate_diagnostics.labels[:], duplicate_diagnostics.text[:])
	testing.expect_value(t, duplicate_error, Error.None)
	testing.expect_value(t, duplicate_found, 1)
	testing.expect_value(t, duplicate_diagnostics.messages[0].message, "Duplicate field 'data' in 'any' literal")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_reject_new_kind_goals :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	cstring_type, cstring_type_error := artifact_type(artifact, .CString)
	typeid_type, typeid_type_error := artifact_type(artifact, .Typeid)
	if !testing.expect_value(t, cstring_type_error, Error.None) || cstring_type == 0 {
		return
	}
	if !testing.expect_value(t, typeid_type_error, Error.None) || typeid_type == 0 {
		return
	}
	whole := source.Span{1, 5, 17}
	// Valued cstring lists report the illegal shape naming the base.
	cstring_diagnostics: aggregate_case
	cstring_handled, cstring_found, cstring_error := check_composite_scalar(artifact, cstring_type, "cstring", whole, false, test_description(), context.allocator, cstring_diagnostics.messages[:], cstring_diagnostics.labels[:], cstring_diagnostics.text[:])
	testing.expect_value(t, cstring_error, Error.None)
	testing.expect_value(t, cstring_handled, true)
	testing.expect_value(t, cstring_found, 1)
	testing.expect_value(t, cstring_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, cstring_diagnostics.messages[0].message, "Illegal compound literal, cstring cannot be used as a compound literal with fields")
	testing.expect_value(t, cstring_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, cstring_diagnostics.messages[0].primary.end, u64(17))
	// Valued typeid lists name their own base the same way.
	typeid_diagnostics: aggregate_case
	typeid_handled, typeid_found, typeid_error := check_composite_scalar(artifact, typeid_type, "T", whole, false, test_description(), context.allocator, typeid_diagnostics.messages[:], typeid_diagnostics.labels[:], typeid_diagnostics.text[:])
	testing.expect_value(t, typeid_error, Error.None)
	testing.expect_value(t, typeid_handled, true)
	testing.expect_value(t, typeid_found, 1)
	testing.expect_value(t, typeid_diagnostics.messages[0].message, "Illegal compound literal, typeid cannot be used as a compound literal with fields")
	// Empty lists conclude cleanly with no diagnostics.
	empty_diagnostics: aggregate_case
	empty_handled, empty_found, empty_error := check_composite_scalar(artifact, cstring_type, "cstring", whole, true, test_description(), context.allocator, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_handled, true)
	testing.expect_value(t, empty_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
bit_set_ranges_render_inclusive :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	low, _ := artifact_constant_integer(artifact, 0, "0")
	high, _ := artifact_constant_integer(artifact, 0, "3")
	made, made_error := artifact_bit_set(artifact, 0, 0, low, high, true, test_description(), scratch)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	rendered, rendered_ok := render_deref_type(artifact, made, test_description(), scratch)
	testing.expect_value(t, rendered_ok, true)
	testing.expect_value(t, rendered, "bit_set[0..=2]")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
bit_set_entries_check_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type, _ := artifact_integer(artifact, true, 0)
	low, _ := artifact_constant_integer(artifact, 0, "0")
	high, _ := artifact_constant_integer(artifact, 0, "3")
	made, made_error := artifact_bit_set(artifact, 0, 0, low, high, true, test_description(), scratch)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 || int_type == 0 {
		return
	}
	// Untyped values inside the range conclude cleanly.
	one_diagnostics: aggregate_case
	one := [?]Declare_Value{{value = Operand{constant = operator_const(t, artifact, 0, "1")}, spelling = "1", folded = "1"}}
	one_found, one_error := check_bit_set_value(artifact, made, int_type, "int", "1", "1", "", one[0].value, {}, test_description(), scratch, one_diagnostics.messages[:], one_diagnostics.labels[:], one_diagnostics.text[:])
	testing.expect_value(t, one_error, Error.None)
	testing.expect_value(t, one_found, 0)
	// Out-of-range constants report with the written spelling,
	// the folded value, and the inclusive display range.
	five_diagnostics: aggregate_case
	five := [?]Declare_Value{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "M", folded = "5"}}
	five_found, five_error := check_bit_set_value(artifact, made, int_type, "int", "M", "5", "", five[0].value, {}, test_description(), scratch, five_diagnostics.messages[:], five_diagnostics.labels[:], five_diagnostics.text[:])
	testing.expect_value(t, five_error, Error.None)
	testing.expect_value(t, five_found, 1)
	testing.expect_value(t, five_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, five_diagnostics.messages[0].message, "Bit field value out of bounds, M (5) not in the range 0 .. 2")
	// Typed mismatches take the bit-set literal shape.
	u8_type, _ := artifact_integer(artifact, false, 8)
	mismatch_diagnostics: aggregate_case
	mismatch_found, mismatch_error := check_bit_set_value(artifact, made, int_type, "int", "n", "n", "u8", Operand{type = u8_type}, {}, test_description(), scratch, mismatch_diagnostics.messages[:], mismatch_diagnostics.labels[:], mismatch_diagnostics.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Cannot assign value 'n' of type 'u8' to 'int' in a bit_set literal")
	// Keyed and range entries report at their own spans.
	keyed_diagnostics: aggregate_case
	keyed_found, keyed_error := check_bit_set_keyed({}, keyed_diagnostics.messages[:], keyed_diagnostics.labels[:], keyed_diagnostics.text[:])
	testing.expect_value(t, keyed_error, Error.None)
	testing.expect_value(t, keyed_found, 1)
	testing.expect_value(t, keyed_diagnostics.messages[0].message, "'field = value' in a bit_set literal is not allowed")
	range_diagnostics: aggregate_case
	range_found, range_error := check_bit_set_operator("..<", {}, range_diagnostics.messages[:], range_diagnostics.labels[:], range_diagnostics.text[:])
	testing.expect_value(t, range_error, Error.None)
	testing.expect_value(t, range_found, 1)
	testing.expect_value(t, range_diagnostics.messages[0].message, "Unknown operator '..<'")
	// Nil entries take the untyped conversion shape.
	nil_diagnostics: aggregate_case
	nil_found, nil_error := check_bit_set_nil("nil", "int", {}, nil_diagnostics.messages[:], nil_diagnostics.labels[:], nil_diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_found, 1)
	testing.expect_value(t, nil_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
