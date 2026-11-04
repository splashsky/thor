package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3expr_foreign_conditional_call and m3expr_or_else_deferred_call.
@(test)
retained_conditional_call_requires_foreign_deferred_proof :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, body: string, expected: semantic.Error}{
		{"foreign {target :: proc() ---; fallback :: proc()->int ---}", "_ = fallback()", .None},
		{"foreign {target :: proc() ---; fallback :: proc()->int ---}", "_ = (fallback)()", .None},
		{"foreign {target :: proc() ---; @(deferred_none=target) fallback :: proc()->int ---}", "_ = fallback()", .Uncovered_Construct},
		{"foreign {target :: proc() ---; fallback :: proc()->int ---}", "_ = alias()", .Uncovered_Construct},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = fallback()", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = (fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "x := fallback()", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "return fallback()", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "sink(fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "sink(x = (fallback()))", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = fallback() + 1", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = 1 + (fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = -(fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = fallback() if true else 1", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = 1 if true else (fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = pair() or_else fallback()", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = values[fallback()]", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = values[(fallback()):]", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "_ = cast(i64)(fallback())", .None},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "fallback()", .Uncovered_Construct},
		{"foreign {target :: proc() ---; @(require_results) fallback :: proc()->int ---}", "defer fallback()", .Uncovered_Construct},
	}) {
		prefix := "package p\n"
		middle := "\nu :: proc() {"
		suffix := "}\n"
		buffer := make([]u8, len(prefix) + len(example.text) + len(middle) + len(example.body) + len(suffix))
		defer delete(buffer)
		at := copy(buffer, prefix)
		at += copy(buffer[at:], example.text)
		at += copy(buffer[at:], middle)
		at += copy(buffer[at:], example.body)
		copy(buffer[at:], suffix)
		bundle := check_text("input.odin", string(buffer), context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		call := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, call != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [3]semantic.Collected_Declaration
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [2]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 3) {return}
		for declaration in declarations[:2] {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		if !testing.expectf(t, error == .None && valid, "foreign block: %v", error) {return}
		fallback_type, type_error := semantic.symbol_type(artifact, declarations[1].symbol)
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		alias, alias_error := semantic.artifact_symbol(artifact, "alias", file, .Variable, fallback_type, false, {})
		if !testing.expect_value(t, alias_error, semantic.Error.None) {return}
		if !testing.expect_value(t, semantic.retained_register_resolved_entity(checker, alias, .Variable), semantic.Error.None) {return}
		input.node = call
		input.conditional_call_tree, input.conditional_call_root = tree, call
		result, call_error := semantic.check_retained_expression(input, &report)
		testing.expectf(t, call_error == example.expected, "%q: got %v, wanted %v", example.body, call_error, example.expected)
		if example.expected == .None {testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)}
	}
}
