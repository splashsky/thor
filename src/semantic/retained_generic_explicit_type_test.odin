package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3numeric_explicit_type_parameter and its wrapped form.
@(test)
retained_explicit_type_argument_retains_type_info :: proc(t: ^testing.T) {
	text := "f::proc($T:typeid,x:T)->T{return x}\nf(u64,v)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Dollar, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 17}}, {kind = .Comma, span = {1, 17, 18}},
		{kind = .Identifier, span = {1, 18, 19}}, {kind = .Colon, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 21}}, {kind = .Close_Paren, span = {1, 21, 22}},
		{kind = .Arrow, span = {1, 22, 24}}, {kind = .Identifier, span = {1, 24, 25}},
		{kind = .Open_Brace, span = {1, 25, 26}}, {kind = .Kw_Return, span = {1, 26, 32}},
		{kind = .Identifier, span = {1, 33, 34}}, {kind = .Close_Brace, span = {1, 34, 35}},
		{kind = .Identifier, span = {1, 36, 37}}, {kind = .Open_Paren, span = {1, 37, 38}},
		{kind = .Identifier, span = {1, 38, 41}}, {kind = .Comma, span = {1, 41, 42}},
		{kind = .Identifier, span = {1, 42, 43}}, {kind = .Close_Paren, span = {1, 43, 44}},
		{kind = .EOF, span = {1, 44, 44}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 44}, {0, 27}}, {.Value_Declaration, 1, {1, 0, 35}, {0, 20}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 35}, {3, 20}},
		{.Expression_List, 4, {1, 3, 35}, {3, 20}}, {.Procedure_Expression, 5, {1, 3, 35}, {3, 20}},
		{.Procedure_Type, 6, {1, 3, 25}, {3, 16}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 22}, {4, 14}}, {.Parameter_Declaration, 9, {1, 8, 17}, {5, 9}},
		{.Name_List, 10, {1, 8, 10}, {5, 7}}, {.Polymorphic_Name, 11, {1, 8, 10}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 10}, {6, 7}},
		{.Operator, 10, {1, 10, 11}, {7, 8}}, {.Identifier_Expression, 10, {1, 11, 17}, {8, 9}},
		{.Parameter_Declaration, 9, {1, 18, 21}, {10, 13}}, {.Name_List, 17, {1, 18, 19}, {10, 11}},
		{.Name, 18, {1, 18, 19}, {10, 11}}, {.Operator, 17, {1, 19, 20}, {11, 12}},
		{.Identifier_Expression, 17, {1, 20, 21}, {12, 13}}, {.Operator, 7, {1, 22, 24}, {14, 15}},
		{.Result_List, 7, {1, 24, 25}, {15, 16}}, {.Identifier_Expression, 23, {1, 24, 25}, {15, 16}},
		{.Region, 6, {1, 25, 35}, {16, 20}}, {.Block_Statement, 25, {1, 25, 35}, {16, 20}},
		{.Return_Statement, 26, {1, 26, 34}, {17, 19}}, {.Operator, 27, {1, 26, 32}, {17, 18}},
		{.Expression_List, 27, {1, 33, 34}, {18, 19}}, {.Identifier_Expression, 29, {1, 33, 34}, {18, 19}},
		{.Call_Expression, 1, {1, 36, 44}, {20, 26}}, {.Identifier_Expression, 31, {1, 36, 37}, {20, 21}},
		{.Argument_List, 31, {1, 37, 44}, {21, 26}}, {.Identifier_Expression, 33, {1, 38, 41}, {22, 23}},
		{.Identifier_Expression, 33, {1, 42, 43}, {24, 25}},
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
	function, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {function, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	scope, _ := artifact_scope(artifact, file, .Block)
	integer, _ := retained_typed_basic(artifact, .U64)
	variable, _ := artifact_symbol(artifact, "v", scope, .Variable, integer, false, {1, 42, 43})
	testing.expect_value(t, retained_register_lexical_operand(checker, variable, .Value), Error.None)
	caller, _ := artifact_symbol(artifact, "caller", pkg, .Procedure, 0, false, {})
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 31, snapshot = snapshot,
		declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
		diagnostics = &sink, runtime_scope = runtime, context_availability = .Available, retention_owner = caller,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	equal, equal_error := types_equal(artifact, value.type, integer)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	type_info_count := 0
	for index in 0..<count {
		dependency, dependency_error := retention_dependency_at(artifact, index)
		if !testing.expect_value(t, dependency_error, Error.None) {return}
		if dependency.reason != .Type_Info {continue}
		type_info_count += 1
		testing.expect_value(t, dependency.owner, caller)
		testing.expect_value(t, dependency.span, source.Span{1, 38, 41})
		same, same_error := types_equal(artifact, dependency.type, integer)
		testing.expect_value(t, same_error, Error.None)
		testing.expect(t, same)
	}
	testing.expect_value(t, type_info_count, 1)
}
