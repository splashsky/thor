package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_value_parameter_body and m3generics_value_call_nonconstant.
@(test)
retained_generic_body_preserves_value_parameter_as_constant :: proc(t: ^testing.T) {
	text := "f::proc($N:$T)->T{return N}\nf(3)\nf(4)\nf(a)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Dollar, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
		{kind = .Dollar, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Close_Paren, span = {1, 13, 14}}, {kind = .Arrow, span = {1, 14, 16}},
		{kind = .Identifier, span = {1, 16, 17}}, {kind = .Open_Brace, span = {1, 17, 18}},
		{kind = .Kw_Return, span = {1, 18, 24}}, {kind = .Identifier, span = {1, 25, 26}},
		{kind = .Close_Brace, span = {1, 26, 27}}, {kind = .Identifier, span = {1, 28, 29}},
		{kind = .Open_Paren, span = {1, 29, 30}}, {kind = .Integer, span = {1, 30, 31}},
		{kind = .Close_Paren, span = {1, 31, 32}}, {kind = .Identifier, span = {1, 33, 34}},
		{kind = .Open_Paren, span = {1, 34, 35}}, {kind = .Integer, span = {1, 35, 36}},
		{kind = .Close_Paren, span = {1, 36, 37}}, {kind = .Identifier, span = {1, 38, 39}},
		{kind = .Open_Paren, span = {1, 39, 40}}, {kind = .Identifier, span = {1, 40, 41}},
		{kind = .Close_Paren, span = {1, 41, 42}}, {kind = .EOF, span = {1, 42, 42}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 42}, {0, 30}}, {.Value_Declaration, 1, {1, 0, 27}, {0, 17}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 27}, {3, 17}},
		{.Expression_List, 4, {1, 3, 27}, {3, 17}}, {.Procedure_Expression, 5, {1, 3, 27}, {3, 17}},
		{.Procedure_Type, 6, {1, 3, 17}, {3, 13}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 14}, {4, 11}}, {.Parameter_Declaration, 9, {1, 8, 13}, {5, 10}},
		{.Name_List, 10, {1, 8, 10}, {5, 7}}, {.Polymorphic_Name, 11, {1, 8, 10}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 10}, {6, 7}},
		{.Operator, 10, {1, 10, 11}, {7, 8}}, {.Polymorphic_Type, 10, {1, 11, 13}, {8, 10}},
		{.Operator, 16, {1, 11, 12}, {8, 9}}, {.Name, 16, {1, 12, 13}, {9, 10}},
		{.Operator, 7, {1, 14, 16}, {11, 12}}, {.Result_List, 7, {1, 16, 17}, {12, 13}},
		{.Identifier_Expression, 20, {1, 16, 17}, {12, 13}}, {.Region, 6, {1, 17, 27}, {13, 17}},
		{.Block_Statement, 22, {1, 17, 27}, {13, 17}}, {.Return_Statement, 23, {1, 18, 26}, {14, 16}},
		{.Operator, 24, {1, 18, 24}, {14, 15}}, {.Expression_List, 24, {1, 25, 26}, {15, 16}},
		{.Identifier_Expression, 26, {1, 25, 26}, {15, 16}},
		{.Call_Expression, 1, {1, 28, 32}, {17, 21}}, {.Identifier_Expression, 28, {1, 28, 29}, {17, 18}},
		{.Argument_List, 28, {1, 29, 32}, {18, 21}}, {.Literal_Expression, 30, {1, 30, 31}, {19, 20}},
		{.Call_Expression, 1, {1, 33, 37}, {21, 25}}, {.Identifier_Expression, 32, {1, 33, 34}, {21, 22}},
		{.Argument_List, 32, {1, 34, 37}, {22, 25}}, {.Literal_Expression, 34, {1, 35, 36}, {23, 24}},
		{.Call_Expression, 1, {1, 38, 42}, {25, 29}}, {.Identifier_Expression, 36, {1, 38, 39}, {25, 26}},
		{.Argument_List, 36, {1, 39, 42}, {26, 29}}, {.Identifier_Expression, 38, {1, 40, 41}, {27, 28}},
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
	exact, exact_error := retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_test_int("3"))
	if !testing.expect_value(t, exact_error, Error.None) {return}
	bindings := [?]Retained_Polymorphic_Binding{
		{name = "N", value = {mode = .Constant, type = integer, exact = exact}},
		{name = "T", value = {mode = .Type, type = integer}},
	}
	messages: [1]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(),
		scratch = context.allocator, diagnostics = &sink, polymorphic_bindings = bindings[:],
	}
	report: Uncovered_Report
	scope, scope_error := retained_body_polymorphic_scope(input, &report)
	testing.expectf(t, scope_error == .None, "scope: %v, first %v", scope_error, report.first_kind)
	if scope_error == .None {
		_, _, signature_error := retained_prepare_procedure_signature(input, &report, scope)
		testing.expectf(t, signature_error == .None, "signature: %v, first %v", signature_error, report.first_kind)
	}
	report = {}
	error := retained_check_procedure_body(input, &report)
	testing.expectf(t, error == .None, "body: %v, first %v at %v", error, report.first_kind, report.first)
	testing.expect_value(t, sink.message_count, 0)
	bindings[0].value.mode = .Value
	report = {}
	testing.expect_value(t, retained_check_procedure_body(input, &report), Error.Invalid_Value)
	bindings[0].value.mode = .Constant
	boolean, boolean_error := retained_typed_basic(artifact, .Bool)
	testing.expect_value(t, boolean_error, Error.None)
	bindings[1].value.type = boolean
	report = {}
	testing.expect_value(t, retained_check_procedure_body(input, &report), Error.Uncovered_Construct)
	call_scope, _ := artifact_scope(artifact, file, .Block)
	variable, _ := artifact_symbol(artifact, "a", call_scope, .Variable, integer, false, {1, 40, 41})
	testing.expect_value(t, retained_register_lexical_operand(checker, variable, .Value), Error.None)
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	input.scope, input.node, input.retention_owner = call_scope, 28, 0
	input.polymorphic_bindings = nil
	input.runtime_scope, input.context_availability = runtime, .Available
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	report = {}
	call, call_error := check_retained_expression(input, &report)
	testing.expectf(t, call_error == .None, "call: %v, first %v at %v", call_error, report.first_kind, report.first)
	if call_error == .None {
		equal, equal_error := types_equal(artifact, call.type, integer)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	_, repeated_error := check_retained_expression(input, &report)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 1)
	input.node = 32
	_, other_error := check_retained_expression(input, &report)
	testing.expect_value(t, other_error, Error.None)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 2)
	input.node = 36
	input.diagnostics = nil
	_, unreported_error := check_retained_expression(input, &report)
	testing.expect_value(t, unreported_error, Error.Uncovered_Construct)
	input.diagnostics = &sink
	report = {}
	variable_value, variable_error := check_retained_expression(input, &report)
	testing.expect_value(t, variable_error, Error.None)
	testing.expect_value(t, variable_value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Expected a constant value for this polymorphic name parameter, got a")
		testing.expect_value(t, messages[0].primary, source.Span{1, 40, 41})
	}
	other_scope, _ := artifact_scope(artifact, file, .Block)
	float, _ := retained_typed_basic(artifact, .F32)
	wrong_type, _ := artifact_symbol(artifact, "a", other_scope, .Variable, float, false, {1, 40, 41})
	testing.expect_value(t, retained_register_lexical_operand(checker, wrong_type, .Value), Error.None)
	input.scope = other_scope
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	handled, mismatch_error := retained_generic_nonconstant_value(input, 39, integer, owner, {1, 38, 39}, &report)
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect(t, handled)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Expected a constant value for this polymorphic name parameter, got a")
		testing.expect_value(t, messages[0].primary, source.Span{1, 40, 41})
	}
}
