package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_constant_attributes, m3decl_constant_custom_attribute.
@(test)
retained_constant_attributes_match_reference :: proc(t: ^testing.T) {
	text := "package p\n@(marker = undefined, strange, strange, require)\nvalue :: 1\n"
	bundle := check_text("attributes.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	attribute: syntax.Node_ID
	for node, i in nodes {
		if node.kind == .Attributed_Declaration {attribute = syntax.Node_ID(i + 1); break}
	}

	@(test)
	retained_attributed_collection_rejects_mixed_private_visibility :: proc(t: ^testing.T) {
		text := "package p\n@(private = \"file\", marker)\nvalue :: 1\n"
		bundle := check_text("private.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [1]semantic.Collected_Declaration
		result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, result.count, 0)
		testing.expect_value(t, result.uncovered, 1)
		testing.expect_value(t, result.first_kind, syntax.Kind.Attributed_Declaration)
		_, lookup_error := semantic.lookup_name(artifact, pkg, "value")
		testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
	}

	@(test)
	retained_attributed_overflow_does_not_drop_attribute_findings :: proc(t: ^testing.T) {
		text := "package p\n@(strange) value : u8 : 256\n"
		bundle := check_text("overflow.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{
			{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
		}
		messages: [2]diagnostic.Message
		notes: [2]string
		message_text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = message_text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration,
			snapshot = bundle.snapshot, description = default_check_description(),
			declaration_files = files[:], diagnostics = &sink, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		_, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		testing.expect_value(t, report.node_total, u64(1))
	}
	if !testing.expect(t, attribute != 0) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	custom := [?]string{"marker"}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = attribute, snapshot = bundle.snapshot,
		options = {custom_attributes = custom[:]}, scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	short_messages: [2]diagnostic.Message
	short_notes: [1]string
	short_text: [512]u8
	short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], notes = short_notes[:], text = short_text[:]}
	input.diagnostics = &short_sink
	_, short_error := semantic.retained_check_constant_attributes(input, &report)
	testing.expect_value(t, short_error, semantic.Error.Exhausted)
	testing.expect_value(t, short_sink.message_count, 0)
	testing.expect_value(t, short_sink.note_count, 0)
	testing.expect_value(t, short_sink.text_count, 0)
	messages: [3]diagnostic.Message
	notes: [1]string
	message_text: [512]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = message_text[:]}
	input.diagnostics = &sink
	valid, error := semantic.retained_check_constant_attributes(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect(t, !valid) ||
	   !testing.expect_value(t, sink.message_count, 3) {return}
	expected := [?]struct {message: string, span: source.Span}{
		{"Unknown attribute element name 'strange'", {1, 32, 39}},
		{"Previous declaration of 'strange'", {1, 41, 48}},
		{"@(require) is not supported for compile time constant value declarations", {1, 50, 57}},
	}
	for want, i in expected {
		testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[i].message, want.message)
		testing.expect_value(t, messages[i].primary, want.span)
	}
	if testing.expect_value(t, len(messages[0].notes), 1) {
		testing.expect_value(t, messages[0].notes[0], "\tDid you forget to use the build flag '-ignore-unknown-attributes' or '-custom-attribute:strange'?")
	}
	collected_items: [2]semantic.Collected_Declaration
	collection, collection_error := semantic.collect_retained_file_declarations(
		artifact, pkg, file, bundle.snapshot, tree, collected_items[:],
	)
	if !testing.expect_value(t, collection_error, semantic.Error.None) ||
	   !testing.expect_value(t, collection.count, 1) ||
	   !testing.expect_value(t, collection.uncovered, 0) {return}
	collected := collected_items[0]
	symbol := collected.symbol
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, collected), semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
	}
	input.description = default_check_description()
	input.declaration_files = files[:]
	sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
	operand, resolution_error := semantic.retained_resolve_declaration(input, symbol, &report)
	testing.expect_value(t, resolution_error, semantic.Error.None)
	testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
	testing.expect_value(t, sink.message_count, 3)
	_, repeated_error := semantic.retained_resolve_declaration(input, symbol, &report)
	testing.expect_value(t, repeated_error, semantic.Error.None)
	testing.expect_value(t, sink.message_count, 3)
	input.diagnostics = nil
	_, without_sink_error := semantic.retained_resolve_declaration(input, symbol, &report)
	testing.expect_value(t, without_sink_error, semantic.Error.Uncovered_Construct)
	good_text := "package p\n@(marker = undefined)\nvalue :: 1\n"
	good := check_text("custom.odin", good_text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&good)
	if !testing.expect(t, good.front_parsed != nil) {return}
	good_nodes := (^Parsed_Unit_Data)(good.front_parsed).file_nodes
	good_tree, good_tree_error := syntax.create_tree(good.snapshot, good.front_input[:good.front_input_count], good_nodes, context.allocator)
	if !testing.expect_value(t, good_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&good_tree)
	good_attribute: syntax.Node_ID
	for node, i in good_nodes {
		if node.kind == .Attributed_Declaration {good_attribute = syntax.Node_ID(i + 1); break}
	}
	if !testing.expect(t, good_attribute != 0) {return}
	input.tree, input.node, input.snapshot, input.diagnostics = good_tree, good_attribute, good.snapshot, nil
	valid, error = semantic.retained_check_constant_attributes(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect(t, valid)
	mixed_text := "package p\n@(strange, tag) value :: 1\n"
	mixed := check_text("mixed.odin", mixed_text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&mixed)
	if !testing.expect(t, mixed.front_parsed != nil) {return}
	mixed_nodes := (^Parsed_Unit_Data)(mixed.front_parsed).file_nodes
	mixed_tree, mixed_tree_error := syntax.create_tree(mixed.snapshot, mixed.front_input[:mixed.front_input_count], mixed_nodes, context.allocator)
	if !testing.expect_value(t, mixed_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&mixed_tree)
	mixed_attribute: syntax.Node_ID
	for node, i in mixed_nodes {
		if node.kind == .Attributed_Declaration {mixed_attribute = syntax.Node_ID(i + 1); break}
	}
	if !testing.expect(t, mixed_attribute != 0) {return}
	input.tree, input.node, input.snapshot, input.diagnostics = mixed_tree, mixed_attribute, mixed.snapshot, &sink
	sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
	_, mixed_error := semantic.retained_check_constant_attributes(input, &report)
	testing.expect_value(t, mixed_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, sink.note_count, 0)
	testing.expect_value(t, sink.text_count, 0)
}
