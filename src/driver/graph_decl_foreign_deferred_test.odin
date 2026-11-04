package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_block_registers_checked_deferred_target :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		kind: semantic.Retained_Foreign_Deferred_Kind,
		error: semantic.Error,
	}{
		{"foreign { target :: proc() ---; @(deferred_none=target) start :: proc()->int --- }", .No_Arguments, .None},
		{"foreign { target :: proc() ---; @(deferred_none=(target)) start :: proc()->int --- }", .No_Arguments, .None},
		{"foreign { target :: proc(int) ---; @(deferred_in=target) start :: proc(x: int) --- }", .Inputs, .None},
		{"foreign { target :: proc(^int) ---; @(deferred_in_by_ptr=target) start :: proc(x: int) --- }", .Inputs_By_Pointer, .None},
		{"foreign { target :: proc(int) ---; @(deferred_out=target) start :: proc()->int --- }", .Outputs, .None},
		{"foreign { target :: proc(bool) ---; @(deferred_in=target) start :: proc(x: int) --- }", .Inputs, .Uncovered_Construct},
	}) {
		buffer := make([]u8, len("package p\n") + len(example.text) + 1, context.allocator)
		defer delete(buffer, context.allocator)
		at := copy(buffer, "package p\n")
		at += copy(buffer[at:], example.text)
		copy(buffer[at:], "\n")
		text := string(buffer)
		bundle := check_text("foreign_deferred.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [2]semantic.Collected_Declaration
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [2]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 2) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		testing.expectf(t, error == example.error && valid == (example.error == .None), "%s: valid=%v error=%v", example.text, valid, error)
		if error != .None {continue}
		facts, facts_error := semantic.retained_foreign_entity_attributes(checker, declarations[1].symbol)
		testing.expect(t, facts_error == .None && facts.deferred_kind == example.kind &&
			facts.deferred_procedure == declarations[0].symbol)
	}
}
