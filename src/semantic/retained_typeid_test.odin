package semantic

import "../target"
import "core:testing"

// Reference: m3_typeid_canonical and m3_typeid_canonical_wrapped.
@(test)
retained_typeid_canonical_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	i32_type, _ := retained_typed_basic(artifact, .I32)
	_, encoding_error := retained_typeid_value(artifact, integer, .Unknown, false, context.allocator)
	testing.expect_value(t, encoding_error, Error.Uncovered_Construct)
	named, _ := artifact_distinct(artifact, integer)
	_, unbound_error := retained_typeid_value(artifact, named, .Canonical_SipHash24, false, context.allocator)
	testing.expect_value(t, unbound_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_typeid_bind_name(artifact, named, "main::Named"), Error.None)
	testing.expect_value(t, retained_typeid_bind_name(artifact, named, "main::Named"), Error.None)
	testing.expect_value(t, retained_typeid_bind_name(artifact, named, "main::Other"), Error.Invalid_Value)
	alias, _ := artifact_alias(artifact, named)
	pointer, _ := artifact_pointer(artifact, integer)
	members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, i32_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	aligned, _ := retained_struct_type(artifact, members, alignment = 4, description = target.windows_amd64())
	named_record, _ := artifact_distinct(artifact, record)
	_ = retained_typeid_bind_name(artifact, named_record, "main::Record")
	specialized, _ := artifact_distinct(artifact, record)
	_ = retained_typeid_bind_name(artifact, specialized, "main::Box(T:$int,N:$$4)")
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, false, "first", integer, {})
	_ = retained_proc_add(artifact, params, results, true, "", integer, {})
	procedure, _ := retained_proc_type(artifact, params, results, "")
	for example in ([?]struct {type: Type_ID, value: u64}{
		{integer, 17938259813835572428},
		{named, 14523576177115490335},
		{alias, 14523576177115490335},
		{record, 1268139871176936835},
		{named_record, 826980088580348337},
		{specialized, 6239123549150905343},
		{aligned, 1221724553870386585},
		{pointer, 10065861285051620499},
		{procedure, 8361410662692934698},
	}) {
		value, error := retained_typeid_value(artifact, example.type, .Canonical_SipHash24, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
		masked, mask_error := retained_typeid_value(artifact, example.type, .Canonical_SipHash24, true, context.allocator)
		testing.expect_value(t, mask_error, Error.None)
		testing.expect_value(t, masked, example.value & 0x7fffffffffffffff)
	}

}

// Reference: m3_typeid_aggregates and m3_typeid_aggregates_wrapped.
@(test)
retained_typeid_aggregate_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	string_type, _ := retained_typed_basic(artifact, .String)
	default_members, _ := artifact_scope(artifact, 0, .Block)
	default_enum, _ := retained_enum_type(artifact, default_members, integer, description)
	_, _ = retained_enum_add(artifact, default_enum, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
	_, _ = retained_enum_add(artifact, default_enum, 0, "B", exact_test_int("1"), false, {}, description, context.allocator)
	_ = retained_enum_finish(artifact, default_enum)
	byte_members, _ := artifact_scope(artifact, 0, .Block)
	byte_enum, _ := retained_enum_type(artifact, byte_members, byte_type, description)
	_, _ = retained_enum_add(artifact, byte_enum, 0, "A", exact_test_int("1"), false, {}, description, context.allocator)
	_, _ = retained_enum_add(artifact, byte_enum, 0, "B", exact_test_int("3"), false, {}, description, context.allocator)
	_ = retained_enum_finish(artifact, byte_enum)
	named, _ := artifact_distinct(artifact, byte_enum)
	_ = retained_typeid_bind_name(artifact, named, "main::E")
	union_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, union_members, integer, {})
	_ = retained_union_add(artifact, union_members, string_type, {})
	union_type, _ := retained_union_type(artifact, union_members)
	no_nil_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, no_nil_members, integer, {})
	_ = retained_union_add(artifact, no_nil_members, string_type, {})
	no_nil, _ := retained_union_type(artifact, no_nil_members, .No_Nil)
	range_set, _ := retained_range_bit_set(artifact, integer, 0, 0, 7, description)
	enum_set, _ := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
	sparse, _ := retained_enumerated_array(artifact, byte_type, named, context.allocator, true)
	fields := [?]Retained_Bit_Field{{name = "a", type = byte_type, bits = 1}}
	bit_field_type, _ := retained_bit_field_type(artifact, byte_type, fields[:], description)
	for example in ([?]struct {type: Type_ID, value: u64}{
		{default_enum, 5485490454973486435},
		{byte_enum, 13609382249883784178},
		{union_type, 13697806900140550434},
		{no_nil, 18211195212916426595},
		{range_set, 10947902793286977477},
		{enum_set, 8677602885925542754},
		{sparse, 15707554869451873848},
		{bit_field_type, 12563749198306705617},
	}) {
		value, error := retained_typeid_value(artifact, example.type, .Canonical_SipHash24, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
	}
}

