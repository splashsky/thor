package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

@(test)
retained_proc_rejects_variadic_default :: proc(t: ^testing.T) {
	text := "proc(a:..int=nil)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
		{kind = .Range, span = {1, 7, 9}}, {kind = .Identifier, span = {1, 9, 12}},
		{kind = .Assign, span = {1, 12, 13}}, {kind = .Identifier, span = {1, 13, 16}},
		{kind = .Close_Paren, span = {1, 16, 17}}, {kind = .EOF, span = {1, 17, 17}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 17}, tokens = {0, 10}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 17}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 17}, tokens = {1, 9}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 16}, tokens = {2, 8}},
		{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Variadic_Type, parent = 5, span = {1, 7, 12}, tokens = {4, 6}},
		{kind = .Operator, parent = 9, span = {1, 7, 9}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 9, 12}, tokens = {5, 6}},
		{kind = .Operator, parent = 5, span = {1, 12, 13}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 13, 16}, tokens = {7, 8}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 9, 12})
		testing.expect_value(t, messages[0].message, "A variadic parameter may not have a default value")
	}
}

@(test)
retained_proc_rejects_nonfinal_c_vararg :: proc(t: ^testing.T) {
	text := "proc(#c_vararg a:..int,b:[]int=nil)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Hash, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 14}},
		{kind = .Identifier, span = {1, 15, 16}}, {kind = .Colon, span = {1, 16, 17}},
		{kind = .Range, span = {1, 17, 19}}, {kind = .Identifier, span = {1, 19, 22}},
		{kind = .Comma, span = {1, 22, 23}}, {kind = .Identifier, span = {1, 23, 24}},
		{kind = .Colon, span = {1, 24, 25}}, {kind = .Open_Bracket, span = {1, 25, 26}},
		{kind = .Close_Bracket, span = {1, 26, 27}}, {kind = .Identifier, span = {1, 27, 30}},
		{kind = .Assign, span = {1, 30, 31}}, {kind = .Identifier, span = {1, 31, 34}},
		{kind = .Close_Paren, span = {1, 34, 35}}, {kind = .EOF, span = {1, 35, 35}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 35}, tokens = {0, 18}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 35}, tokens = {0, 17}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 35}, tokens = {1, 17}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 22}, tokens = {2, 8}},
		{kind = .Parameter_Prefix_List, parent = 5, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Parameter_Prefix, parent = 6, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Operator, parent = 7, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 7, span = {1, 6, 14}, tokens = {3, 4}},
		{kind = .Name_List, parent = 5, span = {1, 15, 16}, tokens = {4, 5}},
		{kind = .Name, parent = 10, span = {1, 15, 16}, tokens = {4, 5}},
		{kind = .Operator, parent = 5, span = {1, 16, 17}, tokens = {5, 6}},
		{kind = .Variadic_Type, parent = 5, span = {1, 17, 22}, tokens = {6, 8}},
		{kind = .Operator, parent = 13, span = {1, 17, 19}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 13, span = {1, 19, 22}, tokens = {7, 8}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 23, 34}, tokens = {9, 16}},
		{kind = .Name_List, parent = 16, span = {1, 23, 24}, tokens = {9, 10}},
		{kind = .Name, parent = 17, span = {1, 23, 24}, tokens = {9, 10}},
		{kind = .Operator, parent = 16, span = {1, 24, 25}, tokens = {10, 11}},
		{kind = .Slice_Type, parent = 16, span = {1, 25, 30}, tokens = {11, 14}},
		{kind = .Type_Parameters, parent = 20, span = {1, 25, 27}, tokens = {11, 13}},
		{kind = .Identifier_Expression, parent = 20, span = {1, 27, 30}, tokens = {13, 14}},
		{kind = .Operator, parent = 16, span = {1, 30, 31}, tokens = {14, 15}},
		{kind = .Identifier_Expression, parent = 16, span = {1, 31, 34}, tokens = {15, 16}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 15, 15})
		testing.expect_value(t, messages[0].message, "#c_vararg can only be applied to the last parameter")
	}
}

@(test)
retained_proc_rejects_contextual_c_vararg :: proc(t: ^testing.T) {
	text := "proc(#c_vararg ..int)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Hash, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 14}},
		{kind = .Range, span = {1, 15, 17}}, {kind = .Identifier, span = {1, 17, 20}},
		{kind = .Close_Paren, span = {1, 20, 21}}, {kind = .EOF, span = {1, 21, 21}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 21}, tokens = {0, 8}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 21}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 21}, tokens = {1, 7}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 20}, tokens = {2, 6}},
		{kind = .Parameter_Prefix_List, parent = 5, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Parameter_Prefix, parent = 6, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Operator, parent = 7, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 7, span = {1, 6, 14}, tokens = {3, 4}},
		{kind = .Variadic_Type, parent = 5, span = {1, 15, 20}, tokens = {4, 6}},
		{kind = .Operator, parent = 10, span = {1, 15, 17}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 17, 20}, tokens = {5, 6}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 15, 15})
		testing.expect_value(t, messages[0].message, "Calling convention does not support #c_vararg")
	}
}

