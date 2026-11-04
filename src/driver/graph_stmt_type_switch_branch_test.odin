package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_type_switch_resolves_branches_in_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {body, message: string, result: bool}{
		{"switch v in x {case: _ = v; break}", "", false},
		{"for {switch v in x {case: _ = v; continue}}", "", false},
		{"outer: for {switch v in x {case: _ = v; continue outer}}", "", false},
		{"outer: for {switch v in x {case: _ = v; break outer}}", "", false},
		{"outer: switch v in x {case: _ = v; break outer}", "", false},
		{"outer: switch v in x {case: _ = v; continue outer}", "Label 'outer' can only be used with 'break'", false},
		{"for {switch v in x {case: _ = v; break}}", "", true},
		{"outer: for {switch v in x {case: _ = v; continue outer}}", "", true},
		{"outer: for {switch v in x {case: _ = v; break outer}}", "Missing return statement at the end of the procedure 'f'", true},
	}) {
		prefix, suffix := "package p\nf :: proc(x: $T) {", "}\n"
		if example.result {prefix = "package p\nf :: proc(x: $T) -> T {"}
		storage := make([]u8, len(prefix) + len(example.body) + len(suffix))
		defer delete(storage)
		at := copy(storage, prefix)
		at += copy(storage[at:], example.body)
		copy(storage[at:], suffix)
		bundle := check_text("input.odin", string(storage), context.allocator, Build_Config{"windows", "amd64"},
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
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		any_symbol, lookup_error := semantic.lookup_name(artifact, universe, "any")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		any_type, type_error := semantic.symbol_type(artifact, any_symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		bindings := [?]semantic.Retained_Polymorphic_Binding{{name = "T", value = {mode = .Type, type = any_type}}}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			polymorphic_bindings = bindings[:],
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		if !testing.expectf(t, got == .None, "%q: got %v, first %v at %v", example.body, got, report.first_kind, report.first) {continue}
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			if example.result {
				testing.expect_value(t, messages[0].primary.start, u64(len(prefix) + len(example.body)))
				testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
			} else {
				for node, i in nodes {
					if node.kind != .Branch_Statement {continue}
					operator, _ := syntax.first_child(tree, syntax.Node_ID(i + 1))
					label, _ := syntax.next_sibling(tree, operator)
					if !testing.expect(t, label != 0) {break}
					testing.expect_value(t, messages[0].primary, nodes[int(label) - 1].span)
					break
				}
			}
		}
	}
}
