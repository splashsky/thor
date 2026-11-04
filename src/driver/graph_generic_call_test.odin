package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_generic_call_checks_unique_instance_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, calls: int, last_invalid: bool, message, caller: string, types: [3]string}{
		{"package p\nf :: proc \"contextless\"(x: $T) -> T {return x}\nmain :: proc() {_ = f(3); _ = f(true); _ = f(4)}\n", 3, false, "", "", {"int", "bool", "int"}},
		{"package p\nf :: (proc \"contextless\"(x: ($T)) -> (T) {return (x)})\nmain :: proc() {_ = (f)((3)); _ = (f)((true)); _ = (f)((4))}\n", 3, false, "", "", {"int", "bool", "int"}},
		{"package p\nf :: proc \"contextless\"(x: $T) -> T {b := x == x; return b}\nmain :: proc() {_ = f(true); _ = f(1); _ = f(2)}\n", 3, false, "Cannot assign value 'b' of type 'bool' to 'int' in return statement", "", {"bool", "int", "int"}},
		{"package p\nf :: proc \"contextless\"(x: $T) -> T where T == int {return x}\nmain :: proc() {_ = f(1); _ = f(true)}\n", 2, true, "'where' clause evaluated to false:\n\tT == int", "input.odin(3:31) at caller location", {"int", "", ""}},
		{"package p\nf :: (proc \"contextless\"(x: ($T)) -> (T) where (T == int) {return (x)})\nmain :: proc() {_ = (f)((1)); _ = (f)((true))}\n", 2, true, "'where' clause evaluated to false:\n\t(T == int)", "input.odin(3:35) at caller location", {"int", "", ""}},
		{"package p\nf :: proc \"contextless\"(x: $T, y: $U) -> T {return x}\nmain :: proc() {_ = f(y = true, x = 1)}\n", 1, false, "", "", {"int", "", ""}},
		{"package p\nf :: (proc \"contextless\"(x: ($T), y: ($U)) -> (T) {return (x)})\nmain :: proc() {_ = (f)(y = (true), x = (1))}\n", 1, false, "", "", {"int", "", ""}},
		{"package p\nf :: proc \"contextless\"(x: $T, y: $U) -> T {return x}\nmain :: proc() {_ = f(1, y = true)}\n", 1, false, "", "", {"int", "", ""}},
		{"package p\nf :: (proc \"contextless\"(x: ($T), y: ($U)) -> (T) {return (x)})\nmain :: proc() {_ = (f)((1), y = (true))}\n", 1, false, "", "", {"int", "", ""}},
		{"package p\nf :: proc \"contextless\"(x: $T) -> T {return x}\nmain :: proc() {_ = f(1 + 2); _ = f(true && false)}\n", 2, false, "", "", {"int", "bool", ""}},
		{"package p\nf :: (proc \"contextless\"(x: ($T)) -> (T) {return (x)})\nmain :: proc() {_ = (f)(((1) + (2))); _ = (f)(((true) && (false)))}\n", 2, false, "", "", {"int", "bool", ""}},
		{"package p\nf :: proc \"contextless\"(x: $T, y: $U) -> T {return x}\nmain :: proc() {_ = f(y = true, 1)}\n", 1, true, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call", "", {"", "", ""}},
		{"package p\nf :: (proc \"contextless\"(x: ($T), y: ($U)) -> (T) {return (x)})\nmain :: proc() {_ = (f)(y = (true), (1))}\n", 1, true, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call", "", {"", "", ""}},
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
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			messages: [4]diagnostic.Message
			notes: [8]string
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], diagnostics = &sink, number_reader = number_reader,
				text_reader = reader, retention_owner = declarations[1].symbol,
			}

			// Reference: m3generics_call_multiple_body_errors and its wrapped form.
			@(test)
			retained_generic_call_discards_unorderable_instance_findings :: proc(t: ^testing.T) {
				for text in ([?]string{
					"package p\nf :: proc \"contextless\"(x: $T) -> T {b := x == x; return b}\nmain :: proc() {_ = f(1); _ = f(\"text\")}\n",
					"package p\nf :: (proc \"contextless\"(x: ($T)) -> (T) {b := (x) == (x); return (b)})\nmain :: proc() {_ = (f)((1)); _ = (f)((\"text\"))}\n",
				}) {
					bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
					reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
					number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
					collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
					if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
						files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
						messages: [4]diagnostic.Message
						notes: [8]string
						storage: [2048]u8
						sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
						input := semantic.Retained_Check_Input{
							checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
							description = default_check_description(), scratch = context.allocator,
							declaration_files = files[:], diagnostics = &sink, number_reader = number_reader,
							text_reader = reader, retention_owner = declarations[1].symbol,
						}
						report: semantic.Uncovered_Report
						for declaration in declarations {
							testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
						}
						calls := 0
						text_count := 0
						for node, index in nodes {
							if node.kind != .Call_Expression {continue}
							input.node = syntax.Node_ID(index + 1)
							_, error := semantic.check_retained_expression(input, &report)
							if calls == 0 {
								testing.expect_value(t, error, semantic.Error.None)
								testing.expect_value(t, sink.message_count, 1)
								text_count = sink.text_count
							} else {
								testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
								testing.expect_value(t, sink.message_count, 1)
								testing.expect_value(t, sink.error_count, 1)
								testing.expect_value(t, sink.text_count, text_count)
							}
							calls += 1
						}
						testing.expect_value(t, calls, 2)
					}
					semantic.destroy_retained_checker(&checker)
					semantic.destroy_artifact(&artifact)
					syntax.destroy_tree(&tree)
					check_free(&bundle)
				}
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			calls := 0
			for node, index in nodes {
				if node.kind != .Call_Expression {continue}
				input.node = syntax.Node_ID(index + 1)
				result, error := semantic.check_retained_expression(input, &report)
				testing.expectf(t, error == .None, "call %v: got %v, first %v at %v", calls, error, report.first_kind, report.first)
				if error == .None {
					want_mode := semantic.Addressing_Mode.Invalid if example.last_invalid && calls == example.calls - 1 else semantic.Addressing_Mode.Value
					testing.expect_value(t, result.mode, want_mode)
					if want_mode == .Value {
						symbol, symbol_error := semantic.lookup_name(artifact, universe, example.types[calls])
						testing.expect_value(t, symbol_error, semantic.Error.None)
						expected, type_error := semantic.symbol_type(artifact, symbol)
						testing.expect_value(t, type_error, semantic.Error.None)
						equal, equal_error := semantic.types_equal(artifact, result.type, expected)
						testing.expect_value(t, equal_error, semantic.Error.None)
						testing.expect(t, equal)
					}
					if want_mode == .Invalid {
						no_sink := input
						no_sink.diagnostics = nil
						_, no_sink_error := semantic.check_retained_expression(no_sink, &report)
						testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
						short_messages: [1]diagnostic.Message
						short_notes: [8]string
						short_text: [1]u8
						short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], notes = short_notes[:], text = short_text[:]}
						no_sink.diagnostics = &short_sink
						_, short_error := semantic.check_retained_expression(no_sink, &report)
						testing.expect_value(t, short_error, semantic.Error.Exhausted)
						testing.expect_value(t, short_sink.message_count, 0)
						testing.expect_value(t, short_sink.text_count, 0)
					}
				}
				calls += 1
			}
			testing.expect_value(t, calls, example.calls)
			want := 1 if example.message != "" else 0
			if testing.expect_value(t, sink.message_count, want) && example.message != "" {
				testing.expect_value(t, messages[0].message, example.message)
				if example.message == "Cannot assign value 'b' of type 'bool' to 'int' in return statement" {
					testing.expect_value(t, messages[0].primary, source.Span{1, 67, 68})
				} else if example.message == "'where' clause evaluated to false:\n\tT == int" {
					testing.expect_value(t, messages[0].primary, source.Span{1, 52, 60})
				} else if example.message == "'where' clause evaluated to false:\n\t(T == int)" {
					testing.expect_value(t, messages[0].primary, source.Span{1, 57, 67})
				}
				if example.caller != "" && testing.expect_value(t, len(messages[0].notes), 4) {
					testing.expect_value(t, messages[0].notes[2], "\t\tT :: bool;")
					testing.expect_value(t, messages[0].notes[3], example.caller)
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
