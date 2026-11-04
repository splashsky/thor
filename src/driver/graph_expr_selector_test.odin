package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3_import_alias and m3decl_intrinsics.
@(test)
retained_package_selector_resolves_direct_members :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\nx :: local.value\ny :: intrinsics.mem_copy\nz :: local.len\nw :: local.secret\nq :: intrinsics.is_package_imported(\"p\")\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package child\nvalue :: 42\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		error: syntax.Error
		trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	child, _ := semantic.artifact_scope(artifact, universe, .Package)
	intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	child_file, _ := semantic.artifact_scope(artifact, child, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics), semantic.Error.None) {return}
	_, local_error := semantic.collect_retained_import(checker, file, child, "local", {1, 0, 1})
	_, intrinsic_error := semantic.collect_retained_import(checker, file, intrinsics, "intrinsics", {1, 0, 1})
	testing.expect_value(t, local_error, semantic.Error.None)
	testing.expect_value(t, intrinsic_error, semantic.Error.None)
	declarations: [1]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, child, child_file, second.snapshot, trees[1], declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, child_file, declarations[0]), semantic.Error.None) {return}
	_, private_error := semantic.artifact_symbol(artifact, "secret", child, .Constant, 0, true, {2, 0, 1})
	testing.expect_value(t, private_error, semantic.Error.None)
	owner, owner_error := semantic.artifact_symbol(artifact, "owner", pkg, .Constant, 0, false, {1, 0, 1})
	testing.expect_value(t, owner_error, semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{
		{file = 2, scope = child_file, snapshot = second.snapshot, tree = trees[1],
		 number_reader = {user_data = &second, decode = graph_decode_number_literal},
		 text_reader = {user_data = &second, decode = graph_decode_text_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = trees[0], scope = file, snapshot = first.snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
		retention_owner = owner, text_reader = {user_data = &first, decode = graph_decode_text_literal},
	}
	view, view_error := source.view(first.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	nodes := (^Parsed_Unit_Data)(first.front_parsed).file_nodes
	found := 0
	for node, i in nodes {
		if node.kind != .Selector_Expression {continue}
		name := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		switch name {
		case "local.value":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
			testing.expect_value(t, value.symbol, declarations[0].symbol)
			buffer: [32]u8
			text, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, text, "42")
			dependency, dependency_error := semantic.retention_dependency_at(artifact, 0)
			testing.expect_value(t, dependency_error, semantic.Error.None)
			testing.expect_value(t, dependency.owner, owner)
			testing.expect_value(t, dependency.symbol, declarations[0].symbol)
			testing.expect_value(t, dependency.reason, semantic.Retention_Dependency_Reason.Reference)
			testing.expect_value(t, dependency.span, source.Span{1, node.span.end - 5, node.span.end})
		case "intrinsics.mem_copy":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Builtin)
			testing.expect_value(t, value.builtin, semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Mem_Copy))
		case "intrinsics.is_package_imported":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Builtin)
			testing.expect_value(t, value.builtin, semantic.Builtin_ID(semantic.Builtin_Kind.Intrinsic_Is_Package_Imported))
		case "local.len", "local.secret":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, report.node_total, u64(1))
		case:
			testing.expect(t, false)
		}
		if error == .None {testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})}
		found += 1
	}
	testing.expect_value(t, found, 5)
	names := [?]string{"p", "runtime"}
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		uncovered: [1]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = uncovered[:]}
		_, unknown_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, unknown_error, semantic.Error.Uncovered_Construct)
		input.package_inventory = {selected_graph_complete = true, names = names[:]}
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		buffer: [32]u8
		text, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, text, "true")
	}
	count, count_error := semantic.retention_dependency_count(artifact)
	testing.expect_value(t, count_error, semantic.Error.None)
	testing.expect_value(t, count, 1)
}
