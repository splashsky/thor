package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_panic_arguments, m3directive_panic_arguments_wrapped,
// m3directive_panic_order, and m3directive_panic_order_wrapped.
@(test)
retained_panic_checks_arguments_in_order :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(s: string) {\n" +
		"    #panic()\n" +
		"    #panic((3), 5)\n" +
		"    #panic((7))\n" +
		"    #panic((s))\n" +
		"    #panic(size_of(&x), 2)\n" +
		"    #panic(\"message\")\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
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
	for name in ([?]string{"int", "string"}) {
		symbol, _ := semantic.lookup_name(artifact, universe, name)
		type, _ := semantic.symbol_type(artifact, symbol)
		local, _ := semantic.artifact_symbol(artifact, "x" if name == "int" else "s", scope, .Variable, type, false, {})
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, local, .Variable), semantic.Error.None) {return}
	}
	messages: [4]diagnostic.Message
	notes: [2]string
	storage: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	expected := [?]string{
		"'#panic' expects 1 argument, got 0",
		"'#panic' expects 1 argument, got 2",
		"'(7)' is not a constant string",
		"'(s)' is not a constant string",
		"'#panic' expects 1 argument, got 2",
		"",
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		callee, callee_error := syntax.first_child(tree, syntax.Node_ID(i + 1))
		if callee_error != .None || callee == 0 {testing.expect(t, false); return}
		callee_node, callee_node_error := syntax.node(tree, callee)
		if callee_node_error != .None {testing.expect(t, false); return}
		if callee_node.kind != .Basic_Directive {continue}
		if !testing.expect(t, found < len(expected)) {return}
		input.node = syntax.Node_ID(i + 1)
		sink = {messages = messages[:], notes = notes[:], text = storage[:]}
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if found == 5 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			input.panic_policy = .Ignore
			ignored, ignored_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, ignored_error, semantic.Error.None)
			testing.expect_value(t, ignored.mode, semantic.Addressing_Mode.No_Value)
			testing.expect(t, ignored.diverges)
			testing.expect_value(t, ignored.provenance, syntax.Node_Ref{input.node, node.span})
			input.panic_policy = .Report
			_, normal_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, normal_error, semantic.Error.Uncovered_Construct)
			input.panic_policy = .Unknown
		} else {
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			index := 1 if found == 4 else 0
			if testing.expect_value(t, sink.message_count, index + 1) {
				testing.expect_value(t, messages[index].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[index].message, expected[found])
				testing.expect_value(t, messages[index].primary, node.span)
				if found == 4 {
					testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
					position, position_error := source.locate(bundle.snapshot, messages[0].primary.start)
					testing.expect_value(t, position_error, source.Error.None)
					testing.expect_value(t, position.line, u64(7))
				}

				// Reference: m3directive_panic_ignored, m3directive_panic_ignored_unreachable and m3directive_panic_procedure.
				@(test)
				retained_panic_tracks_policy_and_procedure :: proc(t: ^testing.T) {
					for example in ([?]struct {text: string, count: int, policy: semantic.Retained_Panic_Policy, error: semantic.Error}{
						{"package p\nf :: proc() {#panic(\"message\")}\n", 0, .Ignore, .None},
						{"package p\nf :: proc() {#panic((\"message\")); _ = 1}\n", 1, .Ignore, .None},
						{"package p\nf :: proc() {#panic(\"message\")}\n", 1, .Report, .Uncovered_Construct},
						{"package p\nf :: proc() {#panic((\"message\"))}\n", 1, .Report, .Uncovered_Construct},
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

						// Reference: m3directive_panic_constant and m3directive_panic_nul.
						@(test)
						retained_package_panic_reports_constant_text :: proc(t: ^testing.T) {
							text := "package p\nx :: #panic(\"reference message\")\n" +
								"y :: #panic((\"reference message\"))\n" +
								"z :: #panic(\"first\\x00last\")\n" +
								"n :: #panic(\"first\\nlast\")\n"
							bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
							                     inspect_package = true, file_id = 1, keep_parsed = true)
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
							file, _ := semantic.artifact_scope(artifact, pkg, .File)
							description := default_check_description()
							if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
							messages: [1]diagnostic.Message
							storage: [256]u8
							sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
							input := semantic.Retained_Check_Input{
								checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
								description = description, scratch = context.allocator, diagnostics = &sink, panic_policy = .Report,
								text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
							}
							found := 0
							for node, i in nodes {
								if node.kind != .Call_Expression {continue}
								input.node = syntax.Node_ID(i + 1)
								sink = {messages = messages[:], text = storage[:]}
								report: semantic.Uncovered_Report
								value, error := semantic.check_retained_expression(input, &report)
								if found == 3 {
									testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
									testing.expect_value(t, sink.message_count, 0)
								} else if testing.expect_value(t, error, semantic.Error.None) &&
								          testing.expect_value(t, sink.message_count, 1) {
									expected := "Compile time panic: reference message" if found < 2 else "Compile time panic: first"
									testing.expect_value(t, messages[0].message, expected)
									testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
									testing.expect_value(t, messages[0].primary, node.span)
									testing.expect_value(t, value.mode, semantic.Addressing_Mode.No_Value)
									testing.expect(t, value.diverges)
								}
								found += 1
							}
							testing.expect_value(t, found, 4)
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
						description := default_check_description()
						if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
						declarations: [1]semantic.Collected_Declaration
						collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
						if !testing.expect_value(t, collect_error, semantic.Error.None) ||
						   !testing.expect_value(t, collected.count, 1) {return}
						if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
						files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
						messages: [2]diagnostic.Message
						notes: [1]string
						storage: [512]u8
						sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
						input := semantic.Retained_Check_Input{
							checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
							retention_owner = declarations[0].symbol, declaration_files = files[:],
							description = description, diagnostics = &sink, scratch = context.allocator, panic_policy = example.policy,
							number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
							text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
						}
						report: semantic.Uncovered_Report
						testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), example.error)
						if testing.expectf(t, sink.message_count == example.count, "expected %d diagnostics, got %d; first uncovered %v at %v", example.count, sink.message_count, report.first_kind, report.first) && example.count != 0 {
							if example.policy == .Ignore {
								testing.expect_value(t, messages[0].message, "Statements after a diverging procedure call are never executed")
							} else {
								testing.expect_value(t, messages[0].message, "Compile time panic: message")
								if testing.expect_value(t, len(messages[0].notes), 1) {
									testing.expect_value(t, messages[0].notes[0], "\tCalled within 'f' :: proc()")
								}
							}
						}
					}
				}
			}
		}
		if found == 4 {
			sink = {messages = messages[:], notes = notes[:], text = storage[:], error_limit = 1, warnings_as_errors = true}
			_, limit_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			}
		}
		found += 1
	}
	testing.expect_value(t, found, len(expected))
}
