package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

		@(test)
		retained_distinct_head_cycle_event_order :: proc(t: ^testing.T) {
			retained_distinct_head_cycle_example(t, "package p\nA :: struct{b:B}\nB :: struct{c:C}\nC :: struct{a:A,b:B}\n", 27, 58, 62)
			retained_distinct_head_cycle_example(t, "package p\nA :: struct{b:B,c:C}\nB :: struct{c:C}\nC :: struct{a:A,b:B}\n", 31, 62, 66)
		}

		@(private="package")
		retained_distinct_head_cycle_example :: proc(t: ^testing.T, text: string, b, first, second: u64) {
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
			testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			declarations: [3]semantic.Collected_Declaration
			collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect(t, collection_error == .None && collected.count == len(declarations)) {return}
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
			}
			files := [?]semantic.Retained_Declaration_File{{
				file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}}
			messages: [20]diagnostic.Message
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 9}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, diagnostics = &sink,
			}
			report: semantic.Uncovered_Report
			_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
			testing.expect_value(t, sink.message_count, 9)
			testing.expect_value(t, sink.error_count, 10)
			testing.expect_value(t, messages[8].message, "'A' is not a type")
			sink = {messages = messages[:], text = storage[:]}
			operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 16) {return}
			testing.expect_value(t, messages[0].message, "Illegal declaration cycle of `A`")
			testing.expect_value(t, messages[3].message, "\tB refers to")
			testing.expect_value(t, messages[5].message, "\tC refers to")
			testing.expect_value(t, messages[7].message, "\tA")
			testing.expect_value(t, messages[8].message, "'A' is not a type")
			testing.expect_value(t, messages[8].primary.start, first)
			testing.expect_value(t, messages[9].message, "Illegal declaration cycle of `B`")
			testing.expect_value(t, messages[9].primary.start, b)
			testing.expect_value(t, messages[12].message, "\tC refers to")
			testing.expect_value(t, messages[14].message, "\tB")
			testing.expect_value(t, messages[15].message, "'B' is not a type")
			testing.expect_value(t, messages[15].primary.start, second)
			for declaration in declarations {
				again, again_error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, again_error, semantic.Error.None)
				testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			}
			testing.expect_value(t, sink.message_count, 16)
		}

		@(test)
		retained_duplicate_cyclic_union_variants :: proc(t: ^testing.T) {
			text := "package p\nA :: union{[2]A, [2]A}\n"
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
			testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			declarations: [1]semantic.Collected_Declaration
			collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect(t, collection_error == .None && collected.count == 1) {return}
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
			files := [?]semantic.Retained_Declaration_File{{
				file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}
			report: semantic.Uncovered_Report
			_, no_sink := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, no_sink, semantic.Error.Uncovered_Construct)
			messages: [16]diagnostic.Message
			labels: [2]diagnostic.Label
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:6], labels = labels[:], text = storage[:]}
			input.diagnostics = &sink
			_, exhausted := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, exhausted, semantic.Error.Exhausted)
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, sink.error_count, 0)
			sink = {messages = messages[:], labels = labels[:], text = storage[:], error_limit = 10}
			_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
			testing.expect_value(t, sink.message_count, 10)
			testing.expect_value(t, sink.error_count, 11)
			testing.expect_value(t, messages[9].message, "'A' is not a type")
			sink = {messages = messages[:], labels = labels[:], text = storage[:]}
			operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 11) {return}
			testing.expect_value(t, messages[4].message, "'A' is not a type")
			testing.expect_value(t, messages[4].primary.start, u64(24))
			testing.expect_value(t, messages[9].message, "'A' is not a type")
			testing.expect_value(t, messages[9].primary.start, u64(30))
			testing.expect_value(t, messages[10].message, "Duplicate variant type '[2]invalid type'")
			testing.expect_value(t, messages[10].primary.start, u64(27))
			if testing.expect_value(t, len(messages[10].labels), 1) {
				testing.expect_value(t, messages[10].labels[0].message, "Previous found")
				testing.expect_value(t, messages[10].labels[0].span.start, u64(21))
			}
		}

		@(test)
		retained_overlapping_cycle_event_order :: proc(t: ^testing.T) {
			text := "package p\nA :: struct{b:B,c:C}\nB :: struct{a:A}\nC :: struct{a:A}\n"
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
			testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			declarations: [3]semantic.Collected_Declaration
			collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect(t, collection_error == .None && collected.count == len(declarations)) {return}
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
			}
			files := [?]semantic.Retained_Declaration_File{{
				file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}}
			messages: [20]diagnostic.Message
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 7}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, diagnostics = &sink,
			}
			report: semantic.Uncovered_Report
			_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
			testing.expect_value(t, sink.message_count, 7)
			testing.expect_value(t, sink.error_count, 8)
			testing.expect_value(t, messages[6].message, "'A' is not a type")
			testing.expect_value(t, messages[6].primary.start, u64(45))
			sink = {messages = messages[:], text = storage[:]}
			operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 14) {return}
			for i in 0..<2 {
				at := i * 7
				testing.expect_value(t, messages[at].message, "Illegal declaration cycle of `A`")
				testing.expect_value(t, messages[at + 1].message, "\tA refers to")
				testing.expect_value(t, messages[at + 2].message, "\tA refers to")
				testing.expect_value(t, messages[at + 3].message, "\tB refers to" if i == 0 else "\tC refers to")
				testing.expect_value(t, messages[at + 4].message, messages[at + 3].message)
				testing.expect_value(t, messages[at + 3].primary.start, u64(31) if i == 0 else u64(48))
				testing.expect_value(t, messages[at + 5].message, "\tA")
				testing.expect_value(t, messages[at + 6].message, "'A' is not a type")
				testing.expect_value(t, messages[at + 6].primary.start, u64(45) if i == 0 else u64(62))
			}
			for declaration in declarations {
				again, again_error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, again_error, semantic.Error.None)
				testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			}
			testing.expect_value(t, sink.message_count, 14)
		}

