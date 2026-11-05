package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_pending_foreign_import_selection :: proc(t: ^testing.T) {
	text := "package p\nwhen true { foreign import selected \"system:a\" } else { foreign import inactive \"system:b\" }\n"
	bundle := check_text("foreign_pending.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [1]semantic.Collected_Declaration
	imports: [1]semantic.Retained_Pending_Foreign_Import
	pending := semantic.Retained_Pending_Foreign{imports = imports[:]}
	collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
	)
	if !testing.expect(t, collect_error == .None && collected.count == 0 && collected.uncovered == 0) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	for node, i in nodes {
		if node.kind == .When_Statement && node.parent == 1 {
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = syntax.Node_ID(i + 1),
				snapshot = bundle.snapshot, description = default_check_description(),
				scratch = context.allocator, declaration_files = files[:],
			}
			report: semantic.Uncovered_Report
			count, _, when_error := semantic.retained_collect_when_pending_foreign(input, declarations[:], nil, &pending, &report)
			if !testing.expect(t, when_error == .None && count == 1 && pending.import_count == 1) {return}
			testing.expect_value(t, pending.imports[0].declaration, declarations[0])
			selected, selected_error := semantic.lookup_name(artifact, file, "selected")
			_, inactive_error := semantic.lookup_name(artifact, file, "inactive")
			testing.expect(t, selected_error == .None && selected == declarations[0].symbol)
			testing.expect_value(t, inactive_error, semantic.Error.Unresolved)
			return
		}
	}
	testing.expect(t, false)
}

@(test)
retained_pending_foreign_tracks_selected_blocks_and_members :: proc(t: ^testing.T) {
	text := "package p\nforeign { a: int; when true { b: int; when false { unused: int } else { nested: int } } }\nforeign {}\nwhen true { foreign { c: int; when true { d: int } } } else { foreign { inactive: int } }\n"
	bundle := check_text("foreign_pending.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [8]semantic.Collected_Declaration
	blocks: [4]semantic.Retained_Pending_Foreign_Block
	members: [8]semantic.Retained_Pending_Foreign_Member
	whens: [4]semantic.Retained_Pending_Foreign_When
	pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:], whens = whens[:]}
	collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
	)
	if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 1) {return}
	if !testing.expect(t, pending.block_count == 2 && pending.member_count == 1 && pending.when_count == 1) {return}
	for block in pending.blocks[:pending.block_count] {
		node, node_error := syntax.node(tree, block.block.id)
		testing.expect(t, block.scope == file && node_error == .None && node.kind == .Foreign_Block_Declaration && node.span == block.block.span)
	}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, declaration_files = files[:],
		description = default_check_description(), scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	input.node = pending.whens[0].conditional.id
	added, statements, when_error := semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	if !testing.expect(t, when_error == .None && added == 2 && statements == 0) {return}
	collected.count += added
	if !testing.expect_value(t, pending.member_count, 3) {return}
	testing.expect(t, pending.whens[0].complete)
	_, _, repeated := semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	testing.expect_value(t, repeated, semantic.Error.Invalid_Value)
	for node, index in nodes {
		if node.kind == .When_Statement && node.parent != 1 && syntax.Node_ID(index + 1) != pending.whens[0].conditional.id {
			input.node = syntax.Node_ID(index + 1)
			break
		}
	}
	_, _, unrecorded := semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	testing.expect_value(t, unrecorded, semantic.Error.Uncovered_Construct)
	for node, index in nodes {
		if node.kind == .When_Statement && node.parent == 1 {input.node = syntax.Node_ID(index + 1)}
	}
	added, statements, when_error = semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	if !testing.expect(t, when_error == .None && added == 1 && statements == 0) {return}
	collected.count += added
	if !testing.expect(t, pending.block_count == 3 && pending.member_count == 4 && pending.when_count == 2) {return}
	input.node = pending.whens[1].conditional.id
	added, statements, when_error = semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	if !testing.expect(t, when_error == .None && added == 1 && statements == 0 && pending.whens[1].complete) {return}
	collected.count += added
	testing.expect_value(t, pending.member_count, 5)
	for member, index in pending.members[:pending.member_count] {
		testing.expect_value(t, member.declaration, declarations[index])
		if index < 3 {
			testing.expect_value(t, member.block, pending.blocks[0].block)
		} else {
			testing.expect_value(t, member.block, pending.blocks[2].block)
		}
	}
	for name in ([?]string{"unused", "inactive"}) {
		_, lookup_error := semantic.lookup_name(artifact, file, name)
		testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
	}
}

@(test)
retained_pending_foreign_collects_constants_and_keeps_import_obligations :: proc(t: ^testing.T) {
	text := "package p\nforeign { bad :: 1 }\nforeign import lib \"system:c\"\n"
	bundle := check_text("foreign_pending.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [2]semantic.Collected_Declaration
	blocks: [1]semantic.Retained_Pending_Foreign_Block
	members: [1]semantic.Retained_Pending_Foreign_Member
	pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
	collected, error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
	)
	testing.expect(t, error == .None && collected.count == 2 && collected.uncovered == 1 && collected.binding_uncovered == 0)
	testing.expect(t, pending.block_count == 1 && pending.member_count == 1 && members[0].declaration == declarations[0])
}

@(test)
retained_pending_foreign_requires_capacity :: proc(t: ^testing.T) {
	text := "package p\nforeign { a: int }\n"
	bundle := check_text("foreign_pending.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [1]semantic.Collected_Declaration
	pending: semantic.Retained_Pending_Foreign
	_, error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
	)
	testing.expect_value(t, error, semantic.Error.Exhausted)
}
