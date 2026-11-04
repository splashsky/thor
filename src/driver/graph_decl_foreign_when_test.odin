package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_foreign_when.
@(test)
retained_foreign_when_collects_active_members :: proc(t: ^testing.T) {
	text := "package p\nforeign {\nbefore: int\nwhen true { chosen: int\nwhen (true) { nested :: proc() --- } } else { inactive: int }\nafter: int\n}\n@(private=\"file\") foreign { when (true) { local: int } }\n"
	bundle := check_text("foreign_when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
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
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	declarations: [8]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect(t, collect_error == .None && collected.count == 2 && collected.binding_uncovered == 0) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, text_reader = reader,
		description = default_check_description(), scratch = context.allocator,
		declaration_files = files[:], conditional_sources_complete = true,
	}
	report: semantic.Uncovered_Report
	attempted := 0
	for node, index in nodes {
		if node.kind != .When_Statement || node.parent == 0 {continue}
		parent := nodes[int(node.parent) - 1]
		if parent.kind != .Foreign_Declaration_Block {continue}
		input.node = syntax.Node_ID(index + 1)
		count, pending, error := semantic.retained_collect_when_pending(input, declarations[collected.count:], nil, &report)
		if !testing.expect(t, error == .None && pending == 0) {return}
		collected.count += count
		attempted += 1
	}
	if !testing.expect(t, attempted == 2 && collected.count == 5) {return}
	other, _ := semantic.artifact_scope(artifact, pkg, .File)
	for name in ([?]string{"before", "chosen", "nested", "after"}) {
		_, error := semantic.lookup_name(artifact, other, name)
		testing.expect_value(t, error, semantic.Error.None)
	}
	_, local_error := semantic.lookup_name(artifact, file, "local")
	_, other_error := semantic.lookup_name(artifact, other, "local")
	_, inactive_error := semantic.lookup_name(artifact, file, "inactive")
	testing.expect_value(t, local_error, semantic.Error.None)
	testing.expect_value(t, other_error, semantic.Error.Unresolved)
	testing.expect_value(t, inactive_error, semantic.Error.Unresolved)
}