@(test)
retained_proc_rejects_nonvariadic_c_vararg :: proc(t: ^testing.T) {
	text := "proc(#c_vararg int)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}},
		{kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Hash, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 14}},
		{kind = .Identifier, span = {1, 15, 18}},
		{kind = .Close_Paren, span = {1, 18, 19}},
		{kind = .EOF, span = {1, 19, 19}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 19}, tokens = {0, 7}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 19}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 19}, tokens = {1, 6}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 18}, tokens = {2, 5}},
		{kind = .Parameter_Prefix_List, parent = 5, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Parameter_Prefix, parent = 6, span = {1, 5, 14}, tokens = {2, 4}},
		{kind = .Operator, parent = 7, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 7, span = {1, 6, 14}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 15, 18}, tokens = {4, 5}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 15, 18})
		testing.expect_value(t, messages[0].message, "'#c_vararg' can only be applied to variadic type fields")
	}
}

@(test)
retained_type_resolves_named_multiple_results :: proc(t: ^testing.T) {
	text := "proc() -> (first:u8, second:u32)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
		{kind = .Close_Paren, span = {1, 5, 6}, origin = 2},
		{kind = .Arrow, span = {1, 7, 9}, origin = 3},
		{kind = .Open_Paren, span = {1, 10, 11}, origin = 4},
		{kind = .Identifier, span = {1, 11, 16}, origin = 5},
		{kind = .Colon, span = {1, 16, 17}, origin = 6},
		{kind = .Identifier, span = {1, 17, 19}, origin = 7},
		{kind = .Comma, span = {1, 19, 20}, origin = 8},
		{kind = .Identifier, span = {1, 21, 27}, origin = 9},
		{kind = .Colon, span = {1, 27, 28}, origin = 10},
		{kind = .Identifier, span = {1, 28, 31}, origin = 11},
		{kind = .Close_Paren, span = {1, 31, 32}, origin = 12},
		{kind = .EOF, span = {1, 32, 32}, origin = 13},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 32}, tokens = {0, 14}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 32}, tokens = {0, 13}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 32}, tokens = {4, 13}},
		{kind = .Parameter_Declaration, parent = 6, span = {1, 11, 19}, tokens = {5, 8}},
		{kind = .Name_List, parent = 7, span = {1, 11, 16}, tokens = {5, 6}},
		{kind = .Name, parent = 8, span = {1, 11, 16}, tokens = {5, 6}},
		{kind = .Operator, parent = 7, span = {1, 16, 17}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 17, 19}, tokens = {7, 8}},
		{kind = .Parameter_Declaration, parent = 6, span = {1, 21, 31}, tokens = {9, 12}},
		{kind = .Name_List, parent = 12, span = {1, 21, 27}, tokens = {9, 10}},
		{kind = .Name, parent = 13, span = {1, 21, 27}, tokens = {9, 10}},
		{kind = .Operator, parent = 12, span = {1, 27, 28}, tokens = {10, 11}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 28, 31}, tokens = {11, 12}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {})
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	result, result_error := procedure_result_type(artifact, procedure)
	if !testing.expect_value(t, result_error, Error.None) {return}
	count, count_error := tuple_count(artifact, result)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	second, second_error := tuple_element(artifact, result, 1)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, second, u32_type)
	name: [6]u8
	length, name_error := tuple_element_name(artifact, result, 1, name[:])
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, string(name[:length]), "second")

	blank_text := "proc() -> (_    :u8, _     :u32)"
	blank_snapshot, blank_source_error := source.create_snapshot(1, "blank.odin", blank_text, context.allocator)
	if !testing.expect_value(t, blank_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&blank_snapshot)
	blank_tokens := tokens
	blank_tokens[5].span.end = 12
	blank_tokens[9].span.end = 22
	blank_nodes := nodes
	blank_nodes[7].span.end = 12
	blank_nodes[8].span.end = 12
	blank_nodes[12].span.end = 22
	blank_nodes[13].span.end = 22
	blank_tree, blank_tree_error := syntax.create_tree(blank_snapshot, blank_tokens[:], blank_nodes[:], context.allocator)
	if !testing.expect_value(t, blank_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&blank_tree)
	input.snapshot = blank_snapshot
	input.tree = blank_tree
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	recovered, blank_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, blank_error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), recovered, &path, 0))
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 11, 12})
		testing.expect_value(t, messages[1].primary, source.Span{1, 21, 22})
		testing.expect_value(t, messages[0].message, "Result value cannot be a blank identifer `_`")
		testing.expect_value(t, messages[1].message, messages[0].message)
	}
}

