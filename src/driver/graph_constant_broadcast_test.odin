package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3fmt_constant_broadcast and its rejection and wrapped cases.
@(test)
retained_program_checks_constant_scalar_broadcasts :: proc(t: ^testing.T) {
	examples := [?]struct {text: string, stage: semantic.Retained_Program_Stage} {
		{"package p\nV :: #simd [4]u8\nv: V : u8(7)\na: [4]u8 : u8(3)\nb: V : 1\n", .Completeness},
		{"package p\nV :: (#simd ([4]u8))\nv: (V) : ((u8)((7)))\na: ([4]u8) : ((u8)((3)))\nb: (V) : (1)\n", .Completeness},
		{"package p\nV :: #simd [4]u8\nv: V : u16(7)\n", .Resolution},
		{"package p\nV :: (#simd ([4]u8))\nv: (V) : ((300))\n", .Resolution},
	}
	for example in examples {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == example.stage, "%q: got %v at %v", example.text, result.stage, result.first_kind)
	}
}
