package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3runtime_group_arity_pointer and its wrapped form.
@(test)
retained_group_filters_generic_arity_before_pointer_trials :: proc(t: ^testing.T) {
	text := "package p\n" +
		"one :: proc \"contextless\" (x: $T/[]$E) {}\n" +
		"signed :: proc \"contextless\" (p: rawptr, n: int) {}\n" +
		"unsigned :: proc \"contextless\" (p: rawptr, n: uint) {}\n" +
		"g :: proc{one, signed, unsigned}\n" +
		"f :: proc \"contextless\" (p: rawptr, n: int) { g(p, n) }\n" +
		"R :: distinct rawptr\n" +
		"h :: proc \"contextless\" (p: R, n: uint) { g(p, n) }\n"
	wrapped := "package p\n" +
		"one :: (proc \"contextless\" (x: ($T/[]$E)) {})\n" +
		"signed :: (proc \"contextless\" (p: (rawptr), n: (int)) {})\n" +
		"unsigned :: (proc \"contextless\" (p: (rawptr), n: (uint)) {})\n" +
		"g :: (proc{one, signed, unsigned})\n" +
		"f :: proc \"contextless\" (p: (rawptr), n: (int)) { (g)((p), (n)) }\n" +
		"R :: distinct rawptr\n" +
		"h :: proc \"contextless\" (p: (R), n: (uint)) { (g)((p), (n)) }\n"
	retained_group_pointer_source_case(t, text)
	retained_group_pointer_source_case(t, wrapped)
}

@(private="package")
retained_group_pointer_source_case :: proc(t: ^testing.T, text: string) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]semantic.Retained_Program_File{{
		package_index = 0, snapshot = bundle.snapshot, tree = tree,
		declaration_capacity = len(nodes), statement_capacity = len(nodes),
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}}
	result, error := semantic.retained_check_program({
		package_count = 1, files = files[:], description = default_check_description(),
		options = {no_entry_point = true}, scratch = context.allocator,
	})
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expectf(t, result.stage == .Completeness, "stage %v, kind %v at %v", result.stage, result.first_kind, result.first)
}
