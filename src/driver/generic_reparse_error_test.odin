package driver

import "core:testing"

@(test)
generic_body_reparse_failure_is_not_discarded :: proc(t: ^testing.T) {
	state: Check_State
	records: [1]Generic_Sig
	decls: [1]Check_Decl
	state.generics = records[:]
	state.decls = decls[:]
	generic_walk_called(&state, 0, nil, nil, nil, context.allocator)
	testing.expect_value(t, state.error, Check_Error.Artifact_Failure)
}
