package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_attributed_import.
@(test)
retained_program_authenticates_attributed_imports :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, supply: bool, stage: semantic.Retained_Program_Stage}{
		{"package p\n@(require) import local \"base:intrinsics\"\n", true, .Completeness},
		{"package p\n@() import local \"base:intrinsics\"\n", true, .Completeness},
		{"package p\n@(require) import local \"base:intrinsics\"\n", false, .Imports},
		{"package p\n@(require = true) import local \"base:intrinsics\"\n", true, .Imports},
		{"package p\n@(require, require) import local \"base:intrinsics\"\n", true, .Imports},
		{"package p\n@(tag = \"x\") import local \"base:intrinsics\"\n", true, .Imports},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree,
			declaration_capacity = len(nodes), statement_capacity = len(nodes),
		}}
		imports: [1]semantic.Retained_Program_Import
		for node, i in nodes {
			if node.kind != .Import_Declaration {continue}
			name, name_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
			if !testing.expect_value(t, name_error, syntax.Error.None) {return}
			for name != 0 {
				member, member_error := syntax.node(tree, name)
				if !testing.expect_value(t, member_error, syntax.Error.None) {return}
				if member.kind == .Name {
					imports[0] = {file_index = 0, declaration = syntax.Node_ID(i + 1), name = "local",
					              name_span = member.span, intrinsics = true}
					break
				}
				name, name_error = syntax.next_sibling(tree, name)
				if !testing.expect_value(t, name_error, syntax.Error.None) {return}
			}
		}
		if !testing.expect(t, imports[0].declaration != 0 && imports[0].name_span.file != 0) {return}
		count := 0
		if example.supply {count = 1}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], imports = imports[:count],
			description = default_check_description(), options = {no_entry_point = true},
			conditional_sources_complete = true, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%q: got %v at %v", example.text, result.stage, result.first_kind)
	}
}