// Reference: m3_typeid_soa_proc and m3_typeid_parameters.
@(test)
retained_typeid_soa_procedure_and_tuple_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	i32_type, _ := retained_typed_basic(artifact, .I32)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, i32_type, false, {})
	_, _ = artifact_symbol(artifact, "y", members, .Variable, byte_type, false, {})
	record, _ := retained_struct_type(artifact, members)
	named, _ := artifact_distinct(artifact, record)
	_ = retained_typeid_bind_name(artifact, named, "main::R")
	fixed, _ := retained_soa_type(artifact, named, 4, false, context.allocator)
	slice, _ := retained_soa_type(artifact, named, 0, true, context.allocator)
	soa_pointer, _ := retained_soa_pointer(artifact, fixed)
	unnamed_params, _ := artifact_scope(artifact, 0, .Block)
	unnamed_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, unnamed_params, unnamed_results, false, "", integer, {})
	_ = retained_proc_add(artifact, unnamed_params, unnamed_results, true, "", integer, {})
	unnamed_proc, _ := retained_proc_type(artifact, unnamed_params, unnamed_results, "")
	c_params, _ := artifact_scope(artifact, 0, .Block)
	c_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, c_params, c_results, false, "a", i32_type, {})
	_ = retained_proc_add(artifact, c_params, c_results, true, "", i32_type, {})
	c_proc, _ := retained_proc_type(artifact, c_params, c_results, "c")
	variadic_params, _ := artifact_scope(artifact, 0, .Block)
	variadic_results, _ := artifact_scope(artifact, 0, .Block)
	variadic_slice, _ := artifact_slice(artifact, integer)
	_ = retained_proc_add(artifact, variadic_params, variadic_results, false, "x", variadic_slice, {})
	variadic_proc, _ := retained_proc_type(artifact, variadic_params, variadic_results, "", 0)
	parameters, _ := artifact_tuple(artifact, []Tuple_Element{{integer, "first"}})
	results, _ := artifact_tuple(artifact, []Tuple_Element{{integer, "result"}, {boolean, "okay"}})
	for example in ([?]struct {type: Type_ID, value: u64}{
		{fixed, 2305353897758743658},
		{slice, 8000534680469506685},
		{soa_pointer, 11896333746896711023},
		{unnamed_proc, 1268544606821164922},
		{c_proc, 8942794582167299920},
		{variadic_proc, 5133534160104871160},
		{parameters, 11457153177738376139},
		{results, 9599215207293187735},
	}) {
		value, error := retained_typeid_value(artifact, example.type, .Canonical_SipHash24, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
	}

}

// Reference: m3_typeid_field_metadata.
@(test)
retained_typeid_field_metadata_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	base_fields, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "a", base_fields, .Variable, integer, false, {})
	base, _ := retained_struct_type(artifact, base_fields)
	named, _ := artifact_distinct(artifact, base)
	_ = retained_typeid_bind_name(artifact, named, "main::R")
	using_fields, _ := artifact_scope(artifact, 0, .Block)
	using_field, _ := artifact_symbol(artifact, "v", using_fields, .Variable, named, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, using_fields, using_field, {}), Error.None)
	using_type, _ := retained_struct_type(artifact, using_fields)
	for example in ([?]struct {tag: string, value: u64}{
		{"hello", 8754268703423050503},
		{"\tλ", 1864391269404908251},
	}) {
		fields, _ := artifact_scope(artifact, 0, .Block)
		field, _ := artifact_symbol(artifact, "x", fields, .Variable, integer, false, {})
		testing.expect_value(t, retained_field_tag_set(artifact, field, example.tag), Error.None)
		type, _ := retained_struct_type(artifact, fields)
		value, error := retained_typeid_value(artifact, type, .Canonical_SipHash24, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
	}
	value, error := retained_typeid_value(artifact, using_type, .Canonical_SipHash24, false, context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value, u64(17834251776173952573))
}
