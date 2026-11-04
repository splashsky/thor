package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_target_enums.
@(test)
retained_when_uses_explicit_target_enums :: proc(t: ^testing.T) {
	text := "package p\nwhen ODIN_OS == .Windows && ODIN_ARCH == .amd64 && ODIN_ENDIAN == .Little { chosen :: 1 } else { wrong :: 1 }\n"
	bundle := check_text("target.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	initial: [1]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 0) ||
	   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator,
	}
	declarations: [1]semantic.Collected_Declaration
	report: semantic.Uncovered_Report
	count, error := semantic.retained_collect_when(input, declarations[:], &report)
	if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, count, 1) {return}
	_, chosen_error := semantic.lookup_name(artifact, file, "chosen")
	_, wrong_error := semantic.lookup_name(artifact, file, "wrong")
	testing.expect_value(t, chosen_error, semantic.Error.None)
	testing.expect_value(t, wrong_error, semantic.Error.Unresolved)
	testing.expect_value(t, report.node_total, u64(0))
}
