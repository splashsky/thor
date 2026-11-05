package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_invalid_member_does_not_hide_neighbor :: proc(t: ^testing.T) {
	text := "package p\nforeign { @(unhandled) a, b: int; good: int }\n"
	bundle := check_text("foreign_uncovered.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [3]semantic.Collected_Declaration
	blocks: [1]semantic.Retained_Pending_Foreign_Block
	members: [3]semantic.Retained_Pending_Foreign_Member
	pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
	)
	if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 3) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
	}

	@(test)
	retained_foreign_members_retain_library_identity :: proc(t: ^testing.T) {
		text := "package p\nforeign import lib \"system:c\"\nforeign lib { x: int; f :: proc() --- }\n"
		bundle := check_text("foreign_library.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [3]semantic.Collected_Declaration
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [2]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		if !testing.expectf(t, collect_error == .None && pending.member_count == 2 && pending.block_count == 1,
			"error=%v declarations=%d blocks=%d members=%d", collect_error, collected.count, pending.block_count, pending.member_count) {return}
		for member in pending.members[:pending.member_count] {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, member.declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		if !testing.expect(t, valid && error == .None) {return}
		library, lookup_error := semantic.lookup_name(artifact, file, "lib")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		for member in pending.members[:pending.member_count] {
			facts, facts_error := semantic.retained_foreign_entity_attributes(checker, member.declaration.symbol)
			testing.expect(t, facts_error == .None && facts.library == library)
		}
	}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	messages: [2]diagnostic.Message
	notes: [2]string
	storage: [512]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
		declaration_files = files[:], text_reader = reader, diagnostics = &sink,
		description = default_check_description(), scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, !valid && error == .None && sink.message_count == 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].message, "Unknown attribute element name 'unhandled'")
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		span := messages[0].primary
		testing.expect(t, span.file == 1 && text[int(span.start):int(span.end)] == "unhandled")
		if testing.expect_value(t, len(messages[0].notes), 1) {
			testing.expect_value(t, messages[0].notes[0], "\tDid you forget to use the build flag '-ignore-unknown-attributes' or '-custom-attribute:unhandled'?")
		}
	}
	for declaration, index in declarations {
		_, facts_error := semantic.retained_foreign_entity_attributes(checker, declaration.symbol)
		testing.expect_value(t, facts_error, semantic.Error.None if index == 2 else .Unresolved)
	}
}
