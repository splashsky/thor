package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_foreign_empty_private and m3decl_foreign_empty_private_wrapped.
@(test)
retained_empty_foreign_block_checks_unresolved_visibility :: proc(t: ^testing.T) {
	text := "package p\n@(private = 1) foreign {}\n"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 9}, origin = 2},
		{kind = .Semicolon, span = {1, 9, 9}, origin = 3, synthetic = true},
		{kind = .At, span = {1, 10, 11}, origin = 4},
		{kind = .Open_Paren, span = {1, 11, 12}, origin = 5},
		{kind = .Identifier, span = {1, 12, 19}, origin = 6},
		{kind = .Assign, span = {1, 20, 21}, origin = 8},
		{kind = .Integer, span = {1, 22, 23}, origin = 10},
		{kind = .Close_Paren, span = {1, 23, 24}, origin = 11},
		{kind = .Kw_Foreign, span = {1, 25, 32}, origin = 13},
		{kind = .Open_Brace, span = {1, 33, 34}, origin = 15},
		{kind = .Close_Brace, span = {1, 34, 35}, origin = 16},
		{kind = .Semicolon, span = {1, 35, 35}, origin = 17, synthetic = true},
		{kind = .EOF, span = {1, 36, 36}, origin = 18},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 36}, tokens = {0, 14}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 9}, tokens = {1, 2}},
		{kind = .Attributed_Declaration, parent = 1, span = {1, 10, 35}, tokens = {3, 13}},
		{kind = .Attribute_List, parent = 4, span = {1, 10, 24}, tokens = {3, 9}},
		{kind = .Attribute_Group, parent = 5, span = {1, 10, 24}, tokens = {3, 9}},
		{kind = .Operator, parent = 6, span = {1, 10, 11}, tokens = {3, 4}},
		{kind = .Attribute_Argument_List, parent = 6, span = {1, 11, 24}, tokens = {4, 9}},
		{kind = .Attribute_Entry, parent = 8, span = {1, 12, 23}, tokens = {5, 8}},
		{kind = .Name, parent = 9, span = {1, 12, 19}, tokens = {5, 6}},
		{kind = .Operator, parent = 9, span = {1, 20, 21}, tokens = {6, 7}},
		{kind = .Value_Region, parent = 9, span = {1, 22, 23}, tokens = {7, 8}},
		{kind = .Literal_Expression, parent = 12, span = {1, 22, 23}, tokens = {7, 8}},
		{kind = .Region, parent = 4, span = {1, 25, 35}, tokens = {9, 12}},
		{kind = .Foreign_Block_Declaration, parent = 14, span = {1, 25, 35}, tokens = {9, 12}},
		{kind = .Operator, parent = 15, span = {1, 25, 32}, tokens = {9, 10}},
		{kind = .Foreign_Body_Region, parent = 15, span = {1, 33, 35}, tokens = {10, 12}},
		{kind = .Foreign_Declaration_Block, parent = 17, span = {1, 33, 35}, tokens = {10, 12}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	blocks: [1]Retained_Pending_Foreign_Block
	pending := Retained_Pending_Foreign{blocks = blocks[:]}
	collected, collect_error := collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, snapshot, tree, nil, &pending,
	)
	if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && pending.block_count == 1) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	messages: [1]diagnostic.Message
	diagnostic_text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
	evaluations := 0
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 15, snapshot = snapshot,
		description = target.windows_amd64(), declaration_files = files[:], diagnostics = &sink,
		number_reader = {user_data = &evaluations, decode = retained_config_test_number}, scratch = context.allocator,
	}
	report: Uncovered_Report
	valid, error := retained_check_foreign_block(input, &pending, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !valid && sink.message_count == 1)
	if sink.message_count == 1 {
		testing.expect_value(t, messages[0].message, "'private'  expects no parameter, or a string literal containing \"file\" or \"package\"")
		testing.expect_value(t, messages[0].primary, source.Span{1, 22, 23})
	}

	member_snapshot, member_snapshot_error := source.create_snapshot(1, "input", "package p\n@(private = 1) foreign { x: int }\n", context.allocator)
	if !testing.expect_value(t, member_snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&member_snapshot)
	member_tokens: [17]syntax.Token
	copy(member_tokens[:11], tokens[:11])
	member_tokens[11] = {kind = .Identifier, span = {1, 35, 36}, origin = 17}
	member_tokens[12] = {kind = .Colon, span = {1, 36, 37}, origin = 18}
	member_tokens[13] = {kind = .Identifier, span = {1, 38, 41}, origin = 20}
	member_tokens[14] = {kind = .Close_Brace, span = {1, 42, 43}, origin = 22}
	member_tokens[15] = {kind = .Semicolon, span = {1, 43, 43}, origin = 23, synthetic = true}
	member_tokens[16] = {kind = .EOF, span = {1, 44, 44}, origin = 24}
	member_nodes: [23]syntax.Node
	copy(member_nodes[:18], nodes[:])
	member_nodes[0].span.end, member_nodes[0].tokens.end = 44, 17
	member_nodes[3].span.end, member_nodes[3].tokens.end = 43, 16
	for index in ([4]int{13, 14, 16, 17}) {
		member_nodes[index].span.end, member_nodes[index].tokens.end = 43, 15
	}
	member_nodes[18] = {kind = .Foreign_Value_Declaration, parent = 18, span = {1, 35, 41}, tokens = {11, 14}}
	member_nodes[19] = {kind = .Name_List, parent = 19, span = {1, 35, 36}, tokens = {11, 12}}
	member_nodes[20] = {kind = .Name, parent = 20, span = {1, 35, 36}, tokens = {11, 12}}
	member_nodes[21] = {kind = .Operator, parent = 19, span = {1, 36, 37}, tokens = {12, 13}}
	member_nodes[22] = {kind = .Identifier_Expression, parent = 19, span = {1, 38, 41}, tokens = {13, 14}}
	member_tree, member_tree_error := syntax.create_tree(member_snapshot, member_tokens[:], member_nodes[:], context.allocator)
	if !testing.expect_value(t, member_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&member_tree)
	other, other_error := create_artifact(context.allocator)
	if !testing.expect_value(t, other_error, Error.None) {return}
	defer destroy_artifact(&other)
	other_pkg, _ := artifact_scope(other, 0, .Package)
	other_file, _ := artifact_scope(other, other_pkg, .File)
	other_blocks: [1]Retained_Pending_Foreign_Block
	other_pending := Retained_Pending_Foreign{blocks = other_blocks[:]}
	member_declarations: [1]Collected_Declaration
	incomplete, incomplete_error := collect_retained_pending_file_foreign_declarations(
		other, other_pkg, other_file, member_snapshot, member_tree, member_declarations[:], &other_pending,
	)
	testing.expect(t, incomplete_error == .None && incomplete.binding_uncovered == 1 && other_pending.block_count == 0)
	_, unbound := lookup_name(other, other_file, "x")
	testing.expect_value(t, unbound, Error.Unresolved)
}
