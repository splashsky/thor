package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_any_int_concrete, m3generics_group_poly_any_int.
@(test)
retained_generic_call_accepts_concrete_any_int :: proc(t: ^testing.T) {
	text := "f::proc(#any_int x:int,y:$T)->T{return y}\nf(a,b)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Hash, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 16}}, {kind = .Identifier, span = {1, 17, 18}},
		{kind = .Colon, span = {1, 18, 19}}, {kind = .Identifier, span = {1, 19, 22}},
		{kind = .Comma, span = {1, 22, 23}}, {kind = .Identifier, span = {1, 23, 24}},
		{kind = .Colon, span = {1, 24, 25}}, {kind = .Dollar, span = {1, 25, 26}},
		{kind = .Identifier, span = {1, 26, 27}}, {kind = .Close_Paren, span = {1, 27, 28}},
		{kind = .Arrow, span = {1, 28, 30}}, {kind = .Identifier, span = {1, 30, 31}},
		{kind = .Open_Brace, span = {1, 31, 32}}, {kind = .Kw_Return, span = {1, 32, 38}},
		{kind = .Identifier, span = {1, 39, 40}}, {kind = .Close_Brace, span = {1, 40, 41}},
		{kind = .Identifier, span = {1, 42, 43}}, {kind = .Open_Paren, span = {1, 43, 44}},
		{kind = .Identifier, span = {1, 44, 45}}, {kind = .Comma, span = {1, 45, 46}},
		{kind = .Identifier, span = {1, 46, 47}}, {kind = .Close_Paren, span = {1, 47, 48}},
		{kind = .EOF, span = {1, 48, 48}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 48}, {0, 29}}, {.Value_Declaration, 1, {1, 0, 41}, {0, 22}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 41}, {3, 22}},
		{.Expression_List, 4, {1, 3, 41}, {3, 22}}, {.Procedure_Expression, 5, {1, 3, 41}, {3, 22}},
		{.Procedure_Type, 6, {1, 3, 31}, {3, 18}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 28}, {4, 16}}, {.Parameter_Declaration, 9, {1, 8, 22}, {5, 10}},
		{.Parameter_Prefix_List, 10, {1, 8, 16}, {5, 7}}, {.Parameter_Prefix, 11, {1, 8, 16}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 16}, {6, 7}},
		{.Name_List, 10, {1, 17, 18}, {7, 8}}, {.Name, 15, {1, 17, 18}, {7, 8}},
		{.Operator, 10, {1, 18, 19}, {8, 9}}, {.Identifier_Expression, 10, {1, 19, 22}, {9, 10}},
		{.Parameter_Declaration, 9, {1, 23, 27}, {11, 15}}, {.Name_List, 19, {1, 23, 24}, {11, 12}},
		{.Name, 20, {1, 23, 24}, {11, 12}}, {.Operator, 19, {1, 24, 25}, {12, 13}},
		{.Polymorphic_Type, 19, {1, 25, 27}, {13, 15}}, {.Operator, 23, {1, 25, 26}, {13, 14}},
		{.Name, 23, {1, 26, 27}, {14, 15}}, {.Operator, 7, {1, 28, 30}, {16, 17}},
		{.Result_List, 7, {1, 30, 31}, {17, 18}}, {.Identifier_Expression, 27, {1, 30, 31}, {17, 18}},
		{.Region, 6, {1, 31, 41}, {18, 22}}, {.Block_Statement, 29, {1, 31, 41}, {18, 22}},
		{.Return_Statement, 30, {1, 32, 40}, {19, 21}}, {.Operator, 31, {1, 32, 38}, {19, 20}},
		{.Expression_List, 31, {1, 39, 40}, {20, 21}}, {.Identifier_Expression, 33, {1, 39, 40}, {20, 21}},
		{.Call_Expression, 1, {1, 42, 48}, {22, 28}}, {.Identifier_Expression, 35, {1, 42, 43}, {22, 23}},
		{.Argument_List, 35, {1, 43, 48}, {23, 28}}, {.Identifier_Expression, 37, {1, 44, 45}, {24, 25}},
		{.Identifier_Expression, 37, {1, 46, 47}, {26, 27}},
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
	byte, _ := retained_typed_basic(artifact, .U8)
	integer, _ := retained_typed_basic(artifact, .I32)
	a, _ := artifact_symbol(artifact, "a", scope, .Variable, byte, false, {1, 44, 45})
	b, _ := artifact_symbol(artifact, "b", scope, .Variable, integer, false, {1, 46, 47})
	testing.expect_value(t, retained_register_lexical_operand(checker, a, .Value), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, b, .Value), Error.None)
	runtime, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	context_type, _ := retained_struct_type(artifact, members)
	_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 35, snapshot = snapshot,
		declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
		diagnostics = &sink, runtime_scope = runtime, context_availability = .Available,
	}
	definition := input
	definition.scope = file
	shadow := [?]Retained_Polymorphic_Syntax_Binding{{name = "int", kind = .Type, type = integer}}
	concrete, concrete_error := retained_generic_concrete_any_int(definition, 18, shadow[:])
	testing.expect_value(t, concrete_error, Error.None)
	testing.expect(t, !concrete)
	template, known, template_error := retained_generic_group_template(input, owner)
	testing.expect_value(t, template_error, Error.None)
	testing.expect(t, known)
	printed, printed_error := retained_generic_group_template_text(input, template, context.allocator)
	testing.expect_value(t, printed_error, Error.None)
	testing.expect_value(t, printed, "proc(#any_int x: int, y: $T) -> T")
	delete(printed, context.allocator)
	trial_text := ""
	matched, score, trial_error := retained_generic_group_trial_template(input, owner, 36, 37, &trial_text, context.allocator)
	testing.expect_value(t, trial_error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, score, i64(500))
	if trial_text != "" {delete(trial_text, context.allocator)}
	report: Uncovered_Report
	instance: Retained_Generic_Call
	value, error := retained_expr_call_inner(input, &report, &instance)
	testing.expectf(t, error == .None, "call: %v, first %v at %v", error, report.first_kind, report.first)
	if error == .None {
		equal, equal_error := types_equal(artifact, value.type, integer)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		valid, finish_error := retained_generic_call_finish(input, &instance, &report)
		testing.expect_value(t, finish_error, Error.None)
		testing.expect(t, valid)
	}
	if instance.values != nil {delete(instance.values, input.scratch)}
	if instance.binding_storage != nil {delete(instance.binding_storage, input.scratch)}
	testing.expect_value(t, sink.message_count, 0)
}
