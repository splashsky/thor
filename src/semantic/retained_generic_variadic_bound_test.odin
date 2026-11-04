package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_variadic_bound_type and m3generics_variadic_bound_mismatch.
@(test)
retained_generic_variadic_uses_previously_deduced_type :: proc(t: ^testing.T) {
	text := "f::proc(x:$T,xs:..T)->T{return x}\nf(a)\nf(a,a,a)\nf(a,b)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Comma, span = {1, 12, 13}},
		{kind = .Identifier, span = {1, 13, 15}}, {kind = .Colon, span = {1, 15, 16}},
		{kind = .Range, span = {1, 16, 18}}, {kind = .Identifier, span = {1, 18, 19}},
		{kind = .Close_Paren, span = {1, 19, 20}}, {kind = .Arrow, span = {1, 20, 22}},
		{kind = .Identifier, span = {1, 22, 23}}, {kind = .Open_Brace, span = {1, 23, 24}},
		{kind = .Kw_Return, span = {1, 24, 30}}, {kind = .Identifier, span = {1, 31, 32}},
		{kind = .Close_Brace, span = {1, 32, 33}}, {kind = .Identifier, span = {1, 34, 35}},
		{kind = .Open_Paren, span = {1, 35, 36}}, {kind = .Identifier, span = {1, 36, 37}},
		{kind = .Close_Paren, span = {1, 37, 38}}, {kind = .Identifier, span = {1, 39, 40}},
		{kind = .Open_Paren, span = {1, 40, 41}}, {kind = .Identifier, span = {1, 41, 42}},
		{kind = .Comma, span = {1, 42, 43}}, {kind = .Identifier, span = {1, 43, 44}},
		{kind = .Comma, span = {1, 44, 45}}, {kind = .Identifier, span = {1, 45, 46}},
		{kind = .Close_Paren, span = {1, 46, 47}}, {kind = .Identifier, span = {1, 48, 49}},
		{kind = .Open_Paren, span = {1, 49, 50}}, {kind = .Identifier, span = {1, 50, 51}},
		{kind = .Comma, span = {1, 51, 52}}, {kind = .Identifier, span = {1, 52, 53}},
		{kind = .Close_Paren, span = {1, 53, 54}}, {kind = .EOF, span = {1, 54, 54}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 54}, {0, 40}}, {.Value_Declaration, 1, {1, 0, 33}, {0, 21}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 33}, {3, 21}},
		{.Expression_List, 4, {1, 3, 33}, {3, 21}}, {.Procedure_Expression, 5, {1, 3, 33}, {3, 21}},
		{.Procedure_Type, 6, {1, 3, 23}, {3, 17}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 20}, {4, 15}}, {.Parameter_Declaration, 9, {1, 8, 12}, {5, 9}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Polymorphic_Type, 10, {1, 10, 12}, {7, 9}},
		{.Operator, 14, {1, 10, 11}, {7, 8}}, {.Name, 14, {1, 11, 12}, {8, 9}},
		{.Parameter_Declaration, 9, {1, 13, 19}, {10, 14}}, {.Name_List, 17, {1, 13, 15}, {10, 11}},
		{.Name, 18, {1, 13, 15}, {10, 11}}, {.Operator, 17, {1, 15, 16}, {11, 12}},
		{.Variadic_Type, 17, {1, 16, 19}, {12, 14}}, {.Operator, 21, {1, 16, 18}, {12, 13}},
		{.Identifier_Expression, 21, {1, 18, 19}, {13, 14}}, {.Operator, 7, {1, 20, 22}, {15, 16}},
		{.Result_List, 7, {1, 22, 23}, {16, 17}}, {.Identifier_Expression, 25, {1, 22, 23}, {16, 17}},
		{.Region, 6, {1, 23, 33}, {17, 21}}, {.Block_Statement, 27, {1, 23, 33}, {17, 21}},
		{.Return_Statement, 28, {1, 24, 32}, {18, 20}}, {.Operator, 29, {1, 24, 30}, {18, 19}},
		{.Expression_List, 29, {1, 31, 32}, {19, 20}}, {.Identifier_Expression, 31, {1, 31, 32}, {19, 20}},
		{.Call_Expression, 1, {1, 34, 38}, {21, 25}}, {.Identifier_Expression, 33, {1, 34, 35}, {21, 22}},
		{.Argument_List, 33, {1, 35, 38}, {22, 25}}, {.Identifier_Expression, 35, {1, 36, 37}, {23, 24}},
		{.Call_Expression, 1, {1, 39, 47}, {25, 33}}, {.Identifier_Expression, 37, {1, 39, 40}, {25, 26}},
		{.Argument_List, 37, {1, 40, 47}, {26, 33}}, {.Identifier_Expression, 39, {1, 41, 42}, {27, 28}},
		{.Identifier_Expression, 39, {1, 43, 44}, {29, 30}}, {.Identifier_Expression, 39, {1, 45, 46}, {31, 32}},
		{.Call_Expression, 1, {1, 48, 54}, {33, 39}}, {.Identifier_Expression, 43, {1, 48, 49}, {33, 34}},
		{.Argument_List, 43, {1, 49, 54}, {34, 39}}, {.Identifier_Expression, 45, {1, 50, 51}, {35, 36}},
		{.Identifier_Expression, 45, {1, 52, 53}, {37, 38}},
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
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	scope, _ := artifact_scope(artifact, file, .Block)
	integer, _ := retained_typed_basic(artifact, .I32)
	a, _ := artifact_symbol(artifact, "a", scope, .Variable, integer, false, {1, 36, 37})
	testing.expect_value(t, retained_register_lexical_operand(checker, a, .Value), Error.None)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	b, _ := artifact_symbol(artifact, "b", scope, .Variable, boolean, false, {1, 52, 53})
	testing.expect_value(t, retained_register_lexical_operand(checker, b, .Value), Error.None)
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
		diagnostics = &sink, runtime_scope = runtime, context_availability = .Available,
	}
	for call in ([2]syntax.Node_ID{33, 37}) {
		input.node = call
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expectf(t, error == .None, "call %v: %v, first %v at %v", call, error, report.first_kind, report.first)
		if error == .None {
			equal, equal_error := types_equal(artifact, value.type, integer)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, equal)
		}
	}
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	input.node = 43
	report: Uncovered_Report
	_, mismatch_error := check_retained_expression(input, &report)
	testing.expect_value(t, mismatch_error, Error.Uncovered_Construct)
}
