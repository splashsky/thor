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
		{"package p\nmain :: proc() {switch {case: _ = 1; case:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch {case true: _ = 1; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 1 {case: _ = 1}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch (1) {case: _ = 1}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 9223372036854775808 {case:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch (9223372036854775808) {case:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch 1 {case 1, (2): _ = 1; case 3:; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch (1) {case (1), 2: _ = 1; case (3):; case:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {x := 1; switch x {case x:; case x:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {x := 1; switch (x) {case (x):; case x:}}\n", false, .None, ""},
		{"package p\nmain :: proc() {switch 1 {case 1:; case 1:}}\n", false, .Uncovered_Construct, ""},
		{"package p\nmain :: proc() {switch (1) {case 1:; case (1):}}\n", false, .Uncovered_Construct, ""},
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
		buffer: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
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
