package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_location_normal, m3expr_location_filename, m3expr_location_none.
@(test)
retained_source_location_directive_policy :: proc(t: ^testing.T) {
	for example in ([?]struct {text, want: string, policy: Retained_Source_Location_Policy, missing, duplicate: bool, error: Error}{
		{"#file", "C:/pkg/main.odin", .Normal, false, false, .None},
		{"#file", "main.odin", .Filename, false, false, .None},
		{"#file", "", .None, true, false, .None},
		{"#directory", "C:/pkg/", .Normal, false, false, .None},
		{"#directory", "", .Filename, false, false, .None},
		{"#directory", "", .None, true, false, .None},
		{"#directory", "", .Normal, true, false, .Uncovered_Construct},
		{"#directory", "", .Normal, false, true, .Invalid_Value},
		{"\n#line", "2", .Normal, true, false, .None},
		{"\n#line", "2", .Filename, true, false, .None},
		{"\n#line", "0", .None, true, false, .None},
		{"#file", "", .Unknown, false, false, .Uncovered_Construct},
		{"#file", "", .Obfuscated, false, false, .Uncovered_Construct},
		{"#file", "", .Normal, true, false, .Uncovered_Construct},
		{"#file", "", .Normal, false, true, .Invalid_Value},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.text))
		hash := u64(1) if example.text[0] == '\n' else u64(0)
		tokens := [3]syntax.Token{
			{kind = .Hash, span = {1, hash, hash + 1}},
			{kind = .Identifier, span = {1, hash + 1, end}, origin = 1},
			{kind = .EOF, span = {1, end, end}, origin = 2},
		}
		nodes := [4]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .Basic_Directive, parent = 1, span = {1, hash, end}, tokens = {0, 2}},
			{kind = .Operator, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Name, parent = 2, span = tokens[1].span, tokens = {1, 2}},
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
		files := [2]Retained_Source_Location_File{{1, "C:/pkg/main.odin"}, {1, "C:/other.odin"}}
		file_count := 1
		if example.missing {file_count = 0}
		if example.duplicate {file_count = 2}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			scratch = context.allocator, source_location_policy = example.policy,
			source_location_files = files[:file_count],
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, example.error) || error != .None {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		basic, basic_error := retained_basic_info(artifact, value.type)
		if !testing.expect_value(t, basic_error, Error.None) {return}
		stored := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
		if example.text[hash + 1] != 'l' {
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.String)
			testing.expect_value(t, stored.string_value, example.want)
		} else {
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Integer)
			testing.expect_value(t, stored.components[0].text, example.want)
		}
	}
}
