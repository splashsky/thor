package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_slice_string_cast and its wrapped form.
@(test)
retained_slice_string_cast_checks_element_identity :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "x", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	named_u8, _ := artifact_distinct(artifact, u8_type)
	bytes, _ := artifact_slice(artifact, u8_type)
	words, _ := artifact_slice(artifact, u16_type)
	named_bytes, _ := artifact_distinct(artifact, bytes)
	distinct_elements, _ := artifact_slice(artifact, named_u8)
	string_type, _ := retained_typed_basic(artifact, .String)
	string16_type, _ := retained_typed_basic(artifact, .String16)
	cstring_type, _ := retained_typed_basic(artifact, .CString)
	cstring16_type, _ := retained_typed_basic(artifact, .CString16)
	named_string, _ := artifact_distinct(artifact, string_type)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	for example in ([?]struct {source, destination: Type_ID, mode: Addressing_Mode, covered: bool}{
		{bytes, string_type, .Variable, true},
		{bytes, string16_type, .Value, true},
		{bytes, cstring16_type, .Context, true},
		{words, string16_type, .Value, true},
		{named_bytes, named_string, .Variable, true},
		{bytes, cstring_type, .Value, false},
		{words, string_type, .Value, false},
		{words, cstring16_type, .Value, false},
		{distinct_elements, string_type, .Variable, false},
		{bytes, string_type, .Constant, false},
	}) {
		report: Uncovered_Report
		operand := Retained_Operand{mode = example.mode, type = example.source, provenance = {2, nodes[1].span}}
		value, error := retained_cast_value(input, &report, operand, example.destination, true)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Value)
		testing.expect_value(t, value.type, example.destination)
		testing.expect_value(t, value.provenance, operand.provenance)
		testing.expect_value(t, value.exact, Exact_ID(0))
	}
}
