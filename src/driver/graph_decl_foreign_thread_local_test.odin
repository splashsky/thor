package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_variable_thread_local_attribute :: proc(t: ^testing.T) {
	for example in ([?]struct {
		declaration, message: string,
		model: semantic.Retained_Foreign_Thread_Local,
		valid: bool,
		error: semantic.Error,
		notes: int,
	}{
		{"x: int", "", .None, true, .None, 0},
		{"@(thread_local) x: int", "", .Default, true, .None, 0},
		{"@(thread_local=\"globaldynamic\") x: int", "", .Global_Dynamic, true, .None, 0},
		{"@(thread_local=\"initialexec\") x: int", "", .Initial_Exec, true, .None, 0},
		{"@(thread_local=(\"local\" + \"exec\")) x: int", "", .Local_Exec, true, .None, 0},
		{"@(link_name=\"x\", thread_local) x: int", "", .Default, true, .None, 0},
		{"@(thread_local) x: int = 1", "A thread local variable declaration cannot have initialization values", .None, false, .None, 0},
		{"@(thread_local=1) x: int", "Expected either no value or a string for 'thread_local'", .None, false, .None, 0},
		{"@(thread_local=\"bad\") x: int", "Invalid thread local model 'bad'. Valid models:", .None, false, .None, 5},
		{"@(thread_local, thread_local) x: int", "Previous declaration of 'thread_local'", .Default, false, .None, 0},
		{"@(thread_local=missing) x: int", "", .None, false, .Uncovered_Construct, 0},
	}) {
		buffer := make([]u8, len("package p\nforeign { ") + len(example.declaration) + len(" }\n"), context.allocator)
		defer delete(buffer, context.allocator)
		at := copy(buffer, "package p\nforeign { ")
		at += copy(buffer[at:], example.declaration)
		copy(buffer[at:], " }\n")
		text := string(buffer)
		bundle := check_text("foreign_thread_local.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect(t, collect_error == .None && collected.count == 1) {return}
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		notes: [5]string
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration,
			snapshot = bundle.snapshot, declaration_files = files[:], diagnostics = &sink,
			text_reader = reader, number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		model, valid, error := semantic.retained_check_foreign_variable_thread_local(input, declarations[0].symbol, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, model, example.model)
		testing.expect_value(t, valid, example.valid)
		if example.message == "" {
			testing.expect(t, sink.message_count == 0 && sink.error_count == 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, len(messages[0].notes), example.notes)
			if example.notes == 5 {
				expected := [?]string{"\tdefault", "\tglobaldynamic", "\tlocaldynamic", "\tinitialexec", "\tlocalexec"}
				for note, i in expected {testing.expect_value(t, messages[0].notes[i], note)}
			}
			span := messages[0].primary
			testing.expect(t, span.file == 1 && span.end >= span.start + u64(len("thread_local")) &&
				text[int(span.start):int(span.start) + len("thread_local")] == "thread_local")
		}
	}
}
