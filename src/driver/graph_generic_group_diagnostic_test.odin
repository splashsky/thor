package driver

import "../diagnostic"
import "../literal"
import "../semantic"
import "../syntax"
import "core:testing"

@(private="package")
Retained_Group_Number_Reader :: struct {
	bundle: ^Check_Bundle,
	count: int,
}

@(private="package")
retained_group_count_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, semantic.Error) {
	reader := (^Retained_Group_Number_Reader)(user_data)
	reader.count += 1
	return graph_decode_number_literal(reader.bundle, token, output)
}

// Reference: m3generics_group_no_arguments and m3generics_group_ambiguous_int.
@(test)
retained_generic_group_reports_failure_candidates :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, notes: [5]string, note_count: int}{
		{
			"package p\na :: proc(x: int) {}\nlonger :: proc(y: i32, z: bool) {}\ng :: proc{a, longer}\nu :: proc(){g()}\n",
			"No procedures or ambiguous call for procedure group 'g' that match with the given arguments",
			{"\tNo given arguments", "Did you mean one of the following overloads?", "\tp.a      :: proc(x: int)          at input.odin(2:1)", "\tp.longer :: proc(y: i32, z: bool) at input.odin(3:1)", ""}, 4,
		},
		{
			"package p\na :: (proc(x: int) {})\nlonger :: (proc(y: i32, z: bool) {})\ng :: (proc{a, longer})\nu :: proc(){(g)()}\n",
			"No procedures or ambiguous call for procedure group '(g)' that match with the given arguments",
			{"\tNo given arguments", "Did you mean one of the following overloads?", "\tp.a      :: proc(x: int)          at input.odin(2:1)", "\tp.longer :: proc(y: i32, z: bool) at input.odin(3:1)", ""}, 4,
		},
		{
			"package p\na :: proc(x: i32) {}\nb :: proc(x: u32) {}\ng :: proc{a, b}\nu :: proc(){g(1)}\n",
			"Ambiguous procedure group call 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • untyped integer", "\ta :: proc(x: i32) at input.odin(2:1)", "\tb :: proc(x: u32) at input.odin(3:1)", ""}, 4,
		},
		{
			"package p\na :: (proc(x: i32) {})\nb :: (proc(x: u32) {})\ng :: (proc{a, b})\nu :: proc(){(g)((1))}\n",
			"Ambiguous procedure group call '(g)' that match with the given arguments",
			{"\tGiven argument types:", "\t • untyped integer", "\ta :: proc(x: i32) at input.odin(2:1)", "\tb :: proc(x: u32) at input.odin(3:1)", ""}, 4,
		},
		{
			"package p\na :: proc() {}\nb :: proc(x: int, y: int) {}\ng :: proc{a, b}\nu :: proc(){g(1)}\n",
			"No procedures or ambiguous call for procedure group 'g' that match with the given arguments",
			{"\tGiven argument types:", "\t • untyped integer", "Did you mean one of the following overloads?", "\tp.a :: proc()               at input.odin(2:1)", "\tp.b :: proc(x: int, y: int) at input.odin(3:1)"}, 5,
		},
		{
			"package p\na :: (proc() {})\nb :: (proc(x: int, y: int) {})\ng :: (proc{a, b})\nu :: proc(){(g)((1))}\n",
			"No procedures or ambiguous call for procedure group '(g)' that match with the given arguments",
			{"\tGiven argument types:", "\t • untyped integer", "Did you mean one of the following overloads?", "\tp.a :: proc()               at input.odin(2:1)", "\tp.b :: proc(x: int, y: int) at input.odin(3:1)"}, 5,
		},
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
		declarations: [4]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 4) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			paths := [?]semantic.Retained_Source_Location_File{{file = 1, path = "input.odin"}}
			messages: [2]diagnostic.Message
			notes: [8]string
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], source_location_files = paths[:], diagnostics = &sink, number_reader = number_reader,
			}

			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			for declaration in declarations[:2] {
				input.node, input.retention_owner = declaration.declaration, declaration.symbol
				signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declaration.symbol, &report)
				testing.expect_value(t, signature_error, semantic.Error.None)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declaration.symbol, signature), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declaration.symbol, .Value), semantic.Error.None)
			}
			input.node, input.retention_owner = declarations[2].declaration, 0
			_, group_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
			testing.expect_value(t, group_error, semantic.Error.None)
			for node, index in nodes {if node.kind == .Call_Expression {input.node = syntax.Node_ID(index + 1); break}}
			value, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				if testing.expect_value(t, len(messages[0].notes), example.note_count) {
					for i in 0..<example.note_count {testing.expect_value(t, messages[0].notes[i], example.notes[i])}
				}
			}
			input.source_location_files = nil
			_, uncovered := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, uncovered, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 1)
			input.source_location_files = paths[:]
			short_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &short_sink
			_, exhausted := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, exhausted, semantic.Error.Exhausted)
			testing.expect_value(t, short_sink.message_count, 0)
			input.diagnostics = nil
			_, uncovered = semantic.check_retained_expression(input, &report)
			testing.expect_value(t, uncovered, semantic.Error.Uncovered_Construct)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}

