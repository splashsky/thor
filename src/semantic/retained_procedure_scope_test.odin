package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

// Reference: m3_nested_procedure_capture_reject and m3_nested_procedure_shadow_lookup.
@(test)
retained_nested_procedure_authenticates_scope_and_hides_outer_variables :: proc(t: ^testing.T) {
	text := "f::proc(){g::proc(a:int)->int{}}"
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
		{kind = .Open_Brace, span = {1, 29, 30}}, {kind = .Close_Brace, span = {1, 30, 31}},
		{kind = .Close_Brace, span = {1, 31, 32}}, {kind = .EOF, span = {1, 32, 32}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 32}, tokens = {0, 22}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 32}, tokens = {0, 21}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 32}, tokens = {3, 21}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 32}, tokens = {3, 21}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 32}, tokens = {3, 21}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 32}, tokens = {6, 21}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 32}, tokens = {6, 21}},
		{kind = .Local_Declaration, parent = 11, span = {1, 10, 31}, tokens = {7, 20}},
		{kind = .Name_List, parent = 12, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Name, parent = 13, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Operator, parent = 12, span = {1, 11, 12}, tokens = {8, 9}},
		{kind = .Operator, parent = 12, span = {1, 12, 13}, tokens = {9, 10}},
		{kind = .Expression_List, parent = 12, span = {1, 13, 31}, tokens = {10, 20}},
		{kind = .Procedure_Expression, parent = 17, span = {1, 13, 31}, tokens = {10, 20}},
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
		{kind = .Region, parent = 18, span = {1, 29, 31}, tokens = {18, 20}},
		{kind = .Block_Statement, parent = 30, span = {1, 29, 31}, tokens = {18, 20}},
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

	wrong_scope, _ := artifact_scope(artifact, body_scope, .Block)
	forged := nested
	forged.scope = wrong_scope
	_, _, _, forged_error := retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.enclosing_procedure = other_signature
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.retention_owner = 0
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	forged = nested
	forged.tree = other_tree
	_, _, _, forged_error = retained_prepare_nested_procedure(forged, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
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
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).nested_procedures), 1)
}
