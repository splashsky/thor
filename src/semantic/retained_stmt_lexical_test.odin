package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3stmt_nested_scope_visibility.
@(test)
retained_nested_lexical_scope_follows_capture_boundary :: proc(t: ^testing.T) {
	spec := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.Block_Statement, 2},
		{.Expression_Statement, 3}, {.Expression_List, 4}, {.Procedure_Expression, 5},
		{.Block_Statement, 6}, {.Expression_Statement, 7}, {.Expression_List, 8},
		{.Identifier_Expression, 9},
	}
	snapshot, tree, valid := retained_flow_test_tree(spec[:])
	if !testing.expect(t, valid) {return}
	defer source.destroy_snapshot(&snapshot)
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	outer_scope, _ := artifact_scope(artifact, file, .Procedure)
	outer_block, _ := artifact_scope(artifact, outer_scope, .Block)
	inner_scope, _ := artifact_scope(artifact, outer_block, .Nested)
	inner_block, _ := artifact_scope(artifact, inner_scope, .Block)
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	global, _ := artifact_symbol(artifact, "x", pkg, .Constant, 0, false, {})
	constant, _ := artifact_symbol(artifact, "c", outer_block, .Constant, 0, false, {})
	_, _ = artifact_symbol(artifact, "x", outer_block, .Variable, 0, false, {})
	outer := Retained_Lexical_Body_Data{tree = tree, snapshot = snapshot, body = 3,
	                                   procedure_scope = outer_scope, signature = signature}
	outer.scopes = make([dynamic]Retained_Lexical_Scope, 0, 0, context.allocator)
	defer delete(outer.scopes)
	input := Retained_Check_Input{
		checker = checker, tree = tree, snapshot = snapshot, scope = outer_block, node = 5,
		enclosing_procedure = signature, lexical_body = Retained_Lexical_Body(&outer),
		scratch = context.allocator, conditional_lookup_guard = true,
	}
	testing.expect_value(t, retained_body_note_lexical_scope(input, outer_scope, 3), Error.None)
	testing.expect_value(t, retained_body_note_lexical_scope(input, outer_block, 3), Error.None)
	inner := Retained_Lexical_Body_Data{
		tree = tree, snapshot = snapshot, body = 7, procedure_scope = inner_scope,
		signature = signature, parent = Retained_Lexical_Body(&outer), parent_scope = outer_block,
		parent_node = 5, expression = 6,
	}
	inner.scopes = make([dynamic]Retained_Lexical_Scope, 0, 0, context.allocator)
	defer delete(inner.scopes)
	input.scope, input.node, input.lexical_body = inner_block, 10, Retained_Lexical_Body(&inner)
	testing.expect_value(t, retained_body_note_lexical_scope(input, inner_scope, 7), Error.None)
	testing.expect_value(t, retained_body_note_lexical_scope(input, inner_block, 7), Error.None)
	report: Uncovered_Report
	found, lookup_error := retained_lookup_checked(input, "c", &report)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, constant)
	file_info := Retained_Declaration_File{file = 1, scope = file, snapshot = snapshot, tree = tree}
	declaration := Retained_Declaration{
		collected = {constant, 1, 4, 0}, file_scope = file, declaring_scope = outer_block,
		enclosing_procedure = signature,
	}
	restored, restore_error := retained_declaration_input(input, declaration, file_info, &report)
	testing.expect_value(t, restore_error, Error.None)
	testing.expect_value(t, restored.lexical_body, Retained_Lexical_Body(&outer))
	declaration.declaring_scope = file
	restored, restore_error = retained_declaration_input(input, declaration, file_info, &report)
	testing.expect_value(t, restore_error, Error.None)
	testing.expect(t, restored.lexical_body == nil)
	_, lookup_error = retained_lookup_checked(input, "x", &report)
	testing.expect_value(t, lookup_error, Error.Uncovered_Construct)
	input.conditional_lookup_guard = false
	found, lookup_error = retained_lookup_checked(input, "x", &report)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, global)
}
