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
	named, _ := artifact_distinct(artifact, integer)
	_, unbound_error := retained_typeid_value(artifact, named, false, context.allocator)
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
		value, error := retained_typeid_value(artifact, example.type, false, context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value, example.value)
		masked, mask_error := retained_typeid_value(artifact, example.type, true, context.allocator)
		testing.expect_value(t, mask_error, Error.None)
		testing.expect_value(t, masked, example.value & 0x7fffffffffffffff)
	}
}
