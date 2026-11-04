package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_variadic_body and its wrapped form.
@(test)
retained_concrete_variadic_parameter_is_a_slice_in_body :: proc(t: ^testing.T) {
		text := "f::proc(xs:..int)->[]int{return xs}"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
			{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
			{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 10}},
			{kind = .Colon, span = {1, 10, 11}}, {kind = .Range, span = {1, 11, 13}},
			{kind = .Identifier, span = {1, 13, 16}}, {kind = .Close_Paren, span = {1, 16, 17}},
			{kind = .Arrow, span = {1, 17, 19}}, {kind = .Open_Bracket, span = {1, 19, 20}},
			{kind = .Close_Bracket, span = {1, 20, 21}}, {kind = .Identifier, span = {1, 21, 24}},
			{kind = .Open_Brace, span = {1, 24, 25}}, {kind = .Kw_Return, span = {1, 25, 31}},
			{kind = .Identifier, span = {1, 32, 34}}, {kind = .Close_Brace, span = {1, 34, 35}},
			{kind = .EOF, span = {1, 35, 35}},
		}
		nodes := [?]syntax.Node{
			{.File, 0, {1, 0, 35}, {0, 19}}, {.Value_Declaration, 1, {1, 0, 35}, {0, 18}},
			{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 35}, {3, 18}},
			{.Expression_List, 4, {1, 3, 35}, {3, 18}}, {.Procedure_Expression, 5, {1, 3, 35}, {3, 18}},
			{.Procedure_Type, 6, {1, 3, 24}, {3, 14}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
			{.Parameter_List, 7, {1, 7, 17}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 16}, {5, 9}},
			{.Name_List, 10, {1, 8, 10}, {5, 6}}, {.Name, 11, {1, 8, 10}, {5, 6}},
			{.Operator, 10, {1, 10, 11}, {6, 7}}, {.Variadic_Type, 10, {1, 11, 16}, {7, 9}},
			{.Operator, 14, {1, 11, 13}, {7, 8}}, {.Identifier_Expression, 14, {1, 13, 16}, {8, 9}},
			{.Operator, 7, {1, 17, 19}, {10, 11}}, {.Result_List, 7, {1, 19, 24}, {11, 14}},
			{.Slice_Type, 18, {1, 19, 24}, {11, 14}}, {.Type_Parameters, 19, {1, 19, 21}, {11, 13}},
			{.Identifier_Expression, 19, {1, 21, 24}, {13, 14}}, {.Region, 6, {1, 24, 35}, {14, 18}},
			{.Block_Statement, 22, {1, 24, 35}, {14, 18}}, {.Return_Statement, 23, {1, 25, 34}, {15, 17}},
			{.Operator, 24, {1, 25, 31}, {15, 16}}, {.Expression_List, 24, {1, 32, 34}, {16, 17}},
			{.Identifier_Expression, 26, {1, 32, 34}, {16, 17}},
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
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
			retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(),
			scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		error := retained_check_procedure_body(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		report = {}
		signature, body, signature_error := retained_prepare_procedure_signature(input, &report)
		if !testing.expect_value(t, signature_error, Error.None) {return}
		procedure_scope, scope_error := artifact_scope(artifact, file, .Procedure)
		if !testing.expect_value(t, scope_error, Error.None) {return}
		testing.expect_value(t, retained_body_bind_signature(input, signature, procedure_scope), Error.None)
		input.unverified_package_scope = true
		error = retained_check_prepared_body(input, signature, body, procedure_scope, &report)
		testing.expectf(t, error == .None, "body: %v, first %v at %v", error, report.first_kind, report.first)
		testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_generic_variadic_parameter_is_a_slice_in_body :: proc(t: ^testing.T) {
	text := "f::proc(xs:..$T)->[]T{return xs}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 10}},
		{kind = .Colon, span = {1, 10, 11}}, {kind = .Range, span = {1, 11, 13}},
		{kind = .Dollar, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 15}},
		{kind = .Close_Paren, span = {1, 15, 16}}, {kind = .Arrow, span = {1, 16, 18}},
		{kind = .Open_Bracket, span = {1, 18, 19}}, {kind = .Close_Bracket, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 21}}, {kind = .Open_Brace, span = {1, 21, 22}},
		{kind = .Kw_Return, span = {1, 22, 28}}, {kind = .Identifier, span = {1, 29, 31}},
		{kind = .Close_Brace, span = {1, 31, 32}}, {kind = .EOF, span = {1, 32, 32}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 32}, {0, 20}}, {.Value_Declaration, 1, {1, 0, 32}, {0, 19}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 32}, {3, 19}},
		{.Expression_List, 4, {1, 3, 32}, {3, 19}}, {.Procedure_Expression, 5, {1, 3, 32}, {3, 19}},
		{.Procedure_Type, 6, {1, 3, 21}, {3, 15}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 16}, {4, 11}}, {.Parameter_Declaration, 9, {1, 8, 15}, {5, 10}},
		{.Name_List, 10, {1, 8, 10}, {5, 6}}, {.Name, 11, {1, 8, 10}, {5, 6}},
		{.Operator, 10, {1, 10, 11}, {6, 7}}, {.Variadic_Type, 10, {1, 11, 15}, {7, 10}},
		{.Operator, 14, {1, 11, 13}, {7, 8}}, {.Polymorphic_Type, 14, {1, 13, 15}, {8, 10}},
		{.Operator, 16, {1, 13, 14}, {8, 9}}, {.Name, 16, {1, 14, 15}, {9, 10}},
		{.Operator, 7, {1, 16, 18}, {11, 12}}, {.Result_List, 7, {1, 18, 21}, {12, 15}},
		{.Slice_Type, 20, {1, 18, 21}, {12, 15}}, {.Type_Parameters, 21, {1, 18, 20}, {12, 14}},
		{.Identifier_Expression, 21, {1, 20, 21}, {14, 15}}, {.Region, 6, {1, 21, 32}, {15, 19}},
		{.Block_Statement, 24, {1, 21, 32}, {15, 19}}, {.Return_Statement, 25, {1, 22, 31}, {16, 18}},
		{.Operator, 26, {1, 22, 28}, {16, 17}}, {.Expression_List, 26, {1, 29, 31}, {17, 18}},
		{.Identifier_Expression, 28, {1, 29, 31}, {17, 18}},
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
	integer, _ := retained_typed_basic(artifact, .Int)
	bindings := [?]Retained_Polymorphic_Binding{{name = "T", value = {mode = .Type, type = integer}}}
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(),
		scratch = context.allocator, diagnostics = &sink, polymorphic_bindings = bindings[:],
	}
	report: Uncovered_Report
	error := retained_check_procedure_body(input, &report)
	testing.expectf(t, error == .None, "body: %v, first %v at %v", error, report.first_kind, report.first)
	testing.expect_value(t, sink.message_count, 0)
}
