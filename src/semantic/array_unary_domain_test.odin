package semantic

import "core:testing"

@(test)
array_signs_require_numeric_elements :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	word, _ := artifact_type(artifact, .String)
	ptr, _ := artifact_pointer(artifact, i32)
	words, _ := artifact_array(artifact, word, 2)
	nested_words, _ := artifact_array(artifact, words, 2)
	pointers, _ := artifact_array(artifact, ptr, 2)
	ints, _ := artifact_array(artifact, i32, 2)
	if i32 == 0 || word == 0 || ptr == 0 || words == 0 || nested_words == 0 || pointers == 0 || ints == 0 {return}
	for typ in ([3]Type_ID{words, nested_words, pointers}) {
		for op in ([2]Unary_Op{.Pos, .Neg}) {
			diagnostics: operator_case
			_, count, err := check_unary(artifact, op, {type = typ}, {1, 8, 10}, "a", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
			testing.expect_value(t, diagnostics.messages[0].primary.start, u64(8))
			testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
		}
	}
	diagnostics: operator_case
	result, count, err := check_unary(artifact, .Neg, {type = ints}, {1, 8, 10}, "a", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, result.type, ints)
}
