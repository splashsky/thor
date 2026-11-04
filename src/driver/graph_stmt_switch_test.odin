package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_switch_checks_cases_in_lexical_scopes :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, vet: bool, error: semantic.Error, message: string}{
		{"package p\nmain :: proc() {switch {}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: ;}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: _ = 1; _ = 2}}\n", false, .None, ""},
		{"package p\nmain :: proc() {x := 1; switch {case: x = 2}; _ = x}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: 1}}\n", false, .None, "Expression is not used: '1'"},
		{"package p\nmain :: proc() {switch {case: {if 1 {}}}}\n", false, .None, "Non-boolean condition in 'if' statement"},
		{"package p\nmain :: proc() {switch {case: {{_ = 1}}}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: 1; _ = 2}}\n", false, .None, "Expression is not used: '1'"},
		{"package p\nmain :: proc() {switch {case: missing()}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch {case: _ = 1}}\n", true, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch {case: _ = 1; case:}}\n", false, .None, "multiple default clauses"},
		{"package p\nmain :: proc() {switch {case true: _ = 1; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 1 {case: _ = 1}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch (1) {case: _ = 1}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 9223372036854775808 {case:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch (9223372036854775808) {case:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch 1 {case 1, (2): _ = 1; case 3:; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch (1) {case (1), 2: _ = 1; case (3):; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {x := 1; switch x {case x:; case x:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {x := 1; switch (x) {case (x):; case x:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 1 {case 1:; case 1:}}\n", false, .None, "Duplicate case '1'"},
		{"package p\nmain :: proc() {switch (1) {case 1:; case (1):}}\n", false, .None, "Duplicate case '1'"},
		{"package p\nmain :: proc() {switch 1 {case 1:; case 2 - 1:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch x := 1; {case: _ = x}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: x := 1; _ = x}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: break}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch {case: return}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {#partial switch 1 {case 1:}}\n", false, .None, "#partial switch statement can be only used with an enum type"},
		{"package p\nmain :: proc() {#partial #no_bounds_check switch (1) {case (1):}}\n", false, .None, "#partial switch statement can be only used with an enum type"},
		{"package p\nmain :: proc() {#partial switch {case:}}\n", false, .None, "#partial switch statement can be only used with an enum type"},
		{"package p\nmain :: proc() {#partial #no_bounds_check switch {case (true):}}\n", false, .None, "#partial switch statement can be only used with an enum type"},
		{"package p\nmain :: proc() {#partial switch {\ncase:}}\n", false, .Uncovered_Construct, ""},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		block := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Block_Statement {block = syntax.Node_ID(i + 1); break}
		}

		// Reference: m3expr_implicit_switch.
		@(test)
		retained_partial_enum_switch_checks_implicit_cases :: proc(t: ^testing.T) {
			for example in ([?]struct {body: string, expected: semantic.Error}{
				{"#partial switch e {case (.A), .B:; case:}", .None},
				{"#partial switch (e) {case .C:}", .None},
				{"#partial switch e {case e:; case .A:}", .None},
				{"#partial switch e {case .A:; case (.A):}", .Uncovered_Construct},
				{"switch e {case .A, (.B):; case .C:}", .None},
				{"switch e {case .A, .B, .C:; case:}", .None},
				{"switch e {case .A, e, .C:; case:}", .None},
				{"switch e {case .A, .A, .C:; case:}", .Uncovered_Construct},
				{"switch e {case .A:; case:}", .None},
			}) {
				prefix := "package p\nf :: proc() {"
				suffix := "}\nprovider :: proc(e: enum {A, B, C}) -> int {return 1}\n"
				text := make([]u8, len(prefix) + len(example.body) + len(suffix))
				defer delete(text)
				at := copy(text, prefix)
				at += copy(text[at:], example.body)
				copy(text[at:], suffix)
				bundle := check_text("input.odin", string(text), context.allocator, Build_Config{"windows", "amd64"},
				                     inspect_package = true, file_id = 1, keep_parsed = true)
				defer check_free(&bundle)
				if !testing.expect(t, bundle.front_parsed != nil) {return}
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
				notes: [4]string
				buffer: [512]u8
				sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
				input := semantic.Retained_Check_Input{
					checker = checker, tree = tree, scope = file, node = block, snapshot = bundle.snapshot,
					retention_owner = declarations[0].symbol, declaration_files = files[:],
					description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
					number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
				}
				report: semantic.Uncovered_Report
				signature, _, _, resolve_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
				if !testing.expect_value(t, resolve_error, semantic.Error.None) {return}
				info, info_error := semantic.type_info(artifact, signature)
				if !testing.expect_value(t, info_error, semantic.Error.None) {return}
				parameter, lookup_error := semantic.lookup_name(artifact, info.params, "e")
				if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
				enum_type, type_error := semantic.symbol_type(artifact, parameter)
				if !testing.expect_value(t, type_error, semantic.Error.None) {return}
				variable, variable_error := semantic.artifact_symbol(artifact, "e", file, .Variable, enum_type, false, {})
				if !testing.expect_value(t, variable_error, semantic.Error.None) {return}
				if !testing.expect_value(t, semantic.retained_register_resolved_entity(checker, variable, .Variable), semantic.Error.None) {return}
				got := semantic.check_retained_statement(input, &report)
				testing.expectf(t, got == example.expected, "%q: got %v, wanted %v (first %v at %v)",
				                example.body, got, example.expected, report.first_kind, report.first)
				switch example.body {
				case "switch e {case .A, e, .C:; case:}":
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].message, "Unhandled switch case: B\tSuggestion: Was '#partial switch' wanted?")
					}
				case "switch e {case .A:; case:}":
					if testing.expect_value(t, sink.message_count, 1) {
						testing.expect_value(t, messages[0].message, "Unhandled switch cases:")
						if testing.expect_value(t, len(messages[0].notes), 3) {
							testing.expect_value(t, messages[0].notes[0], "\tB")
							testing.expect_value(t, messages[0].notes[1], "\tC")
							testing.expect_value(t, messages[0].notes[2], "\tSuggestion: Was '#partial switch' wanted?")
						}
					}
				case:
					testing.expect_value(t, sink.message_count, 0)
				}
				if example.body == "switch e {case .A, (.B):; case .C:}" ||
				   example.body == "switch e {case .A, .B, .C:; case:}" {
					input.enclosing_procedure = signature
					got_with_result := semantic.check_retained_statement(input, &report)
					testing.expect_value(t, got_with_result, semantic.Error.None)
					input.enclosing_procedure = 0
					enum_info, enum_info_error := semantic.type_info(artifact, enum_type)
					if !testing.expect_value(t, enum_info_error, semantic.Error.None) {return}
					_, stale_error := semantic.artifact_symbol(artifact, "Extra", enum_info.members, .Constant, enum_type, false, {})
					if !testing.expect_value(t, stale_error, semantic.Error.None) {return}
					testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
				}
			}
		}
		if !testing.expect(t, block != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		messages: [2]diagnostic.Message
		labels: [2]diagnostic.Label
		buffer: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		if example.vet {input.options.vet = {.Unused_Variables}}
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
		if example.message != "" && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			for node, i in nodes {
				if example.message == "multiple default clauses" || example.message == "Duplicate case '1'" {
					if testing.expect_value(t, len(messages[0].labels), 1) {
						label := "first" if example.message == "multiple default clauses" else "previous case"
						testing.expect_value(t, messages[0].labels[0].message, label)
					}
					break
				}
				if example.message == "#partial switch statement can be only used with an enum type" {
					if node.kind == .Switch_Value {
						tag, tag_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
						if !testing.expect_value(t, tag_error, syntax.Error.None) {return}
						tag_node, tag_node_error := syntax.node(tree, tag)
						if !testing.expect_value(t, tag_node_error, syntax.Error.None) {return}
						testing.expect_value(t, messages[0].primary, tag_node.span)
						break
					}
					if node.kind == .Switch_Body {
						testing.expect_value(t, messages[0].primary, source.Span{node.span.file, node.span.start, node.span.start + 4})
						break
					}
					continue
				}
				if node.kind == .Literal_Expression {testing.expect_value(t, messages[0].primary, node.span); break}
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		}
		if example.text == "package p\nmain :: proc() {#partial switch {case:}}\n" {
			for node, i in nodes {
				if node.kind == .Switch_Statement {
					input.node = syntax.Node_ID(i + 1)
					testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
					break
				}
			}
		}
	}
}
