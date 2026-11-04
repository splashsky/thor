package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_procedure_body_checks_tuple_return_counts :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, start, end: u64, count: int, use_any: bool}{
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T, T) {_ = x; return pair()}\n", "Expected 3 return values, got 2", 87, 100, 1, false},
		{"package p\nf :: proc(x: $T, triple: proc \"contextless\" () -> (T, T, T)) -> (T, T) {_ = x; return triple()}\n", "Expected 2 return values, got 3", 89, 104, 1, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> T {_ = x; return (pair())}\n", "Expected 1 return values, got 2", 79, 94, 1, false},
		{"package p\nf :: proc(x: $T, y: $U, pair: proc \"contextless\" () -> (T, T)) -> (U, U) {_, _ = x, y; return pair()}\n", "", 0, 0, 0, true},
		{"package p\nf :: proc(x: $T, y: $U, pair: proc \"contextless\" () -> (T, T)) -> (U, T) {_, _ = x, y; return (pair())}\n", "", 0, 0, 0, true},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T, T) {return x, pair()}\n", "", 0, 0, 0, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T, T) {return (pair()), x}\n", "", 0, 0, 0, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T) {return x, pair()}\n", "Expected 2 return values, got 3", 0, 0, 1, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T) {return pair(), x}\n", "Expected 2 return values, got 3", 0, 0, 1, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) -> (T, T, T, T) {return (pair()), x}\n", "Expected 4 return values, got 3", 0, 0, 1, false},
		{"package p\nf :: proc(x: $T, pair: proc \"contextless\" () -> (T, T)) {return (pair()), x}\n", "No return values expected", 74, 82, 1, false},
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
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		messages: [4]diagnostic.Message
		labels: [4]diagnostic.Label
		notes: [4]string
		text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
		integer_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		integer, type_error := semantic.symbol_type(artifact, integer_symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		any_symbol, any_error := semantic.lookup_name(artifact, universe, "any")
		if !testing.expect_value(t, any_error, semantic.Error.None) {return}
		any_type, any_type_error := semantic.symbol_type(artifact, any_symbol)
		if !testing.expect_value(t, any_type_error, semantic.Error.None) {return}
		bindings := [?]semantic.Retained_Polymorphic_Binding{
			{name = "T", value = {mode = .Type, type = integer}},
			{name = "U", value = {mode = .Type, type = any_type}},
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			polymorphic_bindings = bindings[:2] if example.use_any else bindings[:1],
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		if !testing.expectf(t, got == .None, "%q: got %v, first %v at %v", example.text, got, report.first_kind, report.first) {continue}
		if testing.expect_value(t, sink.message_count, example.count) && example.count > 0 {
			testing.expect_value(t, messages[0].message, example.message)
			if example.start != 0 {
				testing.expect_value(t, messages[0].primary.start, example.start)
				testing.expect_value(t, messages[0].primary.end, example.end)
			} else {
				for node in nodes {
					if node.kind == .Return_Statement {testing.expect_value(t, messages[0].primary, node.span); break}
				}
			}
		}
	}
}
