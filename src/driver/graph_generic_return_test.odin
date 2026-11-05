package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_return_undeclared.
@(test)
retained_generic_header_rejects_undeclared_return_name :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, reported: bool, message, note: string}{
		{"package main\nf :: proc(x: $T) -> $U {for {}}\nmain :: proc() {}\n", true, "Undeclared polymorphic parameter 'U' in return type", ""},
		{"package main\nf :: proc(x: $T) -> $T {for {}}\nmain :: proc() {}\n", true, "Undeclared polymorphic parameter 'T' in return type", "\tat input.odin(2:15)"},
		{"package main\nf :: proc(x: $T) -> $U {return 1}\nmain :: proc() {}\n", false, "", ""},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, _ := semantic.create_artifact(context.allocator)
		defer semantic.destroy_artifact(&artifact)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
		testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [1]diagnostic.Message
		notes: [1]string
		storage: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		reported, error := semantic.retained_check_generic_header(input, declarations[0].symbol, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, reported, example.reported)
		if example.reported && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary.start, u64(34))
			testing.expect_value(t, messages[0].message, example.message)
			if example.note == "" {
				testing.expect_value(t, len(messages[0].notes), 0)
			} else if testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], example.note)
			}
		}
	}
}