@(test)
retained_type_resolves_procedure_signature :: proc(t: ^testing.T) {
	text := "proc \"c\"(a: int, b: ^int) -> u8"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .String, span = {1, 5, 8}, origin = 1},
		{kind = .Open_Paren, span = {1, 8, 9}, origin = 2},
		{kind = .Identifier, span = {1, 9, 10}, origin = 3},
		{kind = .Colon, span = {1, 10, 11}, origin = 4},
		{kind = .Identifier, span = {1, 12, 15}, origin = 5},
		{kind = .Comma, span = {1, 15, 16}, origin = 6},
		{kind = .Identifier, span = {1, 17, 18}, origin = 7},
		{kind = .Colon, span = {1, 18, 19}, origin = 8},
		{kind = .Pointer, span = {1, 20, 21}, origin = 9},
		{kind = .Identifier, span = {1, 21, 24}, origin = 10},
		{kind = .Close_Paren, span = {1, 24, 25}, origin = 11},
		{kind = .Arrow, span = {1, 26, 28}, origin = 12},
		{kind = .Identifier, span = {1, 29, 31}, origin = 13},
		{kind = .EOF, span = {1, 31, 31}, origin = 14},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 31}, tokens = {0, 15}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 31}, tokens = {0, 14}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Calling_Convention, parent = 2, span = {1, 5, 8}, tokens = {1, 2}},
		{kind = .Parameter_List, parent = 2, span = {1, 8, 25}, tokens = {2, 12}},
		{kind = .Parameter_Declaration, parent = 5, span = {1, 9, 15}, tokens = {3, 6}},
		{kind = .Name_List, parent = 6, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Name, parent = 7, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 10, 11}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 12, 15}, tokens = {5, 6}},
		{kind = .Parameter_Declaration, parent = 5, span = {1, 17, 24}, tokens = {7, 11}},
		{kind = .Name_List, parent = 11, span = {1, 17, 18}, tokens = {7, 8}},
		{kind = .Name, parent = 12, span = {1, 17, 18}, tokens = {7, 8}},
		{kind = .Operator, parent = 11, span = {1, 18, 19}, tokens = {8, 9}},
		{kind = .Pointer_Type, parent = 11, span = {1, 20, 24}, tokens = {9, 11}},
		{kind = .Operator, parent = 15, span = {1, 20, 21}, tokens = {9, 10}},
		{kind = .Identifier_Expression, parent = 15, span = {1, 21, 24}, tokens = {10, 11}},
		{kind = .Operator, parent = 2, span = {1, 26, 28}, tokens = {12, 13}},
		{kind = .Result_List, parent = 2, span = {1, 29, 31}, tokens = {13, 14}},
		{kind = .Identifier_Expression, parent = 19, span = {1, 29, 31}, tokens = {13, 14}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	result_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {1, 12, 15})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, result_type, false, {1, 29, 31})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	pointer, _ := artifact_pointer(artifact, integer)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "", pointer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", result_type, {}), Error.None)
	expected, expected_error := retained_proc_type(artifact, params, results, "cdecl")
	if !testing.expect_value(t, expected_error, Error.None) {return}
	equal, equal_error := types_equal(artifact, resolved, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))

	shadow_text := "proc \"c\"(a: int, b: ^a  ) -> u8"
	shadow_snapshot, shadow_source_error := source.create_snapshot(1, "shadow.odin", shadow_text, context.allocator)
	if !testing.expect_value(t, shadow_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&shadow_snapshot)
	shadow_tokens := tokens
	shadow_tokens[10].span.end = 22
	shadow_nodes := nodes
	shadow_nodes[10].span.end = 22
	shadow_nodes[14].span.end = 22
	shadow_nodes[16].span.end = 22
	shadow_tree, shadow_tree_error := syntax.create_tree(shadow_snapshot, shadow_tokens[:], shadow_nodes[:], context.allocator)
	if !testing.expect_value(t, shadow_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&shadow_tree)
	shadow_scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "int", shadow_scope, .Type_Name, integer, false, {1, 12, 15})
	_, _ = artifact_symbol(artifact, "a", shadow_scope, .Type_Name, integer, false, {1, 21, 22})
	_, _ = artifact_symbol(artifact, "u8", shadow_scope, .Type_Name, result_type, false, {1, 29, 31})
	input.snapshot = shadow_snapshot
	input.tree = shadow_tree
	input.scope = shadow_scope
	_, shadow_error := retained_resolve_type(input, &report)
	testing.expect_value(t, shadow_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], source.Span{1, 21, 22})
}
