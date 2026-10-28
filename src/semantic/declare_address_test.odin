package semantic

import "core:testing"
import "core:mem"

@(test)
declare_address_hint_requires_explicit_eligibility :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	arena_bytes: [4096]u8
	arena: mem.Arena
	mem.arena_init(&arena, arena_bytes[:])
	scratch := mem.arena_allocator(&arena)
	names := [?]Declare_Name{{name = "p"}}
	for eligible in ([?]bool{false, true}) {
		values := [?]Declare_Value{{value = {type = integer}, spelling = "n", addressable = eligible}}
		types: [1]Type_ID
		c: declare_case
		found, error := check_declare(artifact, names[:], pointer, "^int", values[:], false, false, {}, declare_description(), scratch, c.messages[:], c.labels[:], c.text[:], types[:])
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, found, 1)
		testing.expect_value(t, types[0], pointer)
		testing.expect_value(t, len(c.messages[0].notes), int(eligible))
		if eligible && len(c.messages[0].notes) == 1 {
			testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&n`")
		}
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declare_address_hint_reports_text_exhaustion :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	arena_bytes: [4096]u8
	arena: mem.Arena
	mem.arena_init(&arena, arena_bytes[:])
	scratch := mem.arena_allocator(&arena)
	names := [?]Declare_Name{{name = "p"}}
	values := [?]Declare_Value{{value = {type = integer}, spelling = "n", addressable = true}}
	types: [1]Type_ID
	c: declare_case
	found, error := check_declare(artifact, names[:], pointer, "^int", values[:], false, false, {}, declare_description(), scratch, c.messages[:], c.labels[:], nil, types[:])
	testing.expect_value(t, error, Error.Exhausted)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
