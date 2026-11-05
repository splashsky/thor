package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3cross_record_where_merge and its wrapped form.
@(test)
retained_record_where_combines_distinct_instances :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "package p\nBox :: struct(T: typeid) where false {value: T}\na :: Box(int)\nb :: Box(i32)\nc :: Box(int)\n"
		if wrapped {
			text = "package p\nBox :: (struct(T: typeid) where (false) {value: T})\na :: (Box)((int))\nb :: (Box)((i32))\nc :: (Box)((int))\n"
		}
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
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
		declarations: [4]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 4) {return}
		for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = number_reader, text_reader = reader}}
		messages: [2]diagnostic.Message
		notes: [32]string
		storage: [4096]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			diagnostics = &sink, number_reader = number_reader, text_reader = reader,
		}
		report: semantic.Uncovered_Report
		calls := 0
		for node, index in nodes {
			if node.kind != .Call_Expression {continue}
			input.node = syntax.Node_ID(index + 1)
			value, error := semantic.check_retained_expression(input, &report)
			testing.expectf(t, error == .None, "wrapped=%v call=%v: %v at %v", wrapped, calls, error, report.first_kind)
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			calls += 1
		}
		testing.expect_value(t, calls, 3)
		testing.expect_value(t, sink.error_count, 2)
		if testing.expect_value(t, sink.message_count, 1) && testing.expect_value(t, len(messages[0].notes), 9) {
			testing.expect_value(t, messages[0].notes[2], "\t\tT :: int;")
			testing.expect_value(t, messages[0].notes[7], "\t\tT :: i32;")
			output: [4096]u8
			count, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:])
			testing.expect_value(t, render_error, diagnostic.Render_Error.None)
			if !wrapped {
				expected := "input.odin(2:32) Error: 'where' clause evaluated to false: \n\tfalse \n\tBox :: struct(T: typeid) where false {value: T} \n\t                               ^~~~^ \n \n\tWith the following definitions: \n\t\tT :: int; \ninput.odin(2:8) at caller location \n\t                               ^~~~^ \n \n\tWith the following definitions: \n\t\tT :: i32; \ninput.odin(2:8) at caller location \n"
				testing.expect_value(t, string(output[:count]), expected)
				records := [?]diagnostic.Reference_Record{{message = messages[0], snapshot = bundle.snapshot}}
				json_count, json_error := diagnostic.render_reference_json(records[:], output[:])
				testing.expect_value(t, json_error, diagnostic.Render_Error.None)
				expected_json := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"input.odin\",\n\t\t\t\t\"offset\": 41,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 32,\n\t\t\t\t\"end_column\": 37\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"'where' clause evaluated to false:\",\n\t\t\t\t\"\\tfalse\",\n\t\t\t\t\"\",\n\t\t\t\t\"\\tWith the following definitions:\",\n\t\t\t\t\"\\t\\tT :: int;\",\n\t\t\t\t\"input.odin(2:8) at caller location\",\n\t\t\t\t\"\\tfalse\",\n\t\t\t\t\"\",\n\t\t\t\t\"\\tWith the following definitions:\",\n\t\t\t\t\"\\t\\tT :: i32;\",\n\t\t\t\t\"input.odin(2:8) at caller location\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
				testing.expect_value(t, string(output[:json_count]), expected_json)
			}
		}
	}
}
