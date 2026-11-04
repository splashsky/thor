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
	text := "f::proc(xs:..$T)->[]T{return xs}\nf(..a)\nf(a)\nf(xs=a)"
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
		{kind = .Close_Brace, span = {1, 31, 32}}, {kind = .Identifier, span = {1, 33, 34}},
		{kind = .Open_Paren, span = {1, 34, 35}}, {kind = .Range, span = {1, 35, 37}},
		{kind = .Identifier, span = {1, 37, 38}}, {kind = .Close_Paren, span = {1, 38, 39}},
		{kind = .Identifier, span = {1, 40, 41}}, {kind = .Open_Paren, span = {1, 41, 42}},
		{kind = .Identifier, span = {1, 42, 43}}, {kind = .Close_Paren, span = {1, 43, 44}},
		{kind = .Identifier, span = {1, 45, 46}}, {kind = .Open_Paren, span = {1, 46, 47}},
		{kind = .Identifier, span = {1, 47, 49}}, {kind = .Assign, span = {1, 49, 50}},
		{kind = .Identifier, span = {1, 50, 51}}, {kind = .Close_Paren, span = {1, 51, 52}},
		{kind = .EOF, span = {1, 52, 52}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 52}, {0, 35}}, {.Value_Declaration, 1, {1, 0, 32}, {0, 19}},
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
		{.Call_Expression, 1, {1, 33, 39}, {19, 24}}, {.Identifier_Expression, 30, {1, 33, 34}, {19, 20}},
		{.Argument_List, 30, {1, 34, 39}, {20, 24}}, {.Spread_Argument, 32, {1, 35, 38}, {21, 23}},
		{.Operator, 33, {1, 35, 37}, {21, 22}}, {.Identifier_Expression, 33, {1, 37, 38}, {22, 23}},
		{.Call_Expression, 1, {1, 40, 44}, {24, 28}}, {.Identifier_Expression, 36, {1, 40, 41}, {24, 25}},
		{.Argument_List, 36, {1, 41, 44}, {25, 28}}, {.Identifier_Expression, 38, {1, 42, 43}, {26, 27}},
		{.Call_Expression, 1, {1, 45, 52}, {28, 34}}, {.Identifier_Expression, 40, {1, 45, 46}, {28, 29}},
		{.Argument_List, 40, {1, 46, 52}, {29, 34}}, {.Named_Argument, 42, {1, 47, 51}, {30, 33}},
		{.Identifier_Expression, 43, {1, 47, 49}, {30, 31}}, {.Operator, 43, {1, 49, 50}, {31, 32}},
		{.Identifier_Expression, 43, {1, 50, 51}, {32, 33}},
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
	slice, slice_error := artifact_slice(artifact, integer)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	caller_scope, caller_scope_error := artifact_scope(artifact, file, .Block)
	if !testing.expect_value(t, caller_scope_error, Error.None) {return}
	argument, argument_error := artifact_symbol(artifact, "a", caller_scope, .Variable, slice, false, {1, 37, 38})
	if !testing.expect_value(t, argument_error, Error.None) {return}
	testing.expect_value(t, retained_register_lexical_operand(checker, argument, .Value), Error.None)
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	input.scope, input.node, input.retention_owner = caller_scope, 30, 0
	input.runtime_scope, input.context_availability = runtime, .Available
	input.polymorphic_bindings = nil
	report = {}
	result, call_error := check_retained_expression(input, &report)
	testing.expectf(t, call_error == .None, "call: %v, first %v at %v", call_error, report.first_kind, report.first)
	if call_error == .None {
		equal, equal_error := types_equal(artifact, result.type, slice)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	_, repeated_error := check_retained_expression(input, &report)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	input.node = 36
	_, nonspread_error := check_retained_expression(input, &report)
	testing.expect_value(t, nonspread_error, Error.Uncovered_Construct)
	input.node = 40
	report = {}
	named_result, named_error := check_retained_expression(input, &report)
	testing.expectf(t, named_error == .None, "named call: %v, first %v", named_error, report.first_kind)
	if named_error == .None {
		equal, equal_error := types_equal(artifact, named_result.type, slice)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	distinct_type, distinct_error := artifact_distinct(artifact, slice)
	if !testing.expect_value(t, distinct_error, Error.None) {return}
	distinct_scope, _ := artifact_scope(artifact, file, .Block)
	distinct_argument, _ := artifact_symbol(artifact, "a", distinct_scope, .Variable, distinct_type, false, {1, 37, 38})
	testing.expect_value(t, retained_register_lexical_operand(checker, distinct_argument, .Value), Error.None)
	input.scope, input.node = distinct_scope, 30
	report = {}
	_, distinct_call_error := check_retained_expression(input, &report)
	testing.expect_value(t, distinct_call_error, Error.Uncovered_Construct)
}
