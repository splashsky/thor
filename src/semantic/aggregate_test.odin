package semantic

import "../diagnostic"
import "../target"
import "core:testing"

@(private="package")
aggregate_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [1024]u8,
}

@(private="package")
host64_extents :: proc() -> Primitive_Extents {
	return Primitive_Extents{
		boolean       = {1, 1},
		int_8         = {1, 1},
		int_16        = {2, 2},
		int_32        = {4, 4},
		int_64        = {8, 8},
		int_128       = {16, 16},
		pointer_sized = {8, 8},
		float_16      = {2, 2},
		float_32      = {4, 4},
		float_64      = {8, 8},
	}
}

@(private="package")
test_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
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
	prims := host64_extents()
	narrow, narrow_error := artifact_bit_set(artifact, mixed, 0, 0, 0, false, description, scratch)
	testing.expect_value(t, narrow_error, Error.None)
	info, _ := type_info(artifact, narrow)
	testing.expect_value(t, info.count, u64(7))
	size, align, _ := type_extent(artifact, narrow, prims, description)
	testing.expect_value(t, size, u64(1))
	testing.expect_value(t, align, u64(1))
	low, _ := artifact_constant_integer(artifact, 0, "0")
	high, _ := artifact_constant_integer(artifact, 0, "63")
	word, word_error := artifact_bit_set(artifact, 0, 0, low, high, false, description, scratch)
	testing.expect_value(t, word_error, Error.None)
	wide_size, wide_align, _ := type_extent(artifact, word, prims, description)
	testing.expect_value(t, wide_size, u64(8))
	testing.expect_value(t, wide_align, u64(8))
	big_low, _ := artifact_constant_integer(artifact, 0, "0")
	big_high, _ := artifact_constant_integer(artifact, 0, "100")
	big, big_error := artifact_bit_set(artifact, 0, 0, big_low, big_high, false, description, scratch)
	testing.expect_value(t, big_error, Error.None)
	huge_size, huge_align, _ := type_extent(artifact, big, prims, description)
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
	prims := host64_extents()
	size, align, extent_error := type_extent(artifact, node, prims, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, align, u64(4))
	offset_a, _ := field_offset(artifact, node, a, prims, description)
	testing.expect_value(t, offset_a, u64(0))
	offset_b, _ := field_offset(artifact, node, b, prims, description)
	testing.expect_value(t, offset_b, u64(4))
	offset_c, _ := field_offset(artifact, node, c, prims, description)
	testing.expect_value(t, offset_c, u64(8))
	packed, _, _, _, _ := aggregate_struct_fixture(artifact, byte_type, word_type, byte_type)
	diagnostics: aggregate_case
	_, policy_error := attach_aggregate_policy(artifact, packed, Aggregate_Tags{packed = true}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, policy_error, Error.None)
	packed_size, packed_align, _ := type_extent(artifact, packed, prims, description)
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
	prims := host64_extents()
	size, align, extent_error := type_extent(artifact, tagged, prims, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, align, u64(8))
	tag_at, tag_width_bytes, tag_error := union_tag(artifact, tagged, prims, description)
	testing.expect_value(t, tag_error, Error.None)
	testing.expect_value(t, tag_at, u64(8))
	testing.expect_value(t, tag_width_bytes, u64(1))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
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
	narrow := Primitive_Extents{
		boolean       = {1, 1},
		int_8         = {1, 1},
		int_16        = {2, 2},
		int_32        = {4, 4},
		int_64        = {8, 8},
		int_128       = {16, 16},
		pointer_sized = {4, 4},
		float_16      = {2, 2},
		float_32      = {4, 4},
		float_64      = {8, 8},
	}
	small := target.Description{pointer_bits = 32, byte_order = .Little}
	size, align, extent_error := type_extent(artifact, untyped, narrow, small)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, align, u64(4))
	pointer_size, _, _ := type_extent(artifact, pointer, narrow, small)
	testing.expect_value(t, pointer_size, u64(4))
	empty := Primitive_Extents{}
	_, _, missing_error := type_extent(artifact, untyped, empty, small)
	testing.expect_value(t, missing_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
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
	clean_found, clean_error := check_composite_value(artifact, entries[0].field, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, "1", "1", "", test_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	convert_diagnostics: aggregate_case
	convert_found, convert_error := check_composite_value(artifact, entries[0].field, Operand{constant = operator_string_const(t, artifact, 0, "s")}, {}, "\"s\"", "\"s\"", "", test_description(), scratch, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_found, 1)
	testing.expect_value(t, convert_diagnostics.messages[0].code, "SEM027")
	testing.expect_value(t, convert_diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	typed_diagnostics: aggregate_case
	string_type := operator_string(t, artifact)
	typed_found, typed_error := check_composite_value(artifact, entries[0].field, Operand{type = string_type}, {}, "s", "s", "", test_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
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