@(test)
retained_mutual_type_cycle_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: int, names: [3]u64, refs: [2]u64, fail_closed: bool}{
		{"package p\nA :: struct{b: B}\nB :: struct{a: A}\n", 2, {10, 28, 0}, {43, 0}, false},
		{"package p\nA :: (struct{b: (B)})\nB :: (struct{a: (A)})\n", 2, {10, 32, 0}, {49, 0}, false},
		{"package p\nA :: struct{b: B}\nB :: struct{c: C}\nC :: struct{a: A}\n", 3, {10, 28, 46}, {61, 0}, false},
		{"package p\nA :: struct{b: B}\nB :: struct{a: A, again: A}\n", 2, {10, 28, 0}, {43, 53}, false},
		{"package p\nA :: union{A}\n", 1, {10, 0, 0}, {21, 0}, false},
		{"package p\nA :: union{A, int}\n", 1, {10, 0, 0}, {21, 0}, false},
		{"package p\nA :: union{[2]A, int}\n", 1, {10, 0, 0}, {24, 0}, false},
		{"package p\nA :: (union{(A), int})\n", 1, {10, 0, 0}, {23, 0}, false},
		{"package p\nA :: union{A, A, int}\n", 1, {10, 0, 0}, {21, 24}, false},
		{"package p\nA :: (union{(A), ((A)), int})\n", 1, {10, 0, 0}, {23, 29}, false},
		{"package p\nA :: union{[2]A, [3]A, int}\n", 1, {10, 0, 0}, {24, 30}, false},
		{"package p\nA :: union{A, Missing}\n", 1, {}, {}, true},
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
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, example.count) {return}
		for declaration in declarations[:example.count] {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
		if example.fail_closed {
			messages: [8]diagnostic.Message
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &sink
			for declaration in declarations[:example.count] {
				_, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			}
			testing.expect_value(t, sink.message_count, 0)
			semantic.destroy_retained_checker(&checker)
			semantic.destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			check_free(&bundle)
			continue
		}
		short_messages: [1]diagnostic.Message
		short_text: [256]u8
		short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
		input.diagnostics = &short_sink
		_, short_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expectf(t, short_error == semantic.Error.Exhausted, "%q: got %v at %v", example.text, short_error, report.first_kind)
		testing.expect_value(t, short_sink.message_count, 0)
		testing.expect_value(t, short_sink.error_count, 0)
		messages: [32]diagnostic.Message
		storage: [2048]u8
		limited := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 1}
		input.diagnostics = &limited
		_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
		testing.expect_value(t, limited.message_count, 1)
		testing.expect_value(t, limited.error_count, 2)
		testing.expect(t, limited.budget_stopped)
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input.diagnostics = &sink
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, error, semantic.Error.None) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			occurrences := 1
			if example.refs[1] != 0 {occurrences += 1}
			expected_count := occurrences * (2 * example.count + 3)
			if testing.expect_value(t, sink.message_count, expected_count) {
				at := 0
				for offset in example.refs {
					if offset == 0 {continue}
					testing.expect_value(t, messages[at].message, "Illegal declaration cycle of `A`")
					testing.expect_value(t, messages[at].primary.start, example.names[0])
					at += 1
					for member_offset, i in example.names {
						if i >= example.count {break}
						name := "\tA refers to"
						if i == 1 {name = "\tB refers to"}
						if i == 2 {name = "\tC refers to"}
						for _ in 0..<2 {
							testing.expect_value(t, messages[at].message, name)
							testing.expect_value(t, messages[at].primary.start, member_offset)
							at += 1
						}
					}
					testing.expect_value(t, messages[at].message, "\tA")
					testing.expect_value(t, messages[at].primary.start, example.names[0])
					at += 1
					testing.expect_value(t, messages[at].message, "'A' is not a type")
					testing.expect_value(t, messages[at].primary.start, offset)
					testing.expect_value(t, messages[at].primary.end, offset + 1)
					at += 1
				}
			}
			for declaration in declarations[:example.count] {
				again, again_error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, again_error, semantic.Error.None)
				testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			}
			testing.expect_value(t, sink.message_count, expected_count)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
