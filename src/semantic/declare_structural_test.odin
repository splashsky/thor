package semantic

import "core:testing"

@(test)
declare_structural_failure_does_not_duplicate_diagnostic :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	names := [?]Declare_Name{{name = "A"}}
	values := [?]Declare_Value{{poisoned = true, structural_failure = true, spelling = "value"}}
	types: [1]Type_ID
	result: declare_case
	found, err := check_declare(artifact, names[:], 0, "", values[:], false, true, {}, declare_description(), context.allocator, result.messages[:], result.labels[:], result.text[:], types[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 0)
	values[0].structural_failure = false
	found, err = check_declare(artifact, names[:], 0, "", values[:], false, true, {}, declare_description(), context.allocator, result.messages[:], result.labels[:], result.text[:], types[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, result.messages[0].message, "Invalid declaration value 'value'")
}
