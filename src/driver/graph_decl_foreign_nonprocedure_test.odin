package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_foreign_nonprocedure_constant and m3decl_foreign_nonprocedure_type.
@(test)
retained_foreign_nonprocedures_preserve_names_and_findings :: proc(t: ^testing.T) {
	cases := [?]struct {
		text: string,
		kinds: [3]semantic.Symbol_Kind,
		messages: [2]string,
		names: [2]string,
		count: int,
		procedure_type_note: bool,
	}{
		{
			"package p\nforeign { n :: 17; T :: struct {}; good: int }\n",
			{.Constant, .Type_Name, .Variable},
			{
				"Only procedures and variables are allowed to be in a foreign block, got basic literal",
				"Only procedures and variables are allowed to be in a foreign block, got struct type",
			}, {"n", "T"}, 2, false,
		},
		{
			"package p\nforeign { n :: (17); T :: (struct {}); good: int }\n",
			{.Constant, .Type_Name, .Variable},
			{
				"Only procedures and variables are allowed to be in a foreign block, got basic literal",
				"Only procedures and variables are allowed to be in a foreign block, got struct type",
			}, {"n", "T"}, 2, false,
		},
		{
			"package p\nforeign { n, f :: 17, proc() ---; good: int }\n",
			{.Constant, .Procedure, .Variable},
			{"Only procedures and variables are allowed to be in a foreign block, got basic literal", ""},
			{"n", ""}, 1, false,
		},
		{
			"package p\nforeign { P :: proc(); n :: 17; good: int }\n",
			{.Type_Name, .Constant, .Variable},
			{
				"Only procedures and variables are allowed to be in a foreign block, got procedure type",
				"Only procedures and variables are allowed to be in a foreign block, got basic literal",
			}, {"P", "n"}, 2, true,
		},
	}
	for example in cases {
		bundle := check_text("foreign_nonprocedure.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                    inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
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
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
		)
		if !testing.expect(t, collect_error == .None && collected.count == 3 && collected.uncovered == 0 &&
		                      pending.block_count == 1 && pending.member_count == 3) {return}
		for declaration, index in declarations {
			kind, kind_error := semantic.symbol_kind(artifact, declaration.symbol)
			testing.expect_value(t, kind_error, semantic.Error.None)
			testing.expect_value(t, kind, example.kinds[index])
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [4]diagnostic.Message
		notes: [4]string
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], diagnostics = &sink, description = default_check_description(),
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect(t, !valid && report.node_total > 0)
		if testing.expect_value(t, sink.message_count, example.count) {
			for index in 0..<example.count {
				testing.expect_value(t, messages[index].message, example.messages[index])
				testing.expect_value(t, messages[index].severity, diagnostic.Severity.Error)
				span := messages[index].primary
				testing.expect(t, span.file == 1 && example.text[int(span.start):int(span.end)] == example.names[index])
			}
			if example.procedure_type_note && testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], "\tDid you forget to append '---' to the procedure?")
			}
		}
		_, good_error := semantic.retained_foreign_entity_attributes(checker, declarations[2].symbol)
		testing.expect_value(t, good_error, semantic.Error.None)
		if example.kinds[1] == .Procedure {
			_, procedure_error := semantic.retained_foreign_entity_attributes(checker, declarations[1].symbol)
			testing.expect_value(t, procedure_error, semantic.Error.None)
		}
	}
}
