package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_default_deduced and its wrapped form.
@(test)
retained_generic_default_uses_deduced_type :: proc(t: ^testing.T) {
	text := "f::proc(x:$T,y:T=0)->T{return x}\nf(a)\nf(x=a)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Comma, span = {1, 12, 13}},
		{kind = .Identifier, span = {1, 13, 14}}, {kind = .Colon, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 15, 16}}, {kind = .Assign, span = {1, 16, 17}},
		{kind = .Integer, span = {1, 17, 18}}, {kind = .Close_Paren, span = {1, 18, 19}},
		{kind = .Arrow, span = {1, 19, 21}}, {kind = .Identifier, span = {1, 21, 22}},
		{kind = .Open_Brace, span = {1, 22, 23}}, {kind = .Kw_Return, span = {1, 23, 29}},
		{kind = .Identifier, span = {1, 30, 31}}, {kind = .Close_Brace, span = {1, 31, 32}},
		{kind = .Identifier, span = {1, 33, 34}}, {kind = .Open_Paren, span = {1, 34, 35}},
		{kind = .Identifier, span = {1, 35, 36}}, {kind = .Close_Paren, span = {1, 36, 37}},
		{kind = .Identifier, span = {1, 38, 39}}, {kind = .Open_Paren, span = {1, 39, 40}},
		{kind = .Identifier, span = {1, 40, 41}}, {kind = .Assign, span = {1, 41, 42}},
		{kind = .Identifier, span = {1, 42, 43}}, {kind = .Close_Paren, span = {1, 43, 44}},
		{kind = .EOF, span = {1, 44, 44}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 44}, {0, 33}}, {.Value_Declaration, 1, {1, 0, 32}, {0, 22}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 32}, {3, 22}},
		{.Expression_List, 4, {1, 3, 32}, {3, 22}}, {.Procedure_Expression, 5, {1, 3, 32}, {3, 22}},
		{.Procedure_Type, 6, {1, 3, 22}, {3, 18}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 19}, {4, 16}}, {.Parameter_Declaration, 9, {1, 8, 12}, {5, 9}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Polymorphic_Type, 10, {1, 10, 12}, {7, 9}},
		{.Operator, 14, {1, 10, 11}, {7, 8}}, {.Name, 14, {1, 11, 12}, {8, 9}},
		{.Parameter_Declaration, 9, {1, 13, 18}, {10, 15}}, {.Name_List, 17, {1, 13, 14}, {10, 11}},
		{.Name, 18, {1, 13, 14}, {10, 11}}, {.Operator, 17, {1, 14, 15}, {11, 12}},
		{.Identifier_Expression, 17, {1, 15, 16}, {12, 13}}, {.Operator, 17, {1, 16, 17}, {13, 14}},
		{.Literal_Expression, 17, {1, 17, 18}, {14, 15}}, {.Operator, 7, {1, 19, 21}, {16, 17}},
		{.Result_List, 7, {1, 21, 22}, {17, 18}}, {.Identifier_Expression, 25, {1, 21, 22}, {17, 18}},
		{.Region, 6, {1, 22, 32}, {18, 22}}, {.Block_Statement, 27, {1, 22, 32}, {18, 22}},
		{.Return_Statement, 28, {1, 23, 31}, {19, 21}}, {.Operator, 29, {1, 23, 29}, {19, 20}},
		{.Expression_List, 29, {1, 30, 31}, {20, 21}}, {.Identifier_Expression, 31, {1, 30, 31}, {20, 21}},
		{.Call_Expression, 1, {1, 33, 37}, {22, 26}}, {.Identifier_Expression, 33, {1, 33, 34}, {22, 23}},
		{.Argument_List, 33, {1, 34, 37}, {23, 26}}, {.Identifier_Expression, 35, {1, 35, 36}, {24, 25}},
		{.Call_Expression, 1, {1, 38, 44}, {26, 32}}, {.Identifier_Expression, 37, {1, 38, 39}, {26, 27}},
		{.Argument_List, 37, {1, 39, 44}, {27, 32}}, {.Named_Argument, 39, {1, 40, 43}, {28, 31}},
		{.Identifier_Expression, 40, {1, 40, 41}, {28, 29}}, {.Operator, 40, {1, 41, 42}, {29, 30}},
		{.Identifier_Expression, 40, {1, 42, 43}, {30, 31}},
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
	files := [?]Retained_Declaration_File{{
		file = 1, scope = file, snapshot = snapshot, tree = tree,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}}
	integer, _ := retained_typed_basic(artifact, .Int)
	scope, _ := artifact_scope(artifact, file, .Block)
	argument, _ := artifact_symbol(artifact, "a", scope, .Variable, integer, false, {1, 35, 36})
	testing.expect_value(t, retained_register_lexical_operand(checker, argument, .Value), Error.None)
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 33, snapshot = snapshot,
		declaration_files = files[:], description = target.windows_amd64(),
		scratch = context.allocator, diagnostics = &sink, runtime_scope = runtime,
		context_availability = .Available, number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expectf(t, error == .None, "call: %v, first %v at %v", error, report.first_kind, report.first)
	if error == .None {
		equal, equal_error := types_equal(artifact, value.type, integer)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	testing.expect_value(t, sink.message_count, 0)
	input.node = 37
	report = {}
	named_value, named_error := check_retained_expression(input, &report)
	testing.expectf(t, named_error == .None, "named call: %v, first %v at %v", named_error, report.first_kind, report.first)
	if named_error == .None {
		equal, equal_error := types_equal(artifact, named_value.type, integer)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	input.node = 33
	boolean, _ := retained_typed_basic(artifact, .Bool)
	boolean_scope, _ := artifact_scope(artifact, file, .Block)
	boolean_argument, _ := artifact_symbol(artifact, "a", boolean_scope, .Variable, boolean, false, {1, 35, 36})
	testing.expect_value(t, retained_register_lexical_operand(checker, boolean_argument, .Value), Error.None)
	input.scope = boolean_scope
	report = {}
	_, invalid_default := check_retained_expression(input, &report)
	testing.expect_value(t, invalid_default, Error.Uncovered_Construct)
}
