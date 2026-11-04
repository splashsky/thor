package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_procedure_body_checks_range_loop_scopes :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error, message: string, start, uncovered_start: u64, is_set, has_other: bool}{
		{"package p\nf :: proc(bits: $T, index: $U) {for value, index in bits {_, _ = value, index}}\n",
		 .None, "Expected a maximum of 1 identifier, got 2", 53, 0, true, true},
		{"package p\nf :: proc(bits: $T) {for value, index in bits {_, _ = value, index}}\n",
		 .None, "Expected a maximum of 1 identifier, got 2", 42, 0, true, false},
		{"package p\nf :: proc(values: $T, other: $U) {for _ = other; value in values {_ = value}}\n",
		 .None, "", 0, 0, false, true},
		{"package p\nf :: proc(values: $T, other: $U) {for _ = other; value in values {_ = value}; _ = value}\n",
		 .None, "Undeclared name: value", 92, 0, false, true},
		{"package p\nf :: proc(values: $T) {for local := 1; value in values {_, _ = local, value}}\n",
		 .None, "", 0, 0, false, false},
		{"package p\nf :: proc(values: $T) {for key, &value in values {_ = key; value = value + 1}}\n",
		 .None, "", 0, 0, false, false},
		{"package p\nf :: proc(values: $T) {for &value, index in values {value = value + index}}\n",
		 .None, "", 0, 0, false, false},
		{"package p\nf :: proc(values: $T) {#reverse for &value in values {value = value + 1}}\n",
		 .None, "", 0, 0, false, false},
		{"package p\nf :: proc(values: $T) {for value, &index in values {_, _ = value, index}}\n",
		 .Uncovered_Construct, "", 0, 0, false, false},
		{"package p\nf :: proc(values: $T) {for &value in values {value = value + 1}; _ = value}\n",
		 .None, "Undeclared name: value", 79, 0, false, false},
	}) {
		suffix := "S :: bit_set[0..<4]\n"
		storage := make([]u8, len(example.text) + len(suffix))
		defer delete(storage)
		offset := copy(storage, example.text)
		copy(storage[offset:], suffix)
		bundle := check_text("input.odin", string(storage), context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure, bit_set_node := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1)}
			if node.kind == .Bit_Set_Type {bit_set_node = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, procedure != 0 && bit_set_node != 0) {return}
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
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		messages: [4]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		integer_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		integer, integer_error := semantic.symbol_type(artifact, integer_symbol)
		if !testing.expect_value(t, integer_error, semantic.Error.None) {return}
		bound_type: semantic.Type_ID
		bound_error: semantic.Error
		if example.is_set {
			type_input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = bit_set_node, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}
			report: semantic.Uncovered_Report
			operand: semantic.Retained_Operand
			operand, bound_error = semantic.check_retained_expression(type_input, &report)
			bound_type = operand.type
		} else if example.text == "package p\nf :: proc(values: $T) {for key, &value in values {_ = key; value = value + 1}}\n" {
			bound_type, bound_error = semantic.artifact_map(artifact, integer, integer)
		} else {
			bound_type, bound_error = semantic.artifact_slice(artifact, integer)
		}
		if !testing.expect_value(t, bound_error, semantic.Error.None) {return}
		bindings := [?]semantic.Retained_Polymorphic_Binding{
			{name = "T", value = {mode = .Type, type = bound_type}},
			{name = "U", value = {mode = .Type, type = integer}},
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			polymorphic_bindings = bindings[:2] if example.has_other else bindings[:1],
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (first %v at %v)", example.text, got, example.error, report.first_kind, report.first)
		if example.uncovered_start != 0 {
			testing.expect_value(t, report.first.start, example.uncovered_start)
		}
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 2 if example.is_set && !example.has_other else 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary.start, example.start)
			testing.expect_value(t, messages[0].primary.end, example.start + u64(len("index")))
			if example.is_set && !example.has_other {
				testing.expect_value(t, messages[1].message, "Undeclared name: index")
				testing.expect_value(t, messages[1].primary.start, u64(71))
				testing.expect_value(t, messages[1].primary.end, u64(76))
			}
		}
	}
}
