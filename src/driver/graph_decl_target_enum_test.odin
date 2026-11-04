package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_target_enums.
@(test)
retained_expression_uses_explicit_target_enums :: proc(t: ^testing.T) {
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

	// Reference: m3decl_when_universe_binding and m3decl_when_shadow_cycle.
	retained_when_universe_names_require_complete_unshadowed_sources :: proc(t: ^testing.T) {
		for example, index in ([?]struct {text: string, attested, selected, extra_scope: bool}{
			{"package p\nwhen ODIN_OS == .Windows && ODIN_ARCH == .amd64 { selected :: 1 } else { wrong :: 1 }\n", true, true, false},
			{"package p\nT :: struct { ODIN_OS: int }\nwhen (ODIN_OS) == (.Windows) { selected :: 1 } else { wrong :: 1 }\n", true, true, false},
			{"package p\nwhen #config(FEATURE, true) { selected :: 1 }\n", true, true, false},
			{"package p\nwhen (#config((FEATURE), (true))) { selected :: 1 }\n", true, true, false},
			{"package p\nwhen !ODIN_BEDROCK { selected :: 1 }\n", true, true, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 }\n", false, false, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 }\n", true, false, true},
			{"package p\nwhen ODIN_OS == .Windows { ODIN_OS :: false }\n", true, false, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 } else { ODIN_OS :: false }\n", true, false, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 }\nODIN_OS :: false\n", true, false, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 }\nwhen 1 == 2 { using x: Unknown }\n", true, false, false},
			{"package p\nwhen ODIN_OS == .Windows { selected :: 1 }\nwhen 1 == 2 { foreign import \"system:example.lib\" }\n", true, false, false},
		}) {
			bundle := check_text("target.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, {bedrock_known = true}), semantic.Error.None) {return}
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			if example.extra_scope {
				_, scope_error := semantic.artifact_scope(artifact, pkg, .File)
				if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
			}
			initial: [1]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
			if !testing.expect(t, collect_error == .None && collected.first_kind == .When_Statement) {return}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				conditional_sources_complete = example.attested,
			}

			retained_when_universe_names_scan_sibling_files :: proc(t: ^testing.T) {
				first := check_text("first.odin", "package p\nwhen ODIN_OS == .Windows { selected :: 1 }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
				second := check_text("second.odin", "package p\nwhen false { ODIN_OS :: false }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
				defer check_free(&first)
				defer check_free(&second)
				bundles := [?]^Check_Bundle{&first, &second}
				trees: [2]syntax.Tree
				defer for &tree in trees {syntax.destroy_tree(&tree)}
				for bundle, i in bundles {
					if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
					nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
					tree, error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
					if !testing.expect_value(t, error, syntax.Error.None) {return}
					trees[i] = tree
				}
				artifact, artifact_error := semantic.create_artifact(context.allocator)
				if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
				defer semantic.destroy_artifact(&artifact)
				checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
				if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
				defer semantic.destroy_retained_checker(&checker)
				universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
				if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
				pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
				files: [2]semantic.Retained_Declaration_File
				for bundle, i in bundles {
					scope, scope_error := semantic.artifact_scope(artifact, pkg, .File)
					if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
					files[i] = {file = source.File_ID(i + 1), scope = scope, snapshot = bundle.snapshot, tree = trees[i]}
				}
				declarations: [1]semantic.Collected_Declaration
				collected, collect_error := semantic.collect_file_declarations(artifact, pkg, files[0].scope, first.snapshot, trees[0], declarations[:])
				if !testing.expect(t, collect_error == .None && collected.first_kind == .When_Statement) {return}
				input := semantic.Retained_Check_Input{
					checker = checker, tree = trees[0], scope = files[0].scope, node = collected.first.id,
					snapshot = first.snapshot, description = default_check_description(), scratch = context.allocator,
					declaration_files = files[:], conditional_sources_complete = true,
				}
				report: semantic.Uncovered_Report
				count, error := semantic.retained_collect_when(input, declarations[:], &report)
				testing.expect(t, error == .Uncovered_Construct && count == 0)
			}
			if index == 0 {retained_when_universe_names_scan_sibling_files(t)}
			declarations: [1]semantic.Collected_Declaration
			report: semantic.Uncovered_Report
			count, error := semantic.retained_collect_when(input, declarations[:], &report)
			if example.selected {
				testing.expect(t, error == .None && count == 1)
				input.node = 1
				complete, proof_error := semantic.retained_package_bindings_enumerated(input)
				testing.expect(t, proof_error == .None && complete)
			} else {
				testing.expect(t, error == .Uncovered_Construct && count == 0)
			}
		}
	}
	retained_when_universe_names_require_complete_unshadowed_sources(t)
	declarations: [1]semantic.Collected_Declaration
	report: semantic.Uncovered_Report
	count, error := semantic.retained_collect_when(input, declarations[:], &report)
	if !testing.expect_value(t, error, semantic.Error.Uncovered_Construct) ||
	   !testing.expect_value(t, count, 0) {return}
	operator, operator_error := syntax.first_child(tree, input.node)
	if !testing.expect_value(t, operator_error, syntax.Error.None) {return}
	condition, condition_error := syntax.next_sibling(tree, operator)
	if !testing.expect_value(t, condition_error, syntax.Error.None) {return}
	expression, expression_error := syntax.first_child(tree, condition)
	if !testing.expect_value(t, expression_error, syntax.Error.None) {return}
	part, part_error := syntax.node(tree, expression)
	if !testing.expect_value(t, part_error, syntax.Error.None) {return}
	if part.kind == .Value_Region {
		expression, expression_error = syntax.first_child(tree, expression)
		if !testing.expect_value(t, expression_error, syntax.Error.None) {return}
	}
	input.node = expression
	operand, expression_check_error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, expression_check_error, semantic.Error.None) ||
	   !testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant) {return}
	output: [32]u8
	formatted, format_error := semantic.retained_exact_format(checker, operand.exact, 32, output[:], context.allocator)
	testing.expect_value(t, format_error, semantic.Error.None)
	testing.expect_value(t, formatted, "true")
}
