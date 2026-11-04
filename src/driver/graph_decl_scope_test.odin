package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_package_bindings_verify_collection_and_mutation :: proc(t: ^testing.T) {
	first := check_text("first.odin", "package p\n@(private=\"file\") local :: 1\n@(private) hidden :: 2\nforeign import c \"system:c\"\nforeign c { @(link_name=\"x\") x :: proc() ---; value: int }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("second.odin", "package p\nsibling :: 3\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	if !testing.expect(t, first.front_parsed != nil && second.front_parsed != nil) {return}
	first_nodes := (^Parsed_Unit_Data)(first.front_parsed).file_nodes
	second_nodes := (^Parsed_Unit_Data)(second.front_parsed).file_nodes
	first_tree, first_error := syntax.create_tree(first.snapshot, first.front_input[:first.front_input_count], first_nodes, context.allocator)
	if !testing.expect_value(t, first_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&first_tree)
	second_tree, second_error := syntax.create_tree(second.snapshot, second.front_input[:second.front_input_count], second_nodes, context.allocator)
	if !testing.expect_value(t, second_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&second_tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	first_scope, _ := semantic.artifact_scope(artifact, pkg, .File)
	reader := semantic.Text_Literal_Reader{user_data = &first, decode = graph_decode_text_literal}
	declarations: [16]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(
		artifact, pkg, first_scope, first.snapshot, first_tree, declarations[:], reader,
	)
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 5) {return}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = first_scope, snapshot = first.snapshot, tree = first_tree, text_reader = reader},
		{},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = first_tree, scope = first_scope, node = 1, snapshot = first.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:1],
	}
	complete, error := semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && complete)

	second_scope, _ := semantic.artifact_scope(artifact, pkg, .File)
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && !complete)
	second_result, second_collect_error := semantic.collect_retained_pending_file_declarations(
		artifact, pkg, second_scope, second.snapshot, second_tree, declarations[:],
	)
	if !testing.expect_value(t, second_collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, second_result.count, 1) {return}
	files[1] = {file = 2, scope = second_scope, snapshot = second.snapshot, tree = second_tree}
	input.declaration_files = files[:]
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && complete)

	saved_file := files[1]
	files[1] = files[0]
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && !complete)
	files[1] = saved_file
	files[1].snapshot = first.snapshot
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .Invalid_Value && !complete)
	files[1].snapshot = second.snapshot
	_, symbol_error := semantic.artifact_symbol(artifact, "extra", pkg, .Constant, 0, false, source.Span{})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && !complete)
}

@(test)
retained_package_bindings_reject_unresolved_using_and_when :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nwhen true { int :: 1 }\n",
		"package p\nusing x: int\n",
		"package p\nforeign { when true { x: int } }\n",
		"package p\nforeign import \"system:c\"\n",
		"package p\nx :: 1\n",
	}) {
		bundle := check_text("unknown.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {syntax.destroy_tree(&tree); check_free(&bundle); return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {
			semantic.destroy_artifact(&artifact); syntax.destroy_tree(&tree); check_free(&bundle); return
		}
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [16]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if testing.expect_value(t, collect_error, semantic.Error.None) {
			if text == "package p\nusing x: int\n" || text == "package p\nforeign { when true { x: int } }\n" {
				testing.expect(t, collected.binding_uncovered != 0)
			}
			if text == "package p\nx :: 1\n" {
				target, target_error := semantic.artifact_scope(artifact, universe, .Package)
				if testing.expect_value(t, target_error, semantic.Error.None) {
					testing.expect_value(t, semantic.artifact_using(artifact, file, target, 0, {}), semantic.Error.None)
				}
			}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			}
			complete, error := semantic.retained_package_bindings_complete(input)
			testing.expectf(t, error == .None && !complete, "unexpected proof for %s: %v", text, error)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}

@(test)
retained_package_bindings_require_selected_when_declarations :: proc(t: ^testing.T) {
	text := "package p\nwhen 1 == 1 { selected :: 1 } else { inactive :: 2 }\n"
	bundle := check_text("when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [4]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 0) {return}
	when_node := syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind == .When_Statement && node.parent == 1 {when_node = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, when_node != 0) {return}
	number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = number_reader},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = when_node, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = number_reader,
	}
	complete, error := semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && !complete)
	report: semantic.Uncovered_Report
	count, when_error := semantic.retained_collect_when(input, declarations[:], &report)
	if !testing.expect_value(t, when_error, semantic.Error.None) || !testing.expect_value(t, count, 1) {return}
	complete, error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, error == .None && complete)
	_, lookup_error := semantic.lookup_name(artifact, file, "inactive")
	testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
}

