package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_constant_cast, cast_fraction_reject and transmute_untyped_reject.
@(test)
retained_constant_casts_and_auto_cast_hint :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na :: cast(i8)127\nb :: cast(f32)1\nc :: cast(bool)true\nd :: cast(int)1.5\ne :: auto_cast 7\nf :: transmute(i32)cast(i32)1\ng :: transmute(int)1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, _ := semantic.artifact_scope(artifact, universe, .Package)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	i8_type: semantic.Type_ID
	for node, i in nodes {
		if node.kind != .Cast_Expression && node.kind != .Unary_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if spelling == "cast(i32)1" {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		if spelling == "cast(int)1.5" {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			found += 1
			continue
		}
		if spelling == "transmute(int)1" {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Cannot transmute untyped expression: '1'")
				testing.expect_value(t, view.text[int(messages[0].primary.start):int(messages[0].primary.end)], "1")
			}
			without_sink := input
			without_sink.diagnostics = nil
			_, without_error := semantic.check_retained_expression(without_sink, &report)
			testing.expect_value(t, without_error, semantic.Error.Uncovered_Construct)
			found += 1
			continue
		}
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		basic, basic_error := semantic.type_info(artifact, value.type)
		testing.expect_value(t, basic_error, semantic.Error.None)
		expected: string
		switch spelling {
		case "cast(i8)127":
			testing.expect_value(t, basic.basic.typed, target.Basic_Kind.I8)
			i8_type = value.type
			expected = "127"
		case "cast(f32)1":
			testing.expect_value(t, basic.basic.typed, target.Basic_Kind.F32)
			expected = "1.00000000000000000"
		case "cast(bool)true":
			testing.expect_value(t, basic.basic.typed, target.Basic_Kind.Bool)
			expected = "true"
		case "transmute(i32)cast(i32)1":
			testing.expect_value(t, basic.basic.typed, target.Basic_Kind.I32)
			expected = "1"
		case "auto_cast 7":
			testing.expect(t, basic.basic.untyped == .Integer)
			if !testing.expect(t, i8_type != 0) {return}
			input.expected_type = i8_type
			value, error = semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, value.type, i8_type)
			input.expected_type = 0
			expected = "7"
		case:
			testing.expect(t, false)
		}
		testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
		buffer: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, expected)
		found += 1
	}
	testing.expect_value(t, found, 7)
}

// Reference: m3expr_cast_identity and m3expr_cast_identity_vet.
@(test)
retained_basic_identity_casts_keep_value_and_vet_boundaries :: proc(t: ^testing.T) {
	for tagged in ([?]bool{false, true}) {
		text := "package p\na :: cast(i8)cast(i8)127\nb :: cast(bool)cast(bool)true\nc :: cast(f32)cast(f32)1\nf :: proc(x: i8) { _ = cast(i8)x; _ = cast(i16)x; y: i8 = auto_cast x; _ = y }\n"
		if tagged {text = "#+vet cast\npackage p\na :: cast(i8)cast(i8)127\nb :: cast(bool)cast(bool)true\nc :: cast(f32)cast(f32)1\nf :: proc(x: i8) { _ = cast(i8)x; _ = cast(i16)x; y: i8 = auto_cast x; _ = y }\n"}
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
		description := default_check_description()
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
		i8_symbol, symbol_error := semantic.lookup_name(artifact, universe, "i8")
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		i8_type, type_error := semantic.symbol_type(artifact, i8_symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		x, x_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, i8_type, false, {})
		if !testing.expect_value(t, x_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Variable), semantic.Error.None) {return}
		view, view_error := source.view(bundle.snapshot)
		if !testing.expect_value(t, view_error, source.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = description, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		found := 0
		for node, i in nodes {
			if node.kind != .Cast_Expression && node.kind != .Unary_Expression {continue}
			spelling := view.text[int(node.span.start):int(node.span.end)]
			if spelling != "cast(i8)cast(i8)127" && spelling != "cast(bool)cast(bool)true" &&
			   spelling != "cast(f32)cast(f32)1" && spelling != "cast(i8)x" &&
			   spelling != "cast(i16)x" && spelling != "auto_cast x" {continue}
			input.node = syntax.Node_ID(i + 1)
			input.expected_type = i8_type if spelling == "auto_cast x" else 0
			report: semantic.Uncovered_Report
			value, error := semantic.check_retained_expression(input, &report)
			if tagged && spelling != "auto_cast x" && spelling != "cast(i16)x" {
				testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			} else if testing.expect_value(t, error, semantic.Error.None) {
				is_constant := spelling == "cast(i8)cast(i8)127" ||
				               spelling == "cast(bool)cast(bool)true" || spelling == "cast(f32)cast(f32)1"
				testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant if is_constant else semantic.Addressing_Mode.Value)
				info, info_error := semantic.type_info(artifact, value.type)
				testing.expect_value(t, info_error, semantic.Error.None)
				expected_type := target.Basic_Kind.I8
				if spelling == "cast(i16)x" {expected_type = .I16}
				if spelling == "cast(bool)cast(bool)true" {expected_type = .Bool}
				if spelling == "cast(f32)cast(f32)1" {expected_type = .F32}
				testing.expect_value(t, info.basic.typed, expected_type)
				testing.expect_value(t, value.symbol, semantic.Symbol_ID(0))
				testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
				if value.mode == .Constant {
					buffer: [32]u8
					formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
					testing.expect_value(t, format_error, semantic.Error.None)
					expected := "127"
					if spelling == "cast(bool)cast(bool)true" {expected = "true"}
					if spelling == "cast(f32)cast(f32)1" {expected = "1.00000000000000000"}
					testing.expect_value(t, formatted, expected)
				} else {
					testing.expect_value(t, value.exact, semantic.Exact_ID(0))
				}
			}
			if !tagged && spelling == "cast(i8)x" {
				input.options.vet = {.Cast}
				_, vet_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, vet_error, semantic.Error.Uncovered_Construct)
				input.options.vet = {}
			}
			if !tagged && spelling == "auto_cast x" {
				input.options.vet = {.Cast}
				_, vet_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, vet_error, semantic.Error.None)
				input.options.vet = {}
			}
			found += 1
		}
		testing.expect_value(t, found, 6)
	}
}
