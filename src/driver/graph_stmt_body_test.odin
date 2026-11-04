package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_procedure_body_dispatches_general_statements :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, count: int, error: semantic.Error}{
		{"package p\nmain :: proc() {}\n", "", 0, .None},
		{"package p\nmain :: proc() {_ = 1}\n", "", 0, .None},
		{"package p\nmain :: proc() {if (1 == 1) {_ = 1} else {_ = 2}}\n", "", 0, .None},
		{"package p\nmain :: proc() {if 1 == 1 {x := 1}}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {if (1 == 1) {x := 1; _ = 2}}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {switch {case: _ = 1}}\n", "", 0, .None},
		{"package p\nwhen true {shadow :: 2}\nmain :: proc() {shadow := 1; _ = shadow}\n", "", 0, .None},
		{"package p\nmain :: proc() {defer {return missing(); return}}\n", "'return' cannot be used within a defer statement", 2, .None},
		{"package p\nmain :: proc() {return; _ = 1}\n", "Statements after this 'return' are never executed", 1, .None},
		{"package p\nmain :: proc() {if 1 {_ = 1} else {_ = 2}}\n", "Non-boolean condition in 'if' statement", 1, .None},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {bool}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() {missing()}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc(value: int) {}\n", "", 0, .Uncovered_Construct},
		{"package p\nmain :: proc() -> int {}\n", "", 0, .Uncovered_Construct},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, procedure != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [4]diagnostic.Message
		text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
		if testing.expect_value(t, sink.message_count, example.count) && example.count > 0 {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		}
		if example.text == "package p\nmain :: proc() {}\n" {
			files[0].scope = universe
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
			files[0].scope = file
			wrong_type, wrong_error := semantic.artifact_integer(artifact, true, 64)
			if !testing.expect_value(t, wrong_error, semantic.Error.None) {return}
			if !testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[0].symbol, wrong_type), semantic.Error.None) {return}
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
		}
		input.retention_owner = 0
		testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
	}
}