@(test)
retained_collection_applies_file_visibility_tags :: proc(t: ^testing.T) {
	first := check_text("private.odin", "#+private file\n#+private package\npackage p\nlocal :: 1\n@(private=\"package\") shared :: 2\nforeign { external :: proc() --- }\nwhen 1 == 1 { conditional :: 3 }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("other.odin", "package p\nlocal :: 4\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	files: [2]semantic.Retained_Declaration_File
	declarations: [16]semantic.Collected_Declaration
	when_node := syntax.Node_ID(0)
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		files[i] = {file = source.File_ID(i + 1), snapshot = bundle.snapshot, tree = tree,
			text_reader = {user_data = bundle, decode = graph_decode_text_literal},
			number_reader = {user_data = bundle, decode = graph_decode_number_literal}}
		files[i].scope, _ = semantic.artifact_scope(artifact, pkg, .File)
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, files[i].scope, bundle.snapshot, tree, declarations[:], files[i].text_reader)
		if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
		if i == 0 {
			testing.expect_value(t, collected.uncovered, 1)
			testing.expect_value(t, collected.binding_uncovered, 0)
			for node, index in nodes {
				if node.kind == .When_Statement && node.parent == 1 {when_node = syntax.Node_ID(index + 1)}
			}
		}
	}
	defer {
		for &file in files {syntax.destroy_tree(&file.tree)}
	}
	if !testing.expect(t, when_node != 0) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, scope = files[0].scope, snapshot = files[0].snapshot, tree = files[0].tree,
		node = when_node, scratch = context.allocator, description = default_check_description(),
		number_reader = files[0].number_reader, text_reader = files[0].text_reader, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	count, when_error := semantic.retained_collect_when(input, declarations[:], &report)
	testing.expect_value(t, when_error, semantic.Error.None)
	testing.expect_value(t, count, 1)
	for name in ([?]string{"local", "external", "conditional"}) {
		_, in_first := semantic.lookup_name(artifact, files[0].scope, name)
		_, in_second := semantic.lookup_name(artifact, files[1].scope, name)
		testing.expect_value(t, in_first, semantic.Error.None)
		testing.expect_value(t, in_second, semantic.Error.None if name == "local" else semantic.Error.Unresolved)
	}
	_, exported, shared_error := semantic.lookup_package_member(artifact, pkg, "shared")
	testing.expect(t, shared_error == .None && !exported)
	complete, proof_error := semantic.retained_package_bindings_complete(input)
	testing.expect(t, proof_error == .None && complete)
}

@(test)
retained_package_bindings_require_attributed_import :: proc(t: ^testing.T) {
	first := check_text("imports.odin", "package p\n@(require) import local \"core:fmt\"\n@(require) import \"core:fmt\"\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("sibling.odin", "package p\nx :: 1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	target, _ := semantic.artifact_scope(artifact, universe, .Package)
	files: [2]semantic.Retained_Declaration_File
	defer {for &file in files {syntax.destroy_tree(&file.tree)}}
	declarations: [4]semantic.Collected_Declaration
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		files[i] = {file = source.File_ID(i + 1), snapshot = bundle.snapshot, tree = tree}
		files[i].scope, _ = semantic.artifact_scope(artifact, pkg, .File)
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, files[i].scope, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
		testing.expect_value(t, collected.binding_uncovered, 0)
		if i == 0 {testing.expect_value(t, collected.uncovered, 2)}
	}
	input := semantic.Retained_Check_Input{
		checker = checker, scope = files[0].scope, snapshot = files[0].snapshot, tree = files[0].tree,
		node = 1, scratch = context.allocator, description = default_check_description(), declaration_files = files[:],
	}
	complete, proof_error := semantic.retained_package_bindings_complete(input)
	testing.expect(t, proof_error == .None && !complete)
	span, span_ok := graph_import_span(&first, 0)
	if !testing.expect(t, span_ok) {return}
	_, import_error := semantic.collect_retained_import(checker, files[0].scope, target, "local", span)
	if !testing.expect_value(t, import_error, semantic.Error.None) {return}
	complete, proof_error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, proof_error == .None && !complete)
	span, span_ok = graph_import_span(&first, 1)
	if !testing.expect(t, span_ok) {return}
	_, import_error = semantic.collect_retained_import(checker, files[0].scope, target, "fmt", span)
	if !testing.expect_value(t, import_error, semantic.Error.None) {return}
	complete, proof_error = semantic.retained_package_bindings_complete(input)
	testing.expect(t, proof_error == .None && complete)
	_, sibling_error := semantic.lookup_name(artifact, files[1].scope, "local")
	testing.expect_value(t, sibling_error, semantic.Error.Unresolved)
}
