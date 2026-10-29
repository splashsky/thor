package semantic

import "core:testing"

@(test)
procedure_signature_text_is_owned_and_forked :: proc(t: ^testing.T) {
	artifact, err := create_artifact(context.allocator)
	if !testing.expect_value(t, err, Error.None) { return }
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	procedure := call_proc(t, artifact, {"x", "y"}, {integer, integer}, {}, integer)
	text := make([]u8, len("proc(x, y: A) -> A"))
	defer delete(text)
	copy(text, "proc(x, y: A) -> A")
	testing.expect_value(t, artifact_proc_signature_text(artifact, procedure, string(text)), Error.None)
	text[0] = 'X'
	testing.expect_value(t, artifact_proc_signature_text(artifact, procedure, "proc()"), Error.Invalid_Value)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) { return }
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	rendered, ok := render_group_signature(fork, procedure, call_description(), context.allocator)
	testing.expect(t, ok, "the stored signature renders after the original is destroyed")
	testing.expect_value(t, rendered, "proc(x, y: A) -> A")
	delete(rendered)
	testing.expect_value(t, publish_artifact(fork), Error.None)
	testing.expect_value(t, artifact_proc_signature_text(fork, procedure, "proc()"), Error.Published)
}

@(test)
procedure_signature_text_rejects_invalid_input :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	procedure := call_proc(t, artifact, {"x"}, {integer}, {}, 0)
	testing.expect_value(t, artifact_proc_signature_text(artifact, 0, "proc()"), Error.Invalid_Type)
	testing.expect_value(t, artifact_proc_signature_text(artifact, integer, "proc()"), Error.Invalid_Kind)
	testing.expect_value(t, artifact_proc_signature_text(artifact, procedure, ""), Error.Invalid_Value)
	rendered, ok := render_group_signature(artifact, procedure, call_description(), context.allocator)
	testing.expect(t, ok, "procedures without stored text still render")
	testing.expect_value(t, rendered, "proc(x: int)")
	delete(rendered)
	testing.expect_value(t, artifact_proc_signature_text(artifact, procedure, "proc(x: A)"), Error.None)
	data, _ := artifact_data(artifact)
	data.proc_signatures[0].text_off = max(u32)
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
}
