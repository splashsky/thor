package semantic

import "../target"
import "core:mem"
import "core:testing"

// Reference: m3generics_record_instance_render.
@(test)
retained_generic_instance_renders_checked_arguments :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, scope, .Block)
	base, _ := retained_struct_type(artifact, members)
	integer, _ := retained_typed_basic(artifact, .Int)
	string_type, _ := retained_typed_basic(artifact, .String)
	pair_owner, _ := artifact_symbol(artifact, "Pair", scope, .Constant, 0, false, {})
	count_owner, _ := artifact_symbol(artifact, "Count", scope, .Constant, 0, false, {})
	args := [?]Retained_Operand{{mode = .Type, type = integer}, {mode = .Type, type = string_type}}
	pair, _, pair_error := retained_generic_instance_reserve(checker, pair_owner, args[:], context.allocator)
	if !testing.expect_value(t, pair_error, Error.None) {return}
	names := [?]Retained_Generic_Record_Parameter{{name = "T"}, {name = "U"}}
	testing.expect_value(t, retained_generic_instance_names(checker, pair, names[:]), Error.None)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	_, incomplete_ok := render_member_type(artifact, pair, target.windows_amd64(), scratch)
	testing.expect(t, !incomplete_ok)
	testing.expect_value(t, retained_generic_instance_complete(artifact, pair, base), Error.None)
	alias, _ := artifact_alias(artifact, pair)
	pair_text, pair_ok := render_member_type(artifact, alias, target.windows_amd64(), scratch)
	testing.expect(t, pair_ok)
	testing.expect_value(t, pair_text, "Pair($T=int, $U=string)")
	bad_names := [?]Retained_Generic_Record_Parameter{{name = "T"}, {name = "V"}}
	testing.expect_value(t, retained_generic_instance_names(checker, pair, bad_names[:]), Error.Invalid_Value)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	fork_text, fork_ok := render_member_type(fork, pair, target.windows_amd64(), scratch)
	testing.expect(t, fork_ok)
	testing.expect_value(t, fork_text, "Pair($T=int, $U=string)")
	box_owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	box_args := [?]Retained_Operand{{mode = .Type, type = pair}}
	box, _, box_error := retained_generic_instance_reserve(checker, box_owner, box_args[:], context.allocator)
	if !testing.expect_value(t, box_error, Error.None) {return}
	box_names := [?]Retained_Generic_Record_Parameter{{name = "T"}}
	testing.expect_value(t, retained_generic_instance_names(checker, box, box_names[:]), Error.None)
	testing.expect_value(t, retained_generic_instance_complete(artifact, box, base), Error.None)
	box_text, box_ok := render_member_type(artifact, box, target.windows_amd64(), scratch)
	testing.expect(t, box_ok)
	testing.expect_value(t, box_text, "Box($T=Pair($T=int, $U=string))")
	buffer: [32]u8
	exact_value, _ := exact_rune(3, buffer[:])
	exact, _ := retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_value)
	count_args := [?]Retained_Operand{{mode = .Constant, type = integer, exact = exact}}
	count, _, count_error := retained_generic_instance_reserve(checker, count_owner, count_args[:], context.allocator)
	if !testing.expect_value(t, count_error, Error.None) {return}
	count_names := [?]Retained_Generic_Record_Parameter{{name = "N", type = integer}}
	testing.expect_value(t, retained_generic_instance_names(checker, count, count_names[:]), Error.None)
	testing.expect_value(t, retained_generic_instance_complete(artifact, count, base), Error.None)
	count_text, count_ok := render_member_type(artifact, count, target.windows_amd64(), scratch)
	testing.expect(t, count_ok)
	testing.expect_value(t, count_text, "Count($N=3)")
}
