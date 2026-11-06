package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_any_int_array and its wrapped form.
@(test)
retained_procedure_signature_checks_invalid_any_int :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string, valid: bool}{
		{"proc(#any_int x:int){}", "int", true},
		{"proc(#any_int x:f32){}", "f32", false},
	}) {
		snapshot, _ := source.create_snapshot(1, "input", example.text, context.allocator)
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Hash, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 13}},
			{kind = .Identifier, span = {1, 14, 15}}, {kind = .Colon, span = {1, 15, 16}},
			{kind = .Identifier, span = {1, 16, 19}}, {kind = .Close_Paren, span = {1, 19, 20}},
			{kind = .Open_Brace, span = {1, 20, 21}}, {kind = .Close_Brace, span = {1, 21, 22}},
			{kind = .EOF, span = {1, 22, 22}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 22}, tokens = {0, 11}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 22}, tokens = {0, 10}},
			{kind = .Procedure_Type, parent = 2, span = {1, 0, 20}, tokens = {0, 8}},
			{kind = .Operator, parent = 3, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 3, span = {1, 4, 20}, tokens = {1, 8}},
			{kind = .Parameter_Declaration, parent = 5, span = {1, 5, 19}, tokens = {2, 7}},
			{kind = .Parameter_Prefix_List, parent = 6, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Parameter_Prefix, parent = 7, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Operator, parent = 8, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 8, span = {1, 6, 13}, tokens = {3, 4}},
			{kind = .Name_List, parent = 6, span = {1, 14, 15}, tokens = {4, 5}},
			{kind = .Name, parent = 11, span = {1, 14, 15}, tokens = {4, 5}},
			{kind = .Operator, parent = 6, span = {1, 15, 16}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 16, 19}, tokens = {6, 7}},
			{kind = .Region, parent = 2, span = {1, 20, 22}, tokens = {8, 10}},
			{kind = .Block_Statement, parent = 15, span = {1, 20, 22}, tokens = {8, 10}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, _ := create_artifact(context.allocator)
		defer destroy_artifact(&artifact)
		checker, _ := create_retained_checker(artifact, context.allocator)
		defer destroy_retained_checker(&checker)
		scope, _ := artifact_scope(artifact, 0, .File)
		parameter_type, _ := retained_typed_basic(artifact, .Int if example.valid else .F32)
		_, _ = artifact_symbol(artifact, example.name, scope, .Type_Name, parameter_type, false, {})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		if !example.valid {
			_, _, no_sink_error := retained_prepare_procedure_literal_signature(input, &report)
			testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
		}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report = {}
		signature, body, error := retained_prepare_procedure_literal_signature(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect(t, signature != 0 && body == 16)
		testing.expect_value(t, sink.message_count, 0 if example.valid else 1)
		if !example.valid && sink.message_count == 1 {
			testing.expect_value(t, messages[0].message, "A parameter with '#any_int' must be an integer, got f32")
			testing.expect_value(t, messages[0].primary, source.Span{1, 14, 15})
		}
	}
}

