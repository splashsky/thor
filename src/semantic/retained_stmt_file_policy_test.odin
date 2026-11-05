package semantic

import "core:testing"
import "../source"
import "../syntax"

@(test)
retained_file_policy_allows_selected_nonchecking_tags :: proc(t: ^testing.T) {
	for example in ([?]struct {tag: string, supported: bool}{
		{"#+build !bedrock", true},
		{"#+build\t!bedrock", false},
		{"#+private", true},
		{"#+private package", true},
		{"#+private file", true},
		{"#+vet !cast", true},
		{"#+vet !cast !unused-variables", true},
		{"#+vet !cast cast", false},
		{"#+vet !unknown", false},
		{"#+vet cast", false},
		{"#+feature dynamic-literals", false},
		{"#+feature imaginary", false},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.tag, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.tag))
		tokens := [2]syntax.Token{
			{kind = .File_Tag, span = {1, 0, end}},
			{kind = .EOF, span = {1, end, end}, origin = 1},
		}
		nodes := [2]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 2}},
			{kind = .File_Tag, parent = 1, span = {1, 0, end}, tokens = {0, 1}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enabled, supported, error := retained_body_using_policy({tree = tree, snapshot = snapshot})
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, enabled, false)
		testing.expect_value(t, supported, example.supported)
	}
}
