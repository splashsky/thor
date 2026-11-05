package semantic

import "core:testing"
import "../source"
import "../syntax"

@(test)
retained_file_policy_allows_selected_nonchecking_tags :: proc(t: ^testing.T) {
	for example in ([?]struct {tag: string, supported, using_enabled: bool}{
		{"#+build !bedrock", true, false},
		{"#+build\t!bedrock", false, false},
		{"#+private", true, false},
		{"#+private package", true, false},
		{"#+private file", true, false},
		{"#+vet !cast", true, false},
		{"#+vet !cast !unused-variables", true, false},
		{"#+vet !cast cast", false, false},
		{"#+vet !unknown", false, false},
		{"#+vet cast", false, false},
		{"#+feature", true, false},
		{"#+feature !using-stmt", true, false},
		{"#+feature using-stmt using-stmt", true, true},
		{"#+feature using-stmt !using-stmt", true, false},
		{"#+feature dynamic-literals", false, false},
		{"#+feature imaginary", false, false},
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
		testing.expect_value(t, enabled, example.using_enabled)
		testing.expect_value(t, supported, example.supported)
	}
}

@(test)
retained_file_feature_tags_combine_independently :: proc(t: ^testing.T) {
	for text in ([?]string{
		"#+feature using-stmt\n#+feature !using-stmt",
		"#+feature !using-stmt\n#+feature using-stmt",
	}) {
		split := 0
		for split < len(text) && text[split] != '\n' {split += 1}
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		middle, end := u64(split), u64(len(text))
		tokens := [3]syntax.Token{
			{kind = .File_Tag, span = {1, 0, middle}},
			{kind = .File_Tag, span = {1, middle + 1, end}, origin = 1},
			{kind = .EOF, span = {1, end, end}, origin = 2},
		}
		nodes := [3]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .File_Tag, parent = 1, span = {1, 0, middle}, tokens = {0, 1}},
			{kind = .File_Tag, parent = 1, span = {1, middle + 1, end}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enabled, supported, error := retained_body_using_policy({tree = tree, snapshot = snapshot})
		testing.expect_value(t, error, Error.None)
		testing.expect(t, enabled && supported)
	}
}
