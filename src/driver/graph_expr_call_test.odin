package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_builtin_dispatch.
@(test)
retained_call_dispatches_resolved_builtin_ids :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nx :: len(\"x\")\ny :: intrinsics.mem_zero(nil, 0)\nz :: true(1)\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics), semantic.Error.None) {return}
	_, import_error := semantic.collect_retained_import(checker, file, intrinsics, "intrinsics", {1, 0, 1})
	if !testing.expect_value(t, import_error, semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		name := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		entries: [1]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = entries[:]}
		switch name {
		case "len(\"x\")", "intrinsics.mem_zero(nil, 0)":
			expected := semantic.Builtin_ID(semantic.Builtin_Kind.Len)
			if name != "len(\"x\")" {expected = semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Mem_Zero)}
			direct_entries: [1]semantic.Builtin_Uncovered
			direct_report := semantic.Uncovered_Report{builtins = direct_entries[:]}
			direct, direct_error := semantic.check_retained_builtin(input, expected, &direct_report)
			routed, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, direct_error)
			testing.expect_value(t, report.builtin_total, direct_report.builtin_total)
			testing.expect_value(t, report.builtin_count, direct_report.builtin_count)
			testing.expect_value(t, report.node_total, direct_report.node_total)
			if direct_report.builtin_count != 0 {
				testing.expect_value(t, entries[0], direct_entries[0])
				testing.expect_value(t, entries[0].id, expected)
				testing.expect_value(t, entries[0].first, node.span)
			}
			if error == .None {testing.expect_value(t, routed.mode, direct.mode)}
		case "true(1)":
			_, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, report.builtin_total, u64(0))
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Call_Expression)], u64(1))
		case:
			testing.expect(t, false)
		}
		found += 1
	}
	testing.expect_value(t, found, 3)
}
