package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: control_directive_reverse_enum and m3directive_reverse_enum_wrapped.
@(test)
retained_reverse_rejects_enum_types :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, is_enum: bool}{
		{"package p\nf :: proc() {#reverse for value in E {_ = value}}\n", true},
		{"package p\nf :: proc() {#reverse #no_bounds_check for value in (E) {_ = value}}\n", true},
		{"package p\nf :: proc() {#reverse for value in E {_ = value}}\n", false},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		wrapper, loop := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Control_Directive_Statement {wrapper = syntax.Node_ID(i + 1)}
			if node.kind == .Range_For_Statement {loop = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, wrapper != 0 && loop != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
		members, _ := semantic.artifact_scope(artifact, scope, .Block)
		integer, _ := semantic.artifact_integer(artifact, true, 64)
		type := integer
		if example.is_enum {
			enum_error: semantic.Error
			type, enum_error = semantic.artifact_enum(artifact, members, integer)
			if !testing.expect_value(t, enum_error, semantic.Error.None) {return}
		}
		_, symbol_error := semantic.artifact_symbol(artifact, "E", scope, .Type_Name, type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		messages: [1]diagnostic.Message
		buffer: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = wrapper, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		if example.is_enum && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, nodes[int(loop) - 1].span)
			testing.expect_value(t, messages[0].message, "#reverse for is not supported for enum types")
		} else if !example.is_enum {
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}

// Reference: control_directive_reverse_map and m3directive_reverse_map_wrapped.
@(test)
retained_reverse_rejects_checked_maps :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, pointer: bool}{
		{"package p\nf :: proc() {#reverse for key, value in values {_, _ = key, value}}\n", false},
		{"package p\nf :: proc() {#reverse #no_bounds_check for key, value in (values) {_, _ = key, value}}\n", false},
		{"package p\nf :: proc(values: ^map[int]int) {#reverse for key, value in values {_, _ = key, value}}\n", true},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		wrapper, loop := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Control_Directive_Statement {wrapper = syntax.Node_ID(i + 1)}
			if node.kind == .Range_For_Statement {loop = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, wrapper != 0 && loop != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
		integer, _ := semantic.artifact_integer(artifact, true, 64)
		map_type, map_error := semantic.artifact_map(artifact, integer, integer)
		if !testing.expect_value(t, map_error, semantic.Error.None) {return}
		if example.pointer {
			map_type, map_error = semantic.artifact_pointer(artifact, map_type)
			if !testing.expect_value(t, map_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, map_type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None) {return}
		messages: [1]diagnostic.Message
		buffer: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = wrapper, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, nodes[int(loop) - 1].span)
			testing.expect_value(t, messages[0].message, "#reverse for is not supported for map types, as maps are unordered")
		}
	}
}

// Reference: control_directive_reverse_range and m3directive_reverse_range_wrapped.
@(test)
retained_reverse_rejects_checked_ranges :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, count: int}{
		{"package p\nf :: proc() {#reverse for i in 0..<3 {_ = i}}\n",
		 "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments", 1},
		{"package p\nf :: proc() {#reverse #no_bounds_check for i in (0..<3) {_ = i}}\n",
		 "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments", 1},
		{"package p\nf :: proc() {#reverse for i in 4..<1 {_ = i}}\n", "Invalid interval range", 1},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		wrapper, loop := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Control_Directive_Statement {wrapper = syntax.Node_ID(i + 1)}
			if node.kind == .Range_For_Statement {loop = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, wrapper != 0 && loop != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		messages: [2]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = wrapper, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		if testing.expect_value(t, sink.message_count, example.count) {
			testing.expect_value(t, messages[0].message, example.message)
			if example.message != "Invalid interval range" {
				testing.expect_value(t, messages[0].primary, nodes[int(loop) - 1].span)
			}
		}
	}
}

@(test)
retained_for_nonboolean_condition_reports_reference_diagnostic :: proc(t: ^testing.T) {
	text := "package p\nmain :: proc() {for 1 {}}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	block, condition := syntax.Node_ID(0), syntax.Node_ID(0)
	for node, i in nodes {
		if block == 0 && node.kind == .Block_Statement {block = syntax.Node_ID(i + 1)}
		if node.kind == .Literal_Expression {condition = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, block != 0 && condition != 0) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	messages: [2]diagnostic.Message
	buffer: [128]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
		description = default_check_description(), diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Non-boolean condition in 'for' statement")
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, nodes[int(condition) - 1].span)
	}
	input.diagnostics = nil
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
}

@(test)
retained_for_fixed_array_binds_immutable_values_and_indices :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, vet: bool, error: semantic.Error, element_count: u64}{
		{"package p\niterate :: proc(values: [3]int) {for 1 == 1 {_ = values}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for (1 == 1) {_ = values}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in values {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for _ = 1; value, index in values {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for _ = 1; value, index in (values) do _, _ = value, index}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in 1..<4 {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in ((1)..=(4)) {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in 1.0..<4.0 {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in i32(1)..<4 {_ = value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in 1..<4 {value = 1}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in 1..<4 {_ = value}; _ = value}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in (values) {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for _, index in values {_ = index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for values in values {_ = values}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in values {for index in values {_, _ = value, index}}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, value in values {_ = value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for &value in values {_ = value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value, index in values {value = index}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in values {_ = &value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in values {_ = value}}\n", true, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in 1 {_ = value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for start := 0; value in values {_, _ = start, value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in values {local := value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {for value in values {_ = value}; _ = value}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {#reverse for value in values {_ = value}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {#reverse #no_bounds_check for value, index in (values) {_, _ = value, index}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3]int) {#reverse for value in 1 {_ = value}}\n", false, .Uncovered_Construct, 0},
		{"package p\niterate :: proc(values: [3]int) {#unroll for value in values {_ = value}}\n", false, .None, 0},
		{"package p\niterate :: proc(values: [3][32768]i64) {for value in values {_ = value}}\n", false, .None, 32768},
		{"package p\niterate :: proc(values: [3][32769]i64) {for value in values {_ = value}}\n", false, .None, 32769},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expectf(t, bundle.front_parsed != nil, "parse failed for %q", example.text) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		block := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Block_Statement {block = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, block != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
		element, type_error := semantic.artifact_integer(artifact, true, 64)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		if example.element_count != 0 {
			element, type_error = semantic.artifact_array(artifact, element, example.element_count)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		}
		array, array_error := semantic.artifact_array(artifact, element, 3)
		if !testing.expect_value(t, array_error, semantic.Error.None) {return}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, array, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		if example.vet {input.options.vet = {.Unused_Variables}}
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
	}
}