// Reference: m3generics_group_slice_expression_ambiguous and its wrapped form.
@(test)
retained_generic_group_reports_slice_argument_ambiguity :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string}{
		{
			"package p\na :: proc(x: []u8, y: i32) {}\nb :: proc(x: []u8, y: u32) {}\ng :: proc{a, b}\nv: []u8\nf :: proc(){g(v[1:], 1)}\n",
			"Ambiguous procedure group call 'g' that match with the given arguments",
		},
		{
			"package p\na :: (proc(x: []u8, y: i32) {})\nb :: (proc(x: []u8, y: u32) {})\ng :: (proc{a, b})\nv: []u8\nf :: proc(){(g)((v[(1):]), (1))}\n",
			"Ambiguous procedure group call '(g)' that match with the given arguments",
		},
		{
			"package p\na :: proc \"contextless\" (x: []u8, y: i32) {}\nb :: proc \"contextless\" (x: []u8, y: u32) {}\ng :: proc{a, b}\nv: []u8\nf :: proc \"contextless\" (){g(v[1:], i32(1))}\n",
			"",
		},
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
		declarations: [5]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		counter := Retained_Group_Number_Reader{bundle = &bundle}
		number_reader := semantic.Number_Literal_Reader{user_data = &counter, decode = retained_group_count_number}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 5) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			paths := [?]semantic.Retained_Source_Location_File{{file = 1, path = "input.odin"}}
			messages: [2]diagnostic.Message
			notes: [8]string
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], source_location_files = paths[:], diagnostics = &sink, number_reader = number_reader,
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			for declaration in declarations[:2] {
				input.node, input.retention_owner = declaration.declaration, declaration.symbol
				signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declaration.symbol, &report)
				testing.expect_value(t, signature_error, semantic.Error.None)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declaration.symbol, signature), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declaration.symbol, .Value), semantic.Error.None)
			}
			input.node, input.retention_owner = declarations[2].declaration, 0
			_, group_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
			testing.expect_value(t, group_error, semantic.Error.None)
			byte_symbol, _ := semantic.lookup_name(artifact, file, "u8")
			byte_type, _ := semantic.symbol_type(artifact, byte_symbol)
			slice, slice_error := semantic.artifact_slice(artifact, byte_type)
			testing.expect_value(t, slice_error, semantic.Error.None)
			testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[3].symbol, slice), semantic.Error.None)
			testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[3].symbol, .Variable), semantic.Error.None)
			for node, index in nodes {if node.kind == .Call_Expression {input.node = syntax.Node_ID(index + 1); break}}
			callee, _ := syntax.first_child(tree, input.node)
			callee_node, _ := syntax.node(tree, callee)
			counter.count = 0
			value, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, counter.count, 2)
			if example.message == "" {
				testing.expect_value(t, value.mode, semantic.Addressing_Mode.No_Value)
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid) &&
			          testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, callee_node.span)
				testing.expect_value(t, messages[0].message, example.message)
				expected := [?]string{
					"\tGiven argument types:", "\t • []u8", "\t • untyped integer",
					"\ta :: proc(x: []u8, y: i32) at input.odin(2:1)",
					"\tb :: proc(x: []u8, y: u32) at input.odin(3:1)",
				}
				if testing.expect_value(t, len(messages[0].notes), len(expected)) {
					for note, i in expected {testing.expect_value(t, messages[0].notes[i], note)}
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
