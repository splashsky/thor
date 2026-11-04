package semantic

import "../target"
import "core:mem"
import "core:testing"

@(test)
retained_render_named_procedure_and_bit_field :: proc(t: ^testing.T) {
	storage: [4096]u8
	arena: mem.Arena
	mem.arena_init(&arena, storage[:])
	scratch := mem.arena_allocator(&arena)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .I32)
	byte, _ := retained_typed_basic(artifact, .U8)
	procedure, procedure_error := retained_test_proc(artifact, integer, 0, "", 1)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	fields := [?]Retained_Bit_Field{{"a", byte, 1, {}}}
	bit_field_type, bit_field_error := retained_bit_field_type(artifact, byte, fields[:], description)
	if !testing.expect_value(t, bit_field_error, Error.None) {return}
	for example in ([?]struct {id: Type_ID, spelling: string}{
		{procedure, "proc(i32)"}, {bit_field_type, "bit_field u8 {a: u8 | 1 }"},
	}) {
		spelling, ok := render_deref_type(artifact, example.id, description, scratch)
		testing.expect(t, ok)
		testing.expect_value(t, spelling, example.spelling)
	}
	scope, _ := artifact_scope(artifact, 0, .Package)
	for example in ([?]struct {id: Type_ID, name, alias: string}{
		{procedure, "Proc_Type", "Proc_Alias"}, {bit_field_type, "Bits", "Bits_Alias"},
	}) {
		alias_symbol, _ := artifact_symbol(artifact, example.alias, scope, .Type_Name, example.id, false, {})
		testing.expect_value(t, artifact_mark_symbol_alias(artifact, alias_symbol), Error.None)
		anonymous := "proc(i32)" if example.id == procedure else "bit_field u8 {a: u8 | 1 }"
		anonymous_spelling, anonymous_ok := render_deref_type(artifact, example.id, description, scratch)
		testing.expect(t, anonymous_ok)
		testing.expect_value(t, anonymous_spelling, anonymous)
		anonymous_member, anonymous_member_ok := render_member_type(artifact, example.id, description, scratch)
		testing.expect(t, anonymous_member_ok)
		testing.expect_value(t, anonymous_member, anonymous)
		_, _ = artifact_symbol(artifact, example.name, scope, .Type_Name, example.id, false, {})
		alias, alias_error := artifact_alias(artifact, example.id)
		testing.expect_value(t, alias_error, Error.None)
		for id in ([2]Type_ID{example.id, alias}) {
			spelling, ok := render_deref_type(artifact, id, description, scratch)
			testing.expect(t, ok)
			testing.expect_value(t, spelling, example.name)
			member_spelling, member_ok := render_member_type(artifact, id, description, scratch)
			testing.expect(t, member_ok)
			testing.expect_value(t, member_spelling, example.name)
		}
	}
	long_name_proc, long_name_error := retained_test_proc(artifact, integer, 0, "", 1)
	if !testing.expect_value(t, long_name_error, Error.None) {return}
	_, _ = artifact_symbol(artifact, "A_Procedure_Type_With_A_Name_Longer_Than_The_Scratch_Buffer", scope, .Type_Name, long_name_proc, false, {})
	small_storage: [32]u8
	small_arena: mem.Arena
	mem.arena_init(&small_arena, small_storage[:])
	small_scratch := mem.arena_allocator(&small_arena)
	_, ok := render_deref_type(artifact, long_name_proc, description, small_scratch)
	testing.expect(t, !ok)
}
