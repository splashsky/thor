package semantic

import "core:testing"

@(test)
procedure_named_parameter_lookup_is_scope_local :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	proc_type := call_proc(t, artifact, []string{"a", "b"}, []Type_ID{integer, boolean}, nil, 0)
	got, found, err := proc_named_param_type(artifact, proc_type, "b")
	testing.expect_value(t, err, Error.None)
	testing.expect(t, found, "named parameter found")
	testing.expect_value(t, got, boolean)
	_, found, err = proc_named_param_type(artifact, proc_type, "missing")
	testing.expect_value(t, err, Error.None)
	testing.expect(t, !found, "absent name is not resolved from another scope")
	_, found, err = proc_named_param_type(artifact, proc_type, "_")
	testing.expect_value(t, err, Error.None)
	testing.expect(t, !found, "blank is not a named parameter")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
