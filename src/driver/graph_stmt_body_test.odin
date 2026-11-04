package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_procedure_body_checks_real_owner_and_fails_closed :: proc(t: ^testing.T) {
	ordered_source :: "package p\nmain :: proc() {1; {if 1 {}}}\n"
	partial_source :: "package p\nmain :: proc() {{1; _ = 1}}\n"
	shadow_source :: "package p\nwhen true {bool :: 1}\nmain :: proc() {bool}\n"
	branch_source :: "package p\nmain :: proc() {(1 == 1) or_break; (1 == 1) or_continue}\n"
	for example in ([?]struct {text, message: string, error: semantic.Error}{
		{"package p\nmain :: proc() {}\n", "", .None},
		{"package p\nmain :: proc() {return}\n", "", .None},
		{"package p\nmain :: proc() {return; _ = 1}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {return 1}\n", "No return values expected", .None},
		{"package p\nmain :: proc() {return 1, 2}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {return missing()}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {(1 == 1) or_break}\n", "'or_break' only allowed in non-inline loops or 'switch' statements", .None},
		{"package p\nmain :: proc() {(1 == 1) or_continue}\n", "'or_continue' only allowed in non-inline loops", .None},
		{branch_source, "", .None},
		{"package p\nmain :: proc() {(1 == 1) or_break outer}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer (1 == 1) or_break}\n", "", .None},
		{"package p\nmain :: proc() {switch {case: (1 == 1) or_break}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {switch {case: (1 == 1) or_continue}}\n", "'or_continue' only allowed in non-inline loops", .None},
		{"package p\nmain :: proc() {(1 == 1) or_return}\n", "'or_return' requires the current procedure to have at least one return value", .None},
		{"package p\nmain :: proc() {((1 + 2) == 3) or_return}\n", "'or_return' requires the current procedure to have at least one return value", .None},
		{"package p\nmain :: proc() {(1 + 1) or_return}\n", "", .Uncovered_Construct},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {(bool == bool) or_return}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer (1 == 1) or_return}\n", "'or_return' requires the current procedure to have at least one return value", .None},
		{"package p\nmain :: proc() {return 1; _ = 1}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {{{}; switch {case:}}; return}\n", "", .None},
		{"package p\nmain :: proc() {{1}}\n", "Expression is not used: '1'", .None},
		{"package p\nmain :: proc() {{_ = 1}}\n", "", .Uncovered_Construct},
		{partial_source, "", .Uncovered_Construct},
		{"package p\nmain :: proc() {{return}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {{defer x := _}}\n", "You cannot defer a declaration", .None},
		{"package p\nmain :: proc() {defer 1}\n", "Expression is not used: '1'", .None},
		{"package p\nmain :: proc() {defer _ = 1}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer {return}}\n", "'return' cannot be used within a defer statement", .None},
		{"package p\nmain :: proc() {defer {; return;}}\n", "'return' cannot be used within a defer statement", .None},
		{"package p\nmain :: proc() {defer {return missing()}}\n", "'return' cannot be used within a defer statement", .None},
		{"package p\nmain :: proc() {defer {return; _ = 1}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer {1; return}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer {return; return}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {defer {}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {{if 1 {}}}\n", "Non-boolean condition in 'if' statement", .None},
		{"package p\nmain :: proc() {if 1 {_ = 1}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {if 1 {} else {}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {if true {}}\n", "", .Uncovered_Construct},
		{ordered_source, "", .None},
		{"package p\nmain :: proc() {switch {case:}; return}\n", "", .None},
		{"package p\nmain :: proc() {switch {case: 1}}\n", "Expression is not used: '1'", .None},
		{"package p\nmain :: proc() {switch {case: {if 1 {}}}}\n", "Non-boolean condition in 'if' statement", .None},
		{"package p\nmain :: proc() {switch {case: (1 == 1) or_return}}\n", "'or_return' requires the current procedure to have at least one return value", .None},
		{"package p\nmain :: proc() {switch {case: {defer {return}}}}\n", "'return' cannot be used within a defer statement", .None},
		{"package p\nmain :: proc() {switch {case: {{_ = 1}}}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {switch {case: {return}}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {switch {case: _ = 1}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {switch {case: break}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {switch 1 {case:}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {1}\n", "Expression is not used: '1'", .None},
		{"package p\nmain :: proc() {(1)}\n", "Expression is not used: '(1)'", .None},
		{"package p\nmain :: proc() {-(1)}\n", "Expression is not used: '-(1)'", .None},
		{shadow_source, "", .Uncovered_Construct},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {(bool)}\n", "", .Uncovered_Construct},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {-(bool)}\n", "", .Uncovered_Construct},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {defer bool}\n", "", .Uncovered_Construct},
		{"package p\nwhen true {bool :: 1}\nmain :: proc() {switch {case: bool}}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {_ = 1}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() {missing()}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc(value: int) {}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() -> int {}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc() -> ! {}\n", "", .Uncovered_Construct},
		{"package p\nmain :: proc \"c\"() {}\n", "", .Uncovered_Construct},
		{"#+vet unused-variables\npackage p\nmain :: proc() {}\n", "", .Uncovered_Construct},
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
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		buffer: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
		if example.text == shadow_source {testing.expect_value(t, sink.message_count, 0)}
		if example.text == "package p\nmain :: proc() {defer {return; _ = 1}}\n" ||
		   example.text == "package p\nmain :: proc() {defer {1; return}}\n" ||
		   example.text == "package p\nmain :: proc() {defer {return; return}}\n" ||
		   example.text == "package p\nwhen true {bool :: 1}\nmain :: proc() {(bool == bool) or_return}\n" {
			testing.expect_value(t, sink.message_count, 0)
		}
		if example.text == "package p\nmain :: proc() {return 1, 2}\n" {
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Return_Statement)], u64(1))
			for node in nodes {
				if node.kind == .Return_Statement {
					testing.expect_value(t, report.node_first[int(syntax.Kind.Return_Statement)], node.span)
					break
				}
			}
		}
		if example.message != "" && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			for node in nodes {
				if example.message == "You cannot defer a declaration" && node.kind == .Defer_Statement {
					testing.expect_value(t, messages[0].primary.start, node.span.start)
					testing.expect_value(t, messages[0].primary.end, node.span.start)
					break
				} else if (example.message == "Non-boolean condition in 'if' statement" ||
				           example.message == "No return values expected") && node.kind == .Literal_Expression {
					testing.expect_value(t, messages[0].primary, node.span)
					break
				} else if example.message == "'return' cannot be used within a defer statement" &&
				          node.kind == .Return_Statement {
					testing.expect_value(t, messages[0].primary.start, node.span.start)
					testing.expect_value(t, messages[0].primary.end, node.span.start)
					break
				} else if example.message == "'or_return' requires the current procedure to have at least one return value" &&
				          node.kind == .Or_Return_Expression {
					testing.expect_value(t, messages[0].primary, node.span)
					break
				} else if (example.message == "'or_break' only allowed in non-inline loops or 'switch' statements" ||
				           example.message == "'or_continue' only allowed in non-inline loops") &&
				          node.kind == .Or_Branch_Expression {
					length := u64(len("or_break"))
					if example.message == "'or_continue' only allowed in non-inline loops" {length = u64(len("or_continue"))}
					testing.expect_value(t, messages[0].primary.start, node.span.end - length)
					testing.expect_value(t, messages[0].primary.end, node.span.end - length)
					break
				} else if (example.message == "Expression is not used: '1'" ||
				           example.message == "Expression is not used: '(1)'" ||
				           example.message == "Expression is not used: '-(1)'") && node.kind == .Expression_Statement {
					testing.expect_value(t, messages[0].primary, node.span)
					break
				}
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
			if example.text == "package p\nmain :: proc() {1}\n" {
				empty_sink: semantic.Retained_Diagnostic_Sink
				input.diagnostics = &empty_sink
				testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Exhausted)
			}
		}
		if example.text == ordered_source && testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].message, "Expression is not used: '1'")
			testing.expect_value(t, messages[1].message, "Non-boolean condition in 'if' statement")
			index := 0
			for node in nodes {
				if node.kind == .Literal_Expression {
					testing.expect_value(t, messages[index].severity, diagnostic.Severity.Error)
					testing.expect_value(t, messages[index].primary, node.span)
					index += 1
					if index == 2 {break}
				}
			}
			testing.expect_value(t, index, 2)
		}
		if example.text == partial_source && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expression is not used: '1'")
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Assignment_Statement)], u64(1))
		}
		if example.text == branch_source && testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].message, "'or_break' only allowed in non-inline loops or 'switch' statements")
			testing.expect_value(t, messages[1].message, "'or_continue' only allowed in non-inline loops")
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[1].severity, diagnostic.Severity.Error)
		}
		if example.text == "package p\nmain :: proc() {defer (1 == 1) or_break}\n" &&
		   testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].message, "'or_break' cannot be used within a 'defer'")
			testing.expect_value(t, messages[1].message, "'or_break' only allowed in non-inline loops or 'switch' statements")
			for node in nodes {
				if node.kind == .Or_Branch_Expression {
					testing.expect_value(t, messages[0].primary, node.span)
					testing.expect_value(t, messages[1].primary.start, node.span.end - u64(len("or_break")))
					testing.expect_value(t, messages[1].primary.end, messages[1].primary.start)
					break
				}
			}
		}
		if example.text == "package p\nmain :: proc() {}\n" {
			input.diagnostics = nil
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.None)
			files[0].scope = universe
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
			files[0].scope = file
			wrong_type, wrong_type_error := semantic.artifact_integer(artifact, true, 64)
			if !testing.expect_value(t, wrong_type_error, semantic.Error.None) {return}
			if !testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[0].symbol, wrong_type), semantic.Error.None) {return}
			testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
		}
		input.retention_owner = 0
		testing.expect_value(t, semantic.retained_check_procedure_body(input, &report), semantic.Error.Uncovered_Construct)
	}
}