// Reference: m3compose_disable_init and m3compose_bedrock_fini.
@(test)
retained_procedure_reports_disabled_init_fini_after_signature :: proc(t: ^testing.T) {
	for example in ([?]struct {attribute: string, disabled, sink: bool}{
		{"init", true, true}, {"fini", true, true},
		{"init", false, true}, {"test", true, true}, {"init", true, false},
	}) {
		text := "@(init)f::proc(){}"
		if example.attribute == "fini" {text = "@(fini)f::proc(){}"}
		if example.attribute == "test" {text = "@(test)f::proc(){}"}
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .At, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 6}}, {kind = .Close_Paren, span = {1, 6, 7}},
			{kind = .Identifier, span = {1, 7, 8}}, {kind = .Colon, span = {1, 8, 9}},
			{kind = .Colon, span = {1, 9, 10}}, {kind = .Kw_Proc, span = {1, 10, 14}},
			{kind = .Open_Paren, span = {1, 14, 15}}, {kind = .Close_Paren, span = {1, 15, 16}},
			{kind = .Open_Brace, span = {1, 16, 17}}, {kind = .Close_Brace, span = {1, 17, 18}},
			{kind = .EOF, span = {1, 18, 18}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 18}, tokens = {0, 13}},
			{kind = .Attributed_Declaration, parent = 1, span = {1, 0, 18}, tokens = {0, 12}},
			{kind = .Attribute_List, parent = 2, span = {1, 0, 7}, tokens = {0, 4}},
			{kind = .Attribute_Group, parent = 3, span = {1, 0, 7}, tokens = {0, 4}},
			{kind = .Operator, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Attribute_Argument_List, parent = 4, span = {1, 1, 7}, tokens = {1, 4}},
			{kind = .Attribute_Entry, parent = 6, span = {1, 2, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 7, span = {1, 2, 6}, tokens = {2, 3}},
			{kind = .Value_Declaration, parent = 2, span = {1, 7, 18}, tokens = {4, 12}},
			{kind = .Name, parent = 9, span = {1, 7, 8}, tokens = {4, 5}},
			{kind = .Value_Region, parent = 9, span = {1, 10, 18}, tokens = {7, 12}},
			{kind = .Expression_List, parent = 11, span = {1, 10, 18}, tokens = {7, 12}},
			{kind = .Procedure_Expression, parent = 12, span = {1, 10, 18}, tokens = {7, 12}},
			{kind = .Procedure_Type, parent = 13, span = {1, 10, 16}, tokens = {7, 10}},
			{kind = .Operator, parent = 14, span = {1, 10, 14}, tokens = {7, 8}},
			{kind = .Parameter_List, parent = 14, span = {1, 14, 16}, tokens = {8, 10}},
			{kind = .Region, parent = 13, span = {1, 16, 18}, tokens = {10, 12}},
			{kind = .Block_Statement, parent = 17, span = {1, 16, 18}, tokens = {10, 12}},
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
		pkg, _ := artifact_scope(artifact, universe, .Package)
		file, _ := artifact_scope(artifact, pkg, .File)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 7, 8})
		if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 9, 0}), Error.None) {return}
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 13, snapshot = snapshot, retention_owner = owner,
			declaration_files = files[:], description = description, scratch = context.allocator,
			options = {disable_init_fini = example.disabled},
		}
		if example.sink {input.diagnostics = &sink}
		report: Uncovered_Report
		_, _, error := retained_prepare_procedure_signature(input, &report)
		if !example.disabled || !example.sink || example.attribute == "test" {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			continue
		}
		if !testing.expect_value(t, error, Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
		testing.expect_value(t, sink.messages[0].primary, source.Span{1, 7, 8})
		testing.expect_value(t, sink.messages[0].message, "@(init) and @(fini) have been disabled with '-disable-init-fini'")
	}
}

