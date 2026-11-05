package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_package_procedures.
@(test)
retained_package_procedure_registration :: proc(t: ^testing.T) {
	text := "package p\nworker :: proc() {}\nfirst, second :: (proc() {}), 3\nmain :: #force_inline proc() {}\nwhen 1 == 1 { active :: proc() {} } else { inactive :: proc() {} }\n"
	bundle := check_text("procedures.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [4]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 4) ||
	   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
	for expected, i in ([4]semantic.Symbol_Kind{.Procedure, .Procedure, .Constant, .Procedure}) {
		kind, error := semantic.symbol_kind(artifact, declarations[i].symbol)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, kind, expected)
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None) {return}
	}
	reserved, reserved_error := semantic.retained_check_reserved_entry(checker, pkg, declarations[3].symbol, nil)
	testing.expect_value(t, reserved_error, semantic.Error.None)
	testing.expect(t, !reserved)
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = files[0].number_reader, text_reader = files[0].text_reader,
	}
	report: semantic.Uncovered_Report
	active: [1]semantic.Collected_Declaration
	count, when_error := semantic.retained_collect_when(input, active[:], &report)
	if !testing.expect_value(t, when_error, semantic.Error.None) || !testing.expect_value(t, count, 1) {return}
	kind, kind_error := semantic.symbol_kind(artifact, active[0].symbol)
	testing.expect_value(t, kind_error, semantic.Error.None)
	testing.expect_value(t, kind, semantic.Symbol_Kind.Procedure)
	_, inactive_error := semantic.lookup_name(artifact, file, "inactive")
	testing.expect_value(t, inactive_error, semantic.Error.Unresolved)
	worker, worker_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, worker_error, semantic.Error.None)
	testing.expect_value(t, worker.mode, semantic.Addressing_Mode.Value)
	_, multiple_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
	testing.expect_value(t, multiple_error, semantic.Error.Uncovered_Construct)
	selected, selected_error := semantic.retained_resolve_declaration(input, active[0].symbol, &report)
	testing.expect_value(t, selected_error, semantic.Error.None)
	testing.expect_value(t, selected.mode, semantic.Addressing_Mode.Value)
	main, main_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, main_error, semantic.Error.None)
	testing.expect_value(t, main.mode, semantic.Addressing_Mode.Value)
	testing.expect_value(t, report.node_total, u64(1))
	value, value_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	testing.expect_value(t, value_error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
}
