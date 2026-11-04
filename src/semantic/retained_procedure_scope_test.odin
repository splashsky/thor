package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

// Reference: m3_nested_procedure_capture_reject and m3_nested_procedure_shadow_lookup.
@(test)
retained_nested_procedure_authenticates_scope_and_hides_outer_variables :: proc(t: ^testing.T) {
	text := "f::proc(){g::proc(a:int)->int{h::proc(){}}}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
		{kind = .Colon, span = {1, 11, 12}}, {kind = .Colon, span = {1, 12, 13}},
		{kind = .Kw_Proc, span = {1, 13, 17}}, {kind = .Open_Paren, span = {1, 17, 18}},
		{kind = .Identifier, span = {1, 18, 19}}, {kind = .Colon, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 23}}, {kind = .Close_Paren, span = {1, 23, 24}},
		{kind = .Arrow, span = {1, 24, 26}}, {kind = .Identifier, span = {1, 26, 29}},
		{kind = .Open_Brace, span = {1, 29, 30}}, {kind = .Identifier, span = {1, 30, 31}},
		{kind = .Colon, span = {1, 31, 32}}, {kind = .Colon, span = {1, 32, 33}},
		{kind = .Kw_Proc, span = {1, 33, 37}}, {kind = .Open_Paren, span = {1, 37, 38}},
		{kind = .Close_Paren, span = {1, 38, 39}}, {kind = .Open_Brace, span = {1, 39, 40}},
		{kind = .Close_Brace, span = {1, 40, 41}}, {kind = .Close_Brace, span = {1, 41, 42}},
		{kind = .Close_Brace, span = {1, 42, 43}}, {kind = .EOF, span = {1, 43, 43}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 43}, tokens = {0, 30}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 43}, tokens = {0, 29}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 43}, tokens = {3, 29}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 43}, tokens = {3, 29}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 43}, tokens = {3, 29}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 43}, tokens = {6, 29}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 43}, tokens = {6, 29}},
		{kind = .Local_Declaration, parent = 11, span = {1, 10, 42}, tokens = {7, 28}},
		{kind = .Name_List, parent = 12, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Name, parent = 13, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Operator, parent = 12, span = {1, 11, 12}, tokens = {8, 9}},
		{kind = .Operator, parent = 12, span = {1, 12, 13}, tokens = {9, 10}},
		{kind = .Expression_List, parent = 12, span = {1, 13, 42}, tokens = {10, 28}},
		{kind = .Procedure_Expression, parent = 17, span = {1, 13, 42}, tokens = {10, 28}},
		{kind = .Procedure_Type, parent = 18, span = {1, 13, 29}, tokens = {10, 18}},
		{kind = .Operator, parent = 19, span = {1, 13, 17}, tokens = {10, 11}},
		{kind = .Parameter_List, parent = 19, span = {1, 17, 24}, tokens = {11, 16}},
		{kind = .Parameter_Declaration, parent = 21, span = {1, 18, 23}, tokens = {12, 15}},
		{kind = .Name_List, parent = 22, span = {1, 18, 19}, tokens = {12, 13}},
		{kind = .Name, parent = 23, span = {1, 18, 19}, tokens = {12, 13}},
		{kind = .Operator, parent = 22, span = {1, 19, 20}, tokens = {13, 14}},
		{kind = .Identifier_Expression, parent = 22, span = {1, 20, 23}, tokens = {14, 15}},
		{kind = .Operator, parent = 19, span = {1, 24, 26}, tokens = {16, 17}},
		{kind = .Result_List, parent = 19, span = {1, 26, 29}, tokens = {17, 18}},
		{kind = .Identifier_Expression, parent = 28, span = {1, 26, 29}, tokens = {17, 18}},
		{kind = .Region, parent = 18, span = {1, 29, 42}, tokens = {18, 28}},
		{kind = .Block_Statement, parent = 30, span = {1, 29, 42}, tokens = {18, 28}},
		{kind = .Local_Declaration, parent = 31, span = {1, 30, 41}, tokens = {19, 27}},
		{kind = .Name_List, parent = 32, span = {1, 30, 31}, tokens = {19, 20}},
		{kind = .Name, parent = 33, span = {1, 30, 31}, tokens = {19, 20}},
		{kind = .Operator, parent = 32, span = {1, 31, 32}, tokens = {20, 21}},
		{kind = .Operator, parent = 32, span = {1, 32, 33}, tokens = {21, 22}},
		{kind = .Expression_List, parent = 32, span = {1, 33, 41}, tokens = {22, 27}},
		{kind = .Procedure_Expression, parent = 37, span = {1, 33, 41}, tokens = {22, 27}},
		{kind = .Procedure_Type, parent = 38, span = {1, 33, 39}, tokens = {22, 25}},
		{kind = .Operator, parent = 39, span = {1, 33, 37}, tokens = {22, 23}},
		{kind = .Parameter_List, parent = 39, span = {1, 37, 39}, tokens = {23, 25}},
		{kind = .Region, parent = 38, span = {1, 39, 41}, tokens = {25, 27}},
		{kind = .Block_Statement, parent = 42, span = {1, 39, 41}, tokens = {25, 27}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	other_tree, other_tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, other_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&other_tree)
	other_snapshot, other_source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, other_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&other_snapshot)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	alloc_state := Return_Failure_Allocator{backing = context.allocator, remaining = 10000}
	checker, checker_error := create_retained_checker(artifact, mem.Allocator{return_failure_allocator_proc, &alloc_state})
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	handle, handle_error := retained_prepare_procedure_handle(input, &report)
	if !testing.expect_value(t, handle_error, Error.None) {return}
	info, info_error := retained_procedure_info(artifact, handle)
	if !testing.expect_value(t, info_error, Error.None) {return}
	testing.expect_value(t, info.owner, owner)
	testing.expect_value(t, info.declaring_scope, file)
	testing.expect_value(t, info.file, source.File_ID(1))
	testing.expect_value(t, info.declaration, syntax.Node_ID(2))
	testing.expect_value(t, info.expression, syntax.Node_ID(6))
	testing.expect_value(t, info.body, syntax.Node_ID(11))
	again_handle, again_handle_error := retained_prepare_procedure_handle(input, &report)
	testing.expect_value(t, again_handle_error, Error.None)
	testing.expect_value(t, again_handle, handle)
	by_owner, owner_lookup_error := retained_procedure_for_owner(artifact, owner)
	testing.expect_value(t, owner_lookup_error, Error.None)
	testing.expect_value(t, by_owner, handle)
	forged_input := input
	forged_input.node = 18
	_, forged_handle_error := retained_prepare_procedure_handle(forged_input, &report)
	testing.expect_value(t, forged_handle_error, Error.Uncovered_Construct)
	forged_input = input
	forged_input.tree = other_tree
	_, forged_handle_error = retained_prepare_procedure_handle(forged_input, &report)
	testing.expect_value(t, forged_handle_error, Error.Uncovered_Construct)
	second_snapshot, second_source_error := source.create_snapshot(2, "second", text, context.allocator)
	if !testing.expect_value(t, second_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&second_snapshot)
	second_tokens, second_nodes := tokens, nodes
	for &token in second_tokens {token.span.file = 2}
	for &item in second_nodes {item.span.file = 2}
	second_tree, second_tree_error := syntax.create_tree(second_snapshot, second_tokens[:], second_nodes[:], context.allocator)
	if !testing.expect_value(t, second_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&second_tree)
	second_file, _ := artifact_scope(artifact, pkg, .File)
	second_owner, _ := artifact_symbol(artifact, "f", second_file, .Procedure, 0, false, {2, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, second_file, {second_owner, 2, 2, 0}), Error.None)
	second_files := [?]Retained_Declaration_File{
		files[0], {file = 2, scope = second_file, snapshot = second_snapshot, tree = second_tree},
	}
	second_input := input
	second_input.tree, second_input.snapshot, second_input.scope = second_tree, second_snapshot, second_file
	second_input.retention_owner, second_input.declaration_files = second_owner, second_files[:]
	second_handle, second_handle_error := retained_prepare_procedure_handle(second_input, &report)
	testing.expect_value(t, second_handle_error, Error.None)
	testing.expect(t, second_handle != handle && second_handle != 0)
	second_info, second_info_error := retained_procedure_info(artifact, second_handle)
	testing.expect_value(t, second_info_error, Error.None)
	testing.expect_value(t, second_info.owner, second_owner)
	equal_signatures, equal_signatures_error := types_equal(artifact, info.signature, second_info.signature)
	testing.expect_value(t, equal_signatures_error, Error.None)
	testing.expect(t, equal_signatures)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	fork_info, fork_info_error := retained_procedure_info(fork, handle)
	testing.expect_value(t, fork_info_error, Error.None)
	testing.expect_value(t, fork_info, info)
	incompatible, _ := retained_typed_basic(fork, .Int)
	testing.expect_value(t, artifact_assign_symbol_type(fork, owner, incompatible), Error.None)
	_, incompatible_error := retained_procedure_info(fork, handle)
	testing.expect_value(t, incompatible_error, Error.Invalid_Value)
	_, info_error = retained_procedure_info(artifact, handle)
	testing.expect_value(t, info_error, Error.None)
	other_signature, _, signature_error := retained_prepare_procedure_signature(input, &report)
	if !testing.expect_value(t, signature_error, Error.None) {return}
	procedure_scope, _ := artifact_scope(artifact, file, .Procedure)
	body_scope, _ := artifact_scope(artifact, procedure_scope, .Block)
	alloc_state.remaining = 0
	_, _, allocation_error := retained_register_procedure_body_scope(input, body_scope, &report)
	testing.expect_value(t, allocation_error, Error.Allocation_Failed)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_bodies), 0)
	alloc_state.remaining = 10000
	bad := input
	bad.retention_owner = 0
	_, _, bad_owner_error := retained_register_procedure_body_scope(bad, body_scope, &report)
	testing.expect_value(t, bad_owner_error, Error.Uncovered_Construct)
	signature, body, register_error := retained_register_procedure_body_scope(input, body_scope, &report)
	if !testing.expect_value(t, register_error, Error.None) {return}
	testing.expect_value(t, body, syntax.Node_ID(11))
	repeated, repeated_body, repeated_error := retained_register_procedure_body_scope(input, body_scope, &report)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect_value(t, repeated, signature)
	testing.expect_value(t, repeated_body, body)
	bad = input
	bad.tree = other_tree
	_, _, bad_tree_error := retained_register_procedure_body_scope(bad, body_scope, &report)
	testing.expect_value(t, bad_tree_error, Error.Uncovered_Construct)
	bad = input
	bad.snapshot = other_snapshot
	_, _, bad_snapshot_error := retained_register_procedure_body_scope(bad, body_scope, &report)
	testing.expect_value(t, bad_snapshot_error, Error.Uncovered_Construct)

	global, _ := artifact_symbol(artifact, "value", pkg, .Constant, 0, false, {})
	_, _ = artifact_symbol(artifact, "value", body_scope, .Variable, 0, false, {})
	_, _ = artifact_symbol(artifact, "hidden", body_scope, .Variable, 0, false, {})
	self, _ := artifact_symbol(artifact, "g", body_scope, .Constant, 0, false, {})
	nested := input
	nested.node, nested.scope, nested.enclosing_procedure = 18, body_scope, signature
	child_input := nested
	child_input.node = 12
	is_child, child_error := retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, is_child)
	is_child, child_error = retained_is_direct_procedure_body_child(nested, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, !is_child)
	child_input.enclosing_procedure = other_signature
	is_child, child_error = retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, !is_child)
	alloc_state.remaining = 0
	_, _, _, nested_allocation_error := retained_prepare_nested_procedure(nested, &report)
	testing.expect_value(t, nested_allocation_error, Error.Allocation_Failed)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).nested_procedures), 0)
	alloc_state.remaining = 10000
	nested_signature, nested_body, nested_scope, nested_error := retained_prepare_nested_procedure(nested, &report)
	if !testing.expect_value(t, nested_error, Error.None) {return}
	testing.expect_value(t, nested_body, syntax.Node_ID(31))
	nested_info, nested_info_error := type_info(artifact, nested_signature)
	if !testing.expect_value(t, nested_info_error, Error.None) {return}
	parameter, parameter_error := lookup_name(artifact, nested_info.params, "a")
	testing.expect_value(t, parameter_error, Error.None)
	testing.expect(t, parameter != 0)
	found, lookup_error := lookup_name(artifact, nested_scope, "hidden")
	testing.expect_value(t, lookup_error, Error.Unresolved)
	testing.expect_value(t, found, Symbol_ID(0))
	found, lookup_error = lookup_name(artifact, nested_scope, "value")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, global)
	found, lookup_error = lookup_name(artifact, nested_scope, "g")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, self)
	again_signature, again_body, again_scope, again_error := retained_prepare_nested_procedure(nested, &report)
	testing.expect_value(t, again_error, Error.None)
	testing.expect_value(t, again_signature, nested_signature)
	testing.expect_value(t, again_body, nested_body)
	testing.expect_value(t, again_scope, nested_scope)

	_, _ = artifact_symbol(artifact, "a", nested_scope, .Variable, 0, false, {})
	nested_body_scope, _ := artifact_scope(artifact, nested_scope, .Block)
	body_signature, registered_body, body_error := retained_register_nested_procedure_body_scope(nested, nested_body_scope, &report)
	if !testing.expect_value(t, body_error, Error.None) {return}
	testing.expect_value(t, body_signature, nested_signature)
	testing.expect_value(t, registered_body, nested_body)
	repeat_signature, repeat_body, repeat_error := retained_register_nested_procedure_body_scope(nested, nested_body_scope, &report)
	testing.expect_value(t, repeat_error, Error.None)
	testing.expect_value(t, repeat_signature, nested_signature)
	testing.expect_value(t, repeat_body, nested_body)
	bad_root := nested
	bad_root.enclosing_procedure = 0
	_, _, wrong_registration_error := retained_register_procedure_body_scope(bad_root, nested_body_scope, &report)
	testing.expect_value(t, wrong_registration_error, Error.Uncovered_Construct)
	deeper := nested
	deeper.node, deeper.scope, deeper.enclosing_procedure = 38, nested_body_scope, nested_signature
	child_input = deeper
	child_input.node = 32
	is_child, child_error = retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, is_child)
	child_input.tree = other_tree
	is_child, child_error = retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, !is_child)
	_, _, deeper_scope, deeper_error := retained_prepare_nested_procedure(deeper, &report)
	if !testing.expect_value(t, deeper_error, Error.None) {return}
	found, lookup_error = lookup_name(artifact, deeper_scope, "a")
	testing.expect_value(t, lookup_error, Error.Unresolved)
	testing.expect_value(t, found, Symbol_ID(0))
	found, lookup_error = lookup_name(artifact, deeper_scope, "value")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, global)
	duplicate_body, _ := artifact_scope(artifact, nested_scope, .Block)
	_, _, duplicate_error := retained_register_nested_procedure_body_scope(nested, duplicate_body, &report)
	testing.expect_value(t, duplicate_error, Error.Uncovered_Construct)

	wrong_scope, _ := artifact_scope(artifact, body_scope, .Block)
	forged := nested
	forged.scope = wrong_scope
	_, _, _, forged_error := retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.enclosing_procedure = other_signature
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	_, _, forged_body_error := retained_register_nested_procedure_body_scope(forged, nested_body_scope, &report)
	testing.expect_value(t, forged_body_error, Error.Uncovered_Construct)
	forged = nested
	forged.retention_owner = 0
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.tree = other_tree
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	_, _, forged_body_error = retained_register_nested_procedure_body_scope(forged, nested_body_scope, &report)
	testing.expect_value(t, forged_body_error, Error.Uncovered_Construct)
	forged = nested
	forged.snapshot = other_snapshot
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.node = 6
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)

	dirty_procedure, _ := artifact_scope(artifact, file, .Procedure)
	dirty_body, _ := artifact_scope(artifact, dirty_procedure, .Block)
	_, _ = artifact_symbol(artifact, "dirty", dirty_body, .Variable, 0, false, {})
	_, _, dirty_error := retained_register_procedure_body_scope(input, dirty_body, &report)
	testing.expect_value(t, dirty_error, Error.Uncovered_Construct)

	shadow_procedure, _ := artifact_scope(artifact, file, .Procedure)
	shadow_body, _ := artifact_scope(artifact, shadow_procedure, .Block)
	shadow_signature, _, shadow_register_error := retained_register_procedure_body_scope(input, shadow_body, &report)
	if !testing.expect_value(t, shadow_register_error, Error.None) {return}
	_, _ = artifact_symbol(artifact, "int", shadow_body, .Variable, 0, false, {})
	shadowed := nested
	shadowed.scope, shadowed.enclosing_procedure = shadow_body, shadow_signature
	_, _, _, shadow_error := retained_prepare_nested_procedure(shadowed, &report)
	testing.expect_value(t, shadow_error, Error.Uncovered_Construct)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).nested_procedures), 2)

	retained_release_procedure_body_scope(checker, body_scope)
	retained_release_procedure_body_scope(checker, body_scope)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_bodies), 1)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).nested_procedures), 0)
	child_input = nested
	child_input.node = 12
	is_child, child_error = retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, !is_child)
	_, _, _, released_error := retained_prepare_nested_procedure(deeper, &report)
	testing.expect_value(t, released_error, Error.Uncovered_Construct)
	child_input = shadowed
	child_input.node = 12
	is_child, child_error = retained_is_direct_procedure_body_child(child_input, &report)
	testing.expect_value(t, child_error, Error.None)
	testing.expect(t, is_child)
	retained_release_procedure_body_scope(checker, shadow_body)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_bodies), 0)
	destroy_retained_checker(&checker)
	surviving, surviving_error := retained_procedure_info(artifact, handle)
	testing.expect_value(t, surviving_error, Error.None)
	testing.expect_value(t, surviving, info)
}