// Reference: m3expr_procedure_signature and m3decl_package_procedures.
@(test)
retained_procedure_signature_preparation_keeps_source_association :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, unknown, direct, alias: bool}{
		{"f::proc(a:int)->int{}", false, false, false},
		{"f::proc(a:int)->int{}", false, true, false},
		{"f::proc(a:foo)->int{}", true, false, false},
		{"f::proc(a:foo)->int{}", false, false, true},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
			{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
			{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
			{kind = .Colon, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 13}},
			{kind = .Close_Paren, span = {1, 13, 14}}, {kind = .Arrow, span = {1, 14, 16}},
			{kind = .Identifier, span = {1, 16, 19}}, {kind = .Open_Brace, span = {1, 19, 20}},
			{kind = .Close_Brace, span = {1, 20, 21}}, {kind = .EOF, span = {1, 21, 21}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 21}, tokens = {0, 14}},
			{kind = .Value_Declaration, parent = 1, span = {1, 0, 21}, tokens = {0, 13}},
			{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Value_Region, parent = 2, span = {1, 3, 21}, tokens = {3, 13}},
			{kind = .Expression_List, parent = 4, span = {1, 3, 21}, tokens = {3, 13}},
			{kind = .Procedure_Expression, parent = 5, span = {1, 3, 21}, tokens = {3, 13}},
			{kind = .Procedure_Type, parent = 6, span = {1, 3, 19}, tokens = {3, 11}},
			{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
			{kind = .Parameter_List, parent = 7, span = {1, 7, 14}, tokens = {4, 9}},
			{kind = .Parameter_Declaration, parent = 9, span = {1, 8, 13}, tokens = {5, 8}},
			{kind = .Name_List, parent = 10, span = {1, 8, 9}, tokens = {5, 6}},
			{kind = .Name, parent = 11, span = {1, 8, 9}, tokens = {5, 6}},
			{kind = .Operator, parent = 10, span = {1, 9, 10}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 10, 13}, tokens = {7, 8}},
			{kind = .Operator, parent = 7, span = {1, 14, 16}, tokens = {9, 10}},
			{kind = .Result_List, parent = 7, span = {1, 16, 19}, tokens = {10, 11}},
			{kind = .Identifier_Expression, parent = 16, span = {1, 16, 19}, tokens = {10, 11}},
			{kind = .Region, parent = 6, span = {1, 19, 21}, tokens = {11, 13}},
			{kind = .Block_Statement, parent = 18, span = {1, 19, 21}, tokens = {11, 13}},
		}
		if example.direct {nodes[17].kind = .Block_Statement}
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
		pkg, _ := artifact_scope(artifact, universe, .Package)
		file, _ := artifact_scope(artifact, pkg, .File)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		if example.alias {
			integer, _ := retained_typed_basic(artifact, .Int)
			_, alias_error := artifact_symbol(artifact, "foo", pkg, .Type_Name, integer, false, {1, 0, 0})
			if !testing.expect_value(t, alias_error, Error.None) {return}
		}
		owner, owner_error := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
		if !testing.expect_value(t, owner_error, Error.None) {return}
		declaration := Collected_Declaration{owner, 1, 2, 0}
		if !testing.expect_value(t, retained_register_declaration(checker, file, declaration), Error.None) {return}
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
			retention_owner = owner, declaration_files = files[:], description = description, scratch = context.allocator,
		}

		report: Uncovered_Report
		signature, body, error := retained_prepare_procedure_signature(input, &report)
		if example.unknown {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, signature, Type_ID(0))
			testing.expect_value(t, body, syntax.Node_ID(0))
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, body, syntax.Node_ID(18 if example.direct else 19))
			info, info_error := type_info(artifact, signature)
			if !testing.expect_value(t, info_error, Error.None) {return}
			testing.expect(t, info.kind == .Proc && info.retained_proc)
			parameter, parameter_error := lookup_name(artifact, info.params, "a")
			if !testing.expect_value(t, parameter_error, Error.None) {return}
			parameter_type, parameter_type_error := symbol_type(artifact, parameter)
			result_type, result_type_error := procedure_result_type(artifact, signature)
			testing.expect_value(t, parameter_type_error, Error.None)
			testing.expect_value(t, result_type_error, Error.None)
			if example.alias {
				parameter_basic, parameter_basic_error := retained_basic_info(artifact, parameter_type)
				result_basic, result_basic_error := retained_basic_info(artifact, result_type)
				testing.expect_value(t, parameter_basic_error, Error.None)
				testing.expect_value(t, result_basic_error, Error.None)
				testing.expect_value(t, parameter_basic, result_basic)
			} else {
				testing.expect_value(t, parameter_type, result_type)
			}
		}
		owner_type, owner_type_error := symbol_type(artifact, owner)
		testing.expect_value(t, owner_type_error, Error.None)
		testing.expect_value(t, owner_type, Type_ID(0))
		data := (^Retained_Checker_Data)(checker)
		testing.expect_value(t, data.declarations[0].state, Retained_Declaration_State.Unresolved)
		wrong_owner := input
		wrong_owner.retention_owner = 0
		_, _, wrong_owner_error := retained_prepare_procedure_signature(wrong_owner, &report)
		testing.expect_value(t, wrong_owner_error, Error.Uncovered_Construct)
		impostor, impostor_error := artifact_symbol(artifact, "g", pkg, .Procedure, 0, false, {1, 0, 1})
		if !testing.expect_value(t, impostor_error, Error.None) {return}
		impostor_declaration := Collected_Declaration{impostor, 1, 2, 0}
		if !testing.expect_value(t, retained_register_declaration(checker, file, impostor_declaration), Error.None) {return}
		wrong_owner.retention_owner = impostor
		_, _, impostor_result := retained_prepare_procedure_signature(wrong_owner, &report)
		testing.expect_value(t, impostor_result, Error.Uncovered_Construct)
		other_tree, other_tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, other_tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&other_tree)
		wrong_tree := input
		wrong_tree.tree = other_tree
		_, _, wrong_tree_error := retained_prepare_procedure_signature(wrong_tree, &report)
		testing.expect_value(t, wrong_tree_error, Error.Uncovered_Construct)
		_, expression_error := check_retained_expression(input, &report)
		testing.expect_value(t, expression_error, Error.Uncovered_Construct)
	}
}

