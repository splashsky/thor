package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_header_duplicate_type and m3generics_header_duplicate_value.
@(test)
retained_generic_header_reports_proven_duplicate_parameters :: proc(t: ^testing.T) {
	for text, index in ([?]string{
		"package p\nf :: proc(x: $T, y: $T) {}\n",
		"package p\nf :: (proc(x: $T, y: $T) {})\n",
		"package p\nf :: proc($N: int, $N: int) {}\n",
		"package p\nf :: (proc($N: int, $N: int) {})\n",
		"package p\nf :: proc(x: []$T, y: ^$T) {}\n",
		"package p\nf :: proc(x: $T, y: $T, z: missing) {}\n",
		"package p\nf :: proc(x: $T, y: T) {}\n",
		"package p\nf :: proc(x: $T, y: $T, z: $T) {}\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		declarations: [1]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 1) {
			semantic.destroy_retained_checker(&checker)
			semantic.destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			check_free(&bundle)
			return
		}
		testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
		messages: [2]diagnostic.Message
		labels: [2]diagnostic.Label
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		without_sink, without_error := semantic.retained_check_generic_header(input, declarations[0].symbol, &report)
		testing.expect_value(t, without_error, semantic.Error.None)
		testing.expect_value(t, without_sink, false)
		input.diagnostics = &sink
		reported, error := semantic.retained_check_generic_header(input, declarations[0].symbol, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, reported, index < 5)
		if index < 5 && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].code, "SEM001")
			expected := "Redeclaration of 'N' in this scope" if index == 2 || index == 3 else "Redeclaration of 'T' in this scope"
			testing.expect_value(t, messages[0].message, expected)
			first, second := -1, -1
			for byte, offset in text {
				if byte == '$' {
					if first < 0 {first = offset + 1} else {second = offset + 1; break}
				}
			}
			testing.expect_value(t, messages[0].primary.start, u64(second))
			testing.expect_value(t, messages[0].primary.end, u64(second))
			if testing.expect_value(t, len(messages[0].labels), 1) {
				testing.expect_value(t, messages[0].labels[0].span.start, u64(first))
			}
		} else if index >= 5 {
			testing.expect_value(t, sink.message_count, 0)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
