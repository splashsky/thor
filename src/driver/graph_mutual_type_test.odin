package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_mutual_struct_types :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, a_pointer, b_pointer, covered: bool}{
		{"package p\nA :: struct{b: ^B}\nB :: struct{a: ^A}\n", true, true, true},
		{"package p\nA :: (struct{b: (^(B))})\nB :: (struct{a: (^(A))})\n", true, true, true},
		{"package p\nA :: struct{b: B}\nB :: struct{a: ^A}\n", false, true, true},
		{"package p\nA :: (struct{b: (^(B))})\nB :: (struct{a: (A)})\n", true, false, true},
		{"package p\nA :: struct{b: ^B, bad: Missing}\nB :: struct{a: ^A}\n", true, true, false},
		{"package p\nA :: struct{b: B, bad: Missing}\nB :: struct{a: A}\n", false, false, false},
		{"package p\nA :: struct{b: B, self: A}\nB :: struct{a: A}\n", false, false, false},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
		for declaration in declarations {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}}
		messages: [8]diagnostic.Message
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		first, first_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		second, second_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
		if example.covered {
			if testing.expect_value(t, first_error, semantic.Error.None) &&
			   testing.expect_value(t, second_error, semantic.Error.None) {
				testing.expect_value(t, first.mode, semantic.Addressing_Mode.Type)
				testing.expect_value(t, second.mode, semantic.Addressing_Mode.Type)
				for item in ([?]struct {owner, target: semantic.Type_ID, field: string, pointer: bool}{
					{first.type, second.type, "b", example.a_pointer},
					{second.type, first.type, "a", example.b_pointer},
				}) {
					named, _ := semantic.type_info(artifact, item.owner)
					base, _ := semantic.type_info(artifact, named.elem_a)
					field, field_error := semantic.lookup_name(artifact, base.members, item.field)
					testing.expect_value(t, field_error, semantic.Error.None)
					field_type, _ := semantic.symbol_type(artifact, field)
					if item.pointer {
						pointer, _ := semantic.type_info(artifact, field_type)
						testing.expect_value(t, pointer.kind, semantic.Type_Kind.Pointer)
						field_type = pointer.elem_a
					}
					testing.expect_value(t, field_type, item.target)
					size, _, size_error := semantic.type_extent(artifact, item.owner, input.description)
					testing.expect_value(t, size_error, semantic.Error.None)
					testing.expect_value(t, size, u64(8))
				}
			}
		} else {
			testing.expect_value(t, first_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, second_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			kind, kind_error := semantic.symbol_kind(artifact, declarations[1].symbol)
			testing.expect_value(t, kind_error, semantic.Error.None)
			testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
			_, retry_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, retry_error, semantic.Error.Uncovered_Construct)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