@(test)
retained_procedure_signature_prepares_empty_parameter_and_result_lists :: proc(t: ^testing.T) {
	text := "f::proc(){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Close_Brace, span = {1, 10, 11}},
		{kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 11}, tokens = {0, 8}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 11}, tokens = {6, 8}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 11}, tokens = {6, 8}},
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
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	signature, body, error := retained_prepare_procedure_signature(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, body, syntax.Node_ID(11))
	result, result_error := procedure_result_type(artifact, signature)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result, Type_ID(0))
}

// Reference: m3runtime_inline_procedure and its wrapped form.
@(test)
retained_procedure_records_inline_policy :: proc(t: ^testing.T) {
	text := "f::#force_inline proc(){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Hash, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 16}}, {kind = .Kw_Proc, span = {1, 17, 21}},
		{kind = .Open_Paren, span = {1, 21, 22}}, {kind = .Close_Paren, span = {1, 22, 23}},
		{kind = .Open_Brace, span = {1, 23, 24}}, {kind = .Close_Brace, span = {1, 24, 25}},
		{kind = .EOF, span = {1, 25, 25}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 11}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 25}, tokens = {0, 10}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Call_Policy_Expression, parent = 5, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Operator, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Name, parent = 6, span = {1, 4, 16}, tokens = {4, 5}},
		{kind = .Procedure_Expression, parent = 6, span = {1, 17, 25}, tokens = {5, 10}},
		{kind = .Procedure_Type, parent = 9, span = {1, 17, 23}, tokens = {5, 8}},
		{kind = .Operator, parent = 10, span = {1, 17, 21}, tokens = {5, 6}},
		{kind = .Parameter_List, parent = 10, span = {1, 21, 23}, tokens = {6, 8}},
		{kind = .Region, parent = 9, span = {1, 23, 25}, tokens = {8, 10}},
		{kind = .Block_Statement, parent = 13, span = {1, 23, 25}, tokens = {8, 10}},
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
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	checkpoint := retained_generic_checkpoint(checker)
	_, expression, _, error := retained_prepare_entity_procedure(input, owner, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, expression.id, syntax.Node_ID(9))
	entries := (^Retained_Checker_Data)(checker).inline_policies
	if testing.expect_value(t, len(entries), 1) {
		testing.expect_value(t, entries[0].symbol, owner)
		testing.expect_value(t, entries[0].policy, Retained_Procedure_Inline_Policy.Force_Inline)
	}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		testing.expect_value(t, len((^Retained_Checker_Data)(trial).inline_policies), 1)
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, checkpoint)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).inline_policies), 0)
}

