package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
graph_literal_constants_keep_exact_values :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na, b :: 0x100, 1.5\nc :: 2i\nd :: 1 + 2\ne: i32 : 12\nf :: \"a\\n\"\ng :: '\\xE9'\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [7]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 7) {return}
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	text_reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	values: [7]semantic.Exact_ID
	digits: [128]u8
	output: [1024]u8
	_, covered, too_small := semantic.resolve_literal_declaration(checker, bundle.snapshot, tree, declarations[0], number_reader, text_reader, digits[:0], output[:], context.allocator)
	testing.expect_value(t, covered, false)
	testing.expect_value(t, too_small, semantic.Error.Too_Small)
	for declaration, i in declarations {
		values[i], covered, checker_error = semantic.resolve_literal_declaration(checker, bundle.snapshot, tree, declaration, number_reader, text_reader, digits[:], output[:], context.allocator)
		testing.expect_value(t, checker_error, semantic.Error.None)
		expected := i < 3 || i >= 5
		testing.expect_value(t, covered, expected)
		testing.expect(t, (values[i] != 0) == expected)
	}
	again, again_covered, again_error := semantic.resolve_literal_declaration(checker, bundle.snapshot, tree, declarations[0], number_reader, text_reader, digits[:], output[:], context.allocator)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again_covered, true)
	testing.expect_value(t, again, values[0])
	syntax.destroy_tree(&tree)
	source.destroy_snapshot(&bundle.snapshot)
	for &byte in digits {byte = 0}
	for &byte in output {byte = 0}
	expected_values := [?]struct {index: int, text: string}{{0, "256"}, {1, "3.0/2"}, {2, "0+2.00000000000000000i"}, {5, "\"a\\x0a\\u000a\""}, {6, "233"}}
	for expected in expected_values {
		text, format_error := semantic.retained_exact_format(checker, values[expected.index], 36, output[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, text, expected.text)
	}
}
