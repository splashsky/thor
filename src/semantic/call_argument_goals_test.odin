package semantic

import "core:testing"

@(test)
procedure_argument_goals_map_expanded_and_named_arguments :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array, _ := artifact_array(artifact, integer, 1)
	callee := call_proc(t, artifact, {"a", "b", "c"}, {integer, boolean, array}, {}, 0)
	args := [?]Call_Argument{{}, {}, {name = "c"}, {name = "a"}, {name = "c"}, {name = "missing"}, {name = "_"}, {}, {}}
	goals: [9]Type_ID
	err := proc_argument_goals(artifact, callee, args[:], goals[:])
	testing.expect_value(t, err, Error.None)
	expected := [?]Type_ID{integer, boolean, array, integer, array, 0, 0, array, 0}
	for want, i in expected { testing.expect_value(t, goals[i], want) }
	alias, alias_error := artifact_alias(artifact, callee)
	testing.expect_value(t, alias_error, Error.None)
	more_goals := [?]Type_ID{0, 0, array}
	testing.expect_value(t, proc_argument_goals(artifact, alias, args[:2], more_goals[:]), Error.None)
	testing.expect_value(t, more_goals[0], integer)
	testing.expect_value(t, more_goals[1], boolean)
	testing.expect_value(t, more_goals[2], array)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, proc_argument_goals(artifact, callee, args[:], goals[:]), Error.None)
}

@(test)
procedure_argument_goals_fail_before_writing :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	callee := call_proc(t, artifact, {"a"}, {integer}, {}, 0)
	args := [?]Call_Argument{{}, {}}
	goals := [?]Type_ID{integer, integer}
	testing.expect_value(t, proc_argument_goals(artifact, callee, args[:], goals[:1]), Error.Too_Large)
	testing.expect_value(t, goals[0], integer)
	testing.expect_value(t, proc_argument_goals(artifact, integer, args[:], goals[:]), Error.Invalid_Kind)
	testing.expect_value(t, goals[0], integer)
	testing.expect_value(t, proc_argument_goals(nil, callee, args[:], goals[:]), Error.Invalid_Artifact)
	testing.expect_value(t, goals[0], integer)
}

@(test)
procedure_argument_goals_reject_untyped_parameters_atomically :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	callee := call_proc(t, artifact, {"a", "b"}, {integer, 0}, {}, 0)
	args := [?]Call_Argument{{}, {name = "b"}}
	goals := [?]Type_ID{integer, integer}
	testing.expect_value(t, proc_argument_goals(artifact, callee, args[:], goals[:]), Error.Dangling_Reference)
	testing.expect_value(t, goals[0], integer)
	testing.expect_value(t, goals[1], integer)
}
