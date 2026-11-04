package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3directive_hash and m3directive_hash_wrapped.
@(test)
retained_hash_uses_exact_input_bytes :: proc(t: ^testing.T) {
	text := "package p\nf :: proc() {\n" +
		"    _ = #hash(\"A\\x00B\\n\", \"adler32\")\n" +
		"    _ = #hash((\"A\\x00B\\n\"), (\"crc32\"))\n" +
		"    _ = #hash(\"A\\x00B\\n\", \"fnv32\")\n" +
		"    _ = #hash(\"A\\x00B\\n\", \"fnv32a\")\n" +
		"    _ = #hash(\"A\\x00B\\n\", \"fnv64\")\n" +
		"    _ = #hash(\"A\\x00B\\n\", \"fnv64a\")\n" +
		"    _ = #hash(\"\", \"crc32\")\n" +
		"    _ = #hash(\"é\\xff\", \"fnv64a\")\n" +
		"    _ = #hash(\"x\", \"murmur32\")\n" +
		"    _ = #hash()\n" +
		"    _ = #hash(\"x\", 123)\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	scope, _ := semantic.artifact_scope(artifact, 0, .Package)
	messages: [1]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	expected := [?]string{
		"26607758", "544613597", "73168430", "3271395912", "1881653065487350382",
		"12445168210515727976", "0", "6911934833241139610",
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		sink.message_count, sink.text_count = 0, 0
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if found < len(expected) {
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			buffer: [32]u8
			value, format_error := semantic.retained_exact_format(checker, operand.exact, 32, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, value, expected[found])
		} else if found == len(expected) {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		} else {
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			message := "'#hash' expects 2 argument, got 0" if found == 9 else "'#hash' expected a constant string, got untyped string"
			testing.expect_value(t, messages[0].message, message)
		}
		found += 1
	}
	testing.expect_value(t, found, len(expected) + 3)
}