// Reference: m3expr_procedure_signature.
@(test)
retained_procedure_entity_prepares_wrapped_declaration :: proc(t: ^testing.T) {
	text := "f::((proc(){}))"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
		{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Kw_Proc, span = {1, 5, 9}},
		{kind = .Open_Paren, span = {1, 9, 10}}, {kind = .Close_Paren, span = {1, 10, 11}},
		{kind = .Open_Brace, span = {1, 11, 12}}, {kind = .Close_Brace, span = {1, 12, 13}},
		{kind = .Close_Paren, span = {1, 13, 14}}, {kind = .Close_Paren, span = {1, 14, 15}},
		{kind = .EOF, span = {1, 15, 15}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 15}, tokens = {0, 13}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 15}, tokens = {0, 12}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 15}, tokens = {3, 12}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 15}, tokens = {3, 12}},
		{kind = .Parenthesized_Expression, parent = 5, span = {1, 3, 15}, tokens = {3, 12}},
		{kind = .Parenthesized_Expression, parent = 6, span = {1, 4, 14}, tokens = {4, 11}},
		{kind = .Procedure_Expression, parent = 7, span = {1, 5, 13}, tokens = {5, 10}},
		{kind = .Procedure_Type, parent = 8, span = {1, 5, 11}, tokens = {5, 8}},
		{kind = .Operator, parent = 9, span = {1, 5, 9}, tokens = {5, 6}},
		{kind = .Parameter_List, parent = 9, span = {1, 9, 11}, tokens = {6, 8}},
		{kind = .Region, parent = 8, span = {1, 11, 13}, tokens = {8, 10}},
		{kind = .Block_Statement, parent = 12, span = {1, 11, 13}, tokens = {8, 10}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	is_procedure, collect_error := retained_declaration_is_procedure(tree, 4, 0)
	testing.expect_value(t, collect_error, Error.None)
	testing.expect(t, is_procedure)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	signature, expression, body, error := retained_prepare_entity_procedure(input, owner, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, signature)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Proc)
	testing.expect_value(t, expression, syntax.Node_Ref{8, {1, 5, 13}})
	testing.expect_value(t, body, syntax.Node_Ref{13, {1, 11, 13}})
	independent, independent_body, independent_error := retained_prepare_scope_independent_procedure(input, &report)
	testing.expect_value(t, independent_error, Error.None)
	testing.expect_value(t, independent_body, syntax.Node_ID(13))
	if independent_error == .None {
		equal, equal_error := types_equal(artifact, signature, independent)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
	}
	input.node = 8
	handle, handle_error := retained_prepare_procedure_handle(input, &report)
	if testing.expect_value(t, handle_error, Error.None) {
		handle_info, handle_info_error := retained_procedure_info(artifact, handle)
		testing.expect_value(t, handle_info_error, Error.None)
		testing.expect_value(t, handle_info.expression, syntax.Node_ID(8))
		testing.expect_value(t, handle_info.body, syntax.Node_ID(13))
	}
	input.node = 6
	_, _, forged_error := retained_prepare_procedure_signature(input, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
}

// Reference: m3expr_procedure_signature.
@(test)
retained_procedure_signature_prepares_wrapped_types :: proc(t: ^testing.T) {
	text := "f::proc(a:(int))->(int){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Open_Paren, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 14}}, {kind = .Close_Paren, span = {1, 14, 15}},
		{kind = .Close_Paren, span = {1, 15, 16}}, {kind = .Arrow, span = {1, 16, 18}},
		{kind = .Open_Paren, span = {1, 18, 19}}, {kind = .Identifier, span = {1, 19, 22}},
		{kind = .Close_Paren, span = {1, 22, 23}}, {kind = .Open_Brace, span = {1, 23, 24}},
		{kind = .Close_Brace, span = {1, 24, 25}}, {kind = .EOF, span = {1, 25, 25}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 18}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 25}, tokens = {0, 17}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 25}, tokens = {3, 17}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 25}, tokens = {3, 17}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 25}, tokens = {3, 17}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 23}, tokens = {3, 15}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 16}, tokens = {4, 11}},
		{kind = .Parameter_Declaration, parent = 9, span = {1, 8, 15}, tokens = {5, 10}},
		{kind = .Name_List, parent = 10, span = {1, 8, 9}, tokens = {5, 6}},
		{kind = .Name, parent = 11, span = {1, 8, 9}, tokens = {5, 6}},
		{kind = .Operator, parent = 10, span = {1, 9, 10}, tokens = {6, 7}},
		{kind = .Parenthesized_Expression, parent = 10, span = {1, 10, 15}, tokens = {7, 10}},
		{kind = .Identifier_Expression, parent = 14, span = {1, 11, 14}, tokens = {8, 9}},
		{kind = .Operator, parent = 7, span = {1, 16, 18}, tokens = {11, 12}},
		{kind = .Result_List, parent = 7, span = {1, 18, 23}, tokens = {12, 15}},
		{kind = .Parenthesized_Expression, parent = 17, span = {1, 18, 23}, tokens = {12, 15}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 19, 22}, tokens = {13, 14}},
		{kind = .Region, parent = 6, span = {1, 23, 25}, tokens = {15, 17}},
		{kind = .Block_Statement, parent = 20, span = {1, 23, 25}, tokens = {15, 17}},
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
	signature, body, error := retained_prepare_procedure_signature(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, body, syntax.Node_ID(21))
	info, info_error := type_info(artifact, signature)
	if !testing.expect_value(t, info_error, Error.None) {return}
	parameter, lookup_error := lookup_name(artifact, info.params, "a")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	parameter_type, parameter_error := symbol_type(artifact, parameter)
	result_type, result_error := procedure_result_type(artifact, signature)
	testing.expect_value(t, parameter_error, Error.None)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, parameter_type, result_type)
}
