package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_invalid_members and m3generics_group_parenthesized_members.
@(test)
retained_generic_group_reports_proven_invalid_members :: proc(t: ^testing.T) {
	for text, index in ([?]string{
		"package p\nf :: proc{int, 1}\n",
		"package p\nf :: (proc{int, 1})\n",
		"package p\nf :: proc{(int), (1)}\n",
		"package p\nf :: proc{int, unknown}\n",
		"package p\nf :: proc{int where false, int}\n",
		"package p\nf :: proc{int, _}\n",
		"package p\nf :: proc{-1, proc(){}}\n",
		"package p\nf :: (proc{-1, proc(){}})\n",
		"package p\n@(unknown) f :: proc{int, 1}\n",
		"package p\n@(unknown) f :: (proc{int, 1})\n",
		"package p\n@(tag=\"x\") f :: proc{int, 1}\n",
		"package p\n@(tag=\"x\") f :: (proc{int, 1})\n",
		"package p\nf :: proc{true, 1}\n",
		"package p\nf :: (proc{true, 1})\n",
		"package p\nf :: proc{len, 1}\n",
		"package p\nf :: (proc{len, 1})\n",
		"package p\nf :: proc{int where false, int where true, 1}\n",
		"package p\nf :: (proc{int where false, int where true, 1})\n",
		"package p\nf :: proc{int where false}\n",
		"package p\nf :: (proc{int where false})\n",
		"package p\nf :: proc{1 + 2, foo()}\n",
		"package p\nf :: (proc{1 + 2, foo()})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		group := syntax.Node_ID(0)
		for node, i in nodes {if node.kind == .Procedure_Group {group = syntax.Node_ID(i + 1)}}
		node, _ := syntax.node(tree, group)
		expression := group
		if node.parent != 0 {
			parent, _ := syntax.node(tree, node.parent)
			if parent.kind == .Parenthesized_Expression {expression = node.parent}
		}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 1) {
			semantic.destroy_retained_checker(&checker)
			semantic.destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			check_free(&bundle)
			return
		}
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
		messages: [2]diagnostic.Message
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = expression, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, diagnostics = &sink, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		_, ordinary_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, ordinary_error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		input.diagnostics = nil
		_, without_sink := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
		if index < 3 || index == 6 || index == 7 || index >= 10 && index < 18 || index >= 20 {
			short_messages: [1]diagnostic.Message
			short_text: [1024]u8
			short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
			input.diagnostics = &short_sink
			_, short_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, short_error, semantic.Error.Exhausted)
			testing.expect_value(t, short_sink.message_count, 0)
			short_text = {}
			text_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = short_text[:40]}
			input.diagnostics = &text_sink
			_, text_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, text_error, semantic.Error.Exhausted)
			testing.expect_value(t, text_sink.message_count, 0)
			testing.expect_value(t, text_sink.text_count, 0)
		}
		input.diagnostics = &sink
		value, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if index == 4 {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, messages[0].message, "Expected a procedure entity")
		} else if index >= 3 && index <= 5 || index == 8 || index == 9 || index == 18 || index == 19 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, error, semantic.Error.None) &&
		          testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid) &&
		          testing.expect_value(t, sink.message_count, 2) {
			first := "Expected a procedure entity"
			second := "Expected a valid entity name in procedure group, got basic literal"
			if index == 2 {
				first = "Expected a valid entity name in procedure group, got parentheses expression"
				second = first
			}
			if index == 6 || index == 7 {
				first = "Expected a valid entity name in procedure group, got unary expression"
				second = "Expected a valid entity name in procedure group, got procedure literal"
			}
			if index >= 20 {
				first = "Expected a valid entity name in procedure group, got binary expression"
				second = "Expected a valid entity name in procedure group, got call expression"
			}
			testing.expect_value(t, messages[0].code, "SEM063")
			testing.expect_value(t, messages[0].message, first)
			testing.expect_value(t, messages[1].message, second)
			testing.expect(t, messages[0].primary.start < messages[1].primary.start)
			if index == 0 || index == 2 {
				output: [1024]u8
				size, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:])
				testing.expect_value(t, render_error, diagnostic.Render_Error.None)
				expected := "input.odin(2:11) Error: Expected a procedure entity \n\tf :: proc{int, 1} \n\t          ^~^ \n"
				if index == 2 {
					expected = "input.odin(2:11) Error: Expected a valid entity name in procedure group, got parentheses expression \n\tf :: proc{(int), (1)} \n\t          ^~~~^ \n"
				}
				testing.expect_value(t, string(output[:size]), expected)
			}
			if index == 6 {
				output: [1024]u8
				size, render_error := diagnostic.render_reference_text(messages[1], bundle.snapshot, false, true, output[:])
				testing.expect_value(t, render_error, diagnostic.Render_Error.None)
				expected := "input.odin(2:15) Error: Expected a valid entity name in procedure group, got procedure literal \n\tf :: proc{-1, proc(){}} \n\t              ^~~~~~~^ \n"
				testing.expect_value(t, string(output[:size]), expected)
			}
			_, repeat_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, repeat_error, semantic.Error.None)
			testing.expect_value(t, sink.message_count, 2)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
