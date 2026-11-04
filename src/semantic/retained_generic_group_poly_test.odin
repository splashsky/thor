package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

// Reference: m3generics_group_poly_mixed.
@(test)
retained_generic_group_ranks_concrete_and_template :: proc(t: ^testing.T) {
	text := "f::proc(x:$T)->T{return x}\ng(a)\ng(b)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
		{kind = .Arrow, span = {1, 13, 15}}, {kind = .Identifier, span = {1, 15, 16}},
		{kind = .Open_Brace, span = {1, 16, 17}}, {kind = .Kw_Return, span = {1, 17, 23}},
		{kind = .Identifier, span = {1, 24, 25}}, {kind = .Close_Brace, span = {1, 25, 26}},
		{kind = .Identifier, span = {1, 27, 28}}, {kind = .Open_Paren, span = {1, 28, 29}},
		{kind = .Identifier, span = {1, 29, 30}}, {kind = .Close_Paren, span = {1, 30, 31}},
		{kind = .Identifier, span = {1, 32, 33}}, {kind = .Open_Paren, span = {1, 33, 34}},
		{kind = .Identifier, span = {1, 34, 35}}, {kind = .Close_Paren, span = {1, 35, 36}},
		{kind = .EOF, span = {1, 36, 36}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 36}, {0, 25}}, {.Value_Declaration, 1, {1, 0, 26}, {0, 16}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 26}, {3, 16}},
		{.Expression_List, 4, {1, 3, 26}, {3, 16}}, {.Procedure_Expression, 5, {1, 3, 26}, {3, 16}},
		{.Procedure_Type, 6, {1, 3, 16}, {3, 12}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 13}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 12}, {5, 9}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Polymorphic_Type, 10, {1, 10, 12}, {7, 9}},
		{.Operator, 14, {1, 10, 11}, {7, 8}}, {.Name, 14, {1, 11, 12}, {8, 9}},
		{.Operator, 7, {1, 13, 15}, {10, 11}}, {.Result_List, 7, {1, 15, 16}, {11, 12}},
		{.Identifier_Expression, 18, {1, 15, 16}, {11, 12}}, {.Region, 6, {1, 16, 26}, {12, 16}},
		{.Block_Statement, 20, {1, 16, 26}, {12, 16}}, {.Return_Statement, 21, {1, 17, 25}, {13, 15}},
		{.Operator, 22, {1, 17, 23}, {13, 14}}, {.Expression_List, 22, {1, 24, 25}, {14, 15}},
		{.Identifier_Expression, 24, {1, 24, 25}, {14, 15}}, {.Call_Expression, 1, {1, 27, 31}, {16, 20}},
		{.Identifier_Expression, 26, {1, 27, 28}, {16, 17}}, {.Argument_List, 26, {1, 28, 31}, {17, 20}},
		{.Identifier_Expression, 28, {1, 29, 30}, {18, 19}}, {.Call_Expression, 1, {1, 32, 36}, {20, 24}},
		{.Identifier_Expression, 30, {1, 32, 33}, {20, 21}}, {.Argument_List, 30, {1, 33, 36}, {21, 24}},
		{.Identifier_Expression, 32, {1, 34, 35}, {22, 23}},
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
	generic, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {generic, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "x", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", boolean, {}), Error.None)
	signature, _ := retained_proc_type(artifact, params, results, "contextless")
	concrete, _ := artifact_symbol(artifact, "concrete", file, .Procedure, signature, false, {})
	testing.expect_value(t, retained_register_resolved_entity(checker, concrete, .Value), Error.None)
	data := (^Retained_Checker_Data)(checker)
	group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
	if !testing.expect_value(t, group_error, Error.None) {return}
	testing.expect_value(t, artifact_proc_group_member(artifact, group, generic), Error.None)
	testing.expect_value(t, artifact_proc_group_member(artifact, group, concrete), Error.None)
	scope, _ := artifact_scope(artifact, file, .Block)
	a, _ := artifact_symbol(artifact, "a", scope, .Variable, integer, false, {1, 29, 30})
	b, _ := artifact_symbol(artifact, "b", scope, .Variable, boolean, false, {1, 34, 35})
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
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
		diagnostics = &sink, runtime_scope = runtime, context_availability = .Available,
	}
	template, known, template_error := retained_generic_group_template(input, generic)
	testing.expect_value(t, template_error, Error.None)
	testing.expect(t, known)
	printed, print_error := retained_generic_group_template_text(input, template, context.allocator)
	testing.expect_value(t, print_error, Error.None)
	testing.expect_value(t, printed, "proc(x: $T) -> T")
	delete(printed, context.allocator)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	trial_text := ""
	before := retained_generic_checkpoint(checker)
	snapshot_artifact, snapshot_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, snapshot_error, Error.None) {return}
	defer destroy_artifact(&snapshot_artifact)
	snapshot_checker, snapshot_checker_error := retained_generic_trial_checker(checker, snapshot_artifact, context.allocator)
	if !testing.expect_value(t, snapshot_checker_error, Error.None) {return}
	defer destroy_retained_checker(&snapshot_checker)
	matched, _, trial_error := retained_generic_group_trial_template(input, generic, 31, 32, &trial_text, mem.dynamic_arena_allocator(&arena))
	testing.expect_value(t, trial_error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, trial_text, "proc(bool) -> bool")
	testing.expect_value(t, retained_generic_checkpoint(checker), before)
	old_artifact := (^Artifact_Data)(snapshot_artifact)
	current_artifact := (^Artifact_Data)(artifact)
	for expected, i in old_artifact.symbols {
		testing.expect_value(t, current_artifact.symbols[i], expected)
	}
	for expected, i in old_artifact.types {
		testing.expect_value(t, current_artifact.types[i], expected)
	}
	for expected, i in old_artifact.scopes {
		testing.expect_value(t, current_artifact.scopes[i], expected)
	}
	for expected, i in (^Retained_Checker_Data)(snapshot_checker).declarations {
		testing.expect_value(t, data.declarations[i], expected)
	}
	missing := input
	missing.scope = file
	_, _, missing_error := retained_generic_group_trial_template(missing, generic, 31, 32, &trial_text, mem.dynamic_arena_allocator(&arena))
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_generic_checkpoint(checker), before)
	for expected, i in old_artifact.symbols {
		testing.expect_value(t, current_artifact.symbols[i], expected)
	}
	for expected, i in old_artifact.types {
		testing.expect_value(t, current_artifact.types[i], expected)
	}
	for expected, i in (^Retained_Checker_Data)(snapshot_checker).declarations {
		testing.expect_value(t, data.declarations[i], expected)
	}
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 0)
	declared, _ := artifact_symbol(artifact, "h", pkg, .Constant, 0, false, {})
	definition := input
	definition.retention_owner = declared
	member_ids := [?]Symbol_ID{generic, concrete}
	_, declaration_error := retained_generic_group_declare(definition, member_ids[:])
	testing.expect_value(t, declaration_error, Error.None)
	for call, index in ([2]syntax.Node_ID{26, 30}) {
		input.node = call
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expectf(t, error == .None, "call %v: %v first %v at %v", call, error, report.first_kind, report.first)
		if error == .None {
			equal, equal_error := types_equal(artifact, value.type, boolean)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, equal)
		}
		testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), index)
	}
	testing.expect_value(t, sink.message_count, 0)
}
