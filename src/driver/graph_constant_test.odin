package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
graph_numeric_constants_keep_exact_values :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na, b :: 0x100, 1.5\nc :: 2i\nd :: 1 + 2\ne: i32 : 12\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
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
	declarations: [5]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	values: [5]semantic.Exact_ID
	digits: [128]u8
	output: [1024]u8
	_, covered, too_small := semantic.resolve_numeric_declaration(checker, bundle.snapshot, tree, declarations[0], reader, digits[:0], output[:], context.allocator)
	testing.expect_value(t, covered, false)
	testing.expect_value(t, too_small, semantic.Error.Too_Small)
	for declaration, i in declarations {
		values[i], covered, checker_error = semantic.resolve_numeric_declaration(checker, bundle.snapshot, tree, declaration, reader, digits[:], output[:], context.allocator)
		testing.expect_value(t, checker_error, semantic.Error.None)
		testing.expect_value(t, covered, i < 3)
		testing.expect(t, (values[i] != 0) == (i < 3))
	}
	again, again_covered, again_error := semantic.resolve_numeric_declaration(checker, bundle.snapshot, tree, declarations[0], reader, digits[:], output[:], context.allocator)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again_covered, true)
	testing.expect_value(t, again, values[0])
	syntax.destroy_tree(&tree)
	source.destroy_snapshot(&bundle.snapshot)
	for &byte in digits {byte = 0}
	for &byte in output {byte = 0}
	for expected, i in ([?]string{"256", "3.0/2", "0+2.00000000000000000i"}) {
		text, format_error := semantic.retained_exact_format(checker, values[i], 36, output[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, text, expected)
	}
}
