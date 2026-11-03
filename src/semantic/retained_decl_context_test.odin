package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_declarations_restore_their_procedure_context :: proc(t: ^testing.T) {
	text := "p::true;x::y;y::true;y::false;"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 7}},
		{kind = .Semicolon, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Semicolon, span = {1, 12, 13}},
		{kind = .Identifier, span = {1, 13, 14}}, {kind = .Colon, span = {1, 14, 15}},
		{kind = .Colon, span = {1, 15, 16}}, {kind = .Identifier, span = {1, 16, 20}},
		{kind = .Semicolon, span = {1, 20, 21}}, {kind = .Identifier, span = {1, 21, 22}},
		{kind = .Colon, span = {1, 22, 23}}, {kind = .Colon, span = {1, 23, 24}},
		{kind = .Identifier, span = {1, 24, 29}}, {kind = .Semicolon, span = {1, 29, 30}},
		{kind = .EOF, span = {1, 30, 30}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 30}, tokens = {0, 21}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 7}, tokens = {0, 4}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Local_Declaration, parent = 1, span = {1, 8, 12}, tokens = {5, 9}},
		{kind = .Name_List, parent = 7, span = {1, 8, 9}, tokens = {5, 6}},
		{kind = .Name, parent = 8, span = {1, 8, 9}, tokens = {5, 6}},
		{kind = .Operator, parent = 7, span = {1, 9, 10}, tokens = {6, 7}},
		{kind = .Operator, parent = 7, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Expression_List, parent = 7, span = {1, 11, 12}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 11, 12}, tokens = {8, 9}},
		{kind = .Local_Declaration, parent = 1, span = {1, 13, 20}, tokens = {10, 14}},
		{kind = .Name_List, parent = 14, span = {1, 13, 14}, tokens = {10, 11}},
		{kind = .Name, parent = 15, span = {1, 13, 14}, tokens = {10, 11}},
		{kind = .Operator, parent = 14, span = {1, 14, 15}, tokens = {11, 12}},
		{kind = .Operator, parent = 14, span = {1, 15, 16}, tokens = {12, 13}},
		{kind = .Expression_List, parent = 14, span = {1, 16, 20}, tokens = {13, 14}},
		{kind = .Identifier_Expression, parent = 19, span = {1, 16, 20}, tokens = {13, 14}},
		{kind = .Local_Declaration, parent = 1, span = {1, 21, 29}, tokens = {15, 19}},
		{kind = .Name_List, parent = 21, span = {1, 21, 22}, tokens = {15, 16}},
		{kind = .Name, parent = 22, span = {1, 21, 22}, tokens = {15, 16}},
		{kind = .Operator, parent = 21, span = {1, 22, 23}, tokens = {16, 17}},
		{kind = .Operator, parent = 21, span = {1, 23, 24}, tokens = {17, 18}},
		{kind = .Expression_List, parent = 21, span = {1, 24, 29}, tokens = {18, 19}},
		{kind = .Identifier_Expression, parent = 26, span = {1, 24, 29}, tokens = {18, 19}},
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
	outer, _ := artifact_scope(artifact, file, .Procedure)
	inner, _ := artifact_scope(artifact, outer, .Nested)
	outer_params, _ := artifact_scope(artifact, outer, .Block)
	outer_results, _ := artifact_scope(artifact, outer, .Block)
	inner_params, _ := artifact_scope(artifact, inner, .Block)
	inner_results, _ := artifact_scope(artifact, inner, .Block)
	outer_proc, outer_error := retained_proc_type(artifact, outer_params, outer_results, "")
	inner_proc, inner_error := retained_proc_type(artifact, inner_params, inner_results, "")
	if !testing.expect_value(t, outer_error, Error.None) || !testing.expect_value(t, inner_error, Error.None) {return}
	p, _ := artifact_symbol(artifact, "p", pkg, .Constant, 0, false, {1, 0, 1})
	x, _ := artifact_symbol(artifact, "x", outer, .Constant, 0, false, {1, 8, 9})
	y, _ := artifact_symbol(artifact, "y", outer, .Constant, 0, false, {1, 13, 14})
	shadow, _ := artifact_symbol(artifact, "y", inner, .Constant, 0, false, {1, 21, 22})
	package_decl := Collected_Declaration{p, 1, 2, 0}
	outer_decl := Collected_Declaration{x, 1, 7, 0}
	y_decl := Collected_Declaration{y, 1, 14, 0}
	shadow_decl := Collected_Declaration{shadow, 1, 21, 0}
	if !testing.expect_value(t, retained_register_declaration(checker, file, package_decl), Error.None) ||
	   !testing.expect_value(t, retained_register_lexical_declaration(checker, file, outer_decl), Error.None) ||
	   !testing.expect_value(t, retained_register_lexical_declaration(checker, file, y_decl, outer_proc), Error.None) ||
	   !testing.expect_value(t, retained_register_lexical_declaration(checker, file, shadow_decl, inner_proc), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = inner, node = 1, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		declaration_files = files[:], enclosing_procedure = inner_proc, context_availability = .Available,
	}
	report: Uncovered_Report
	_, unknown_error := retained_resolve_declaration(input, x, &report)
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_lexical_declaration(checker, file, outer_decl, Type_ID(999)), Error.Invalid_Type)
	testing.expect_value(t, retained_register_lexical_declaration(checker, file, outer_decl, outer_proc), Error.None)
	testing.expect_value(t, retained_register_lexical_declaration(checker, file, outer_decl, inner_proc), Error.Invalid_Value)
	data := (^Retained_Checker_Data)(checker)
	foreign_input := input
	foreign_input.foreign_syntax = true
	foreign_input.foreign_proc_declaration = 2
	foreign_input.foreign_default_convention = "contextless"
	ordinary_input, ordinary_error := retained_declaration_input(foreign_input, data.declarations[0], files[0], &report)
	testing.expect_value(t, ordinary_error, Error.None)
	testing.expect(t, !ordinary_input.foreign_syntax)
	testing.expect_value(t, ordinary_input.foreign_proc_declaration, syntax.Node_ID(0))
	testing.expect_value(t, ordinary_input.foreign_default_convention, "")
	for expectation in ([?]struct {index: int, scope: Scope_ID, procedure: Type_ID}{
		{0, file, 0}, {1, outer, outer_proc}, {3, inner, inner_proc},
	}) {
		context_input, context_error := retained_declaration_input(input, data.declarations[expectation.index], files[0], &report)
		testing.expect_value(t, context_error, Error.None)
		testing.expect_value(t, context_input.scope, expectation.scope)
		testing.expect_value(t, context_input.enclosing_procedure, expectation.procedure)
		testing.expect_value(t, context_input.context_availability, Retained_Context_Availability.Unknown)
	}
	for expectation in ([?]struct {symbol: Symbol_ID, value: string}{{p, "true"}, {x, "true"}, {shadow, "false"}}) {
		operand, resolution_error := retained_resolve_declaration(input, expectation.symbol, &report)
		if !testing.expect_value(t, resolution_error, Error.None) ||
		   !testing.expect_value(t, operand.mode, Addressing_Mode.Constant) {return}
		output: [32]u8
		formatted, format_error := retained_exact_format(checker, operand.exact, 32, output[:], context.allocator)
		testing.expect_value(t, format_error, Error.None)
		testing.expect_value(t, formatted, expectation.value)
	}
}
