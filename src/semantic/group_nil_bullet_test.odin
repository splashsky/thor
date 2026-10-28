package semantic

import "../diagnostic"
import "core:testing"

@(test)
group_nil_argument_bullets_preserve_name :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [256]u8
	state := name_check_state{messages = messages[:], labels = labels[:], text = text[:]}
	bullet, ok := compose_arg_bullet(&state, artifact, Call_Argument{is_nil = true, spelling = "nil"}, call_description(), context.allocator)
	testing.expect(t, ok, "positional nil renders")
	testing.expect_value(t, bullet, "\t • untyped nil")
	bullet, ok = compose_arg_bullet(&state, artifact, Call_Argument{name = "x", is_nil = true, spelling = "nil"}, call_description(), context.allocator)
	testing.expect(t, ok, "named nil renders")
	testing.expect_value(t, bullet, "\t • x = untyped nil")
}
