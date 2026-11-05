package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_inferred_location_default and its wrapped form.
@(test)
retained_inferred_parameter_default_uses_default_type :: proc(t: ^testing.T) {
	text := "proc(n:=1)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
		{kind = .Assign, span = {1, 7, 8}}, {kind = .Integer, span = {1, 8, 9}},
		{kind = .Close_Paren, span = {1, 9, 10}}, {kind = .EOF, span = {1, 10, 10}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 8}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 10}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 10}, tokens = {1, 7}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 9}, tokens = {2, 6}},
		{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Operator, parent = 5, span = {1, 7, 8}, tokens = {4, 5}},
		{kind = .Literal_Expression, parent = 5, span = {1, 8, 9}, tokens = {5, 6}},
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
	scope, _ := artifact_scope(artifact, universe, .Package)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, procedure)
	if !testing.expect_value(t, info_error, Error.None) {return}
	parameter, lookup_error := lookup_name(artifact, info.params, "n")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	parameter_type, parameter_error := symbol_type(artifact, parameter)
	testing.expect_value(t, parameter_error, Error.None)
	basic, basic_error := retained_basic_info(artifact, parameter_type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	constant, is_nil, found, default_error := parameter_default_value(artifact, parameter)
	testing.expect_value(t, default_error, Error.None)
	testing.expect(t, found && !is_nil)
	value, value_error := constant_text(artifact, constant)
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value, "1")
}

// Reference: m3runtime_caller_location_default and its wrapped form.
@(test)
retained_caller_location_default_keeps_runtime_dependency :: proc(t: ^testing.T) {
	text := "#caller_location"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 16}},
		{kind = .EOF, span = {1, 16, 16}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 3}},
		{kind = .Basic_Directive, parent = 1, span = {1, 0, 16}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 16}, tokens = {1, 2}},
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
	runtime, _ := artifact_scope(artifact, universe, .Package)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	members, _ := artifact_scope(artifact, runtime, .Block)
	base, base_error := retained_struct_type(artifact, members)
	if !testing.expect_value(t, base_error, Error.None) {return}
	location, location_error := artifact_distinct(artifact, base)
	if !testing.expect_value(t, location_error, Error.None) {return}
	location_symbol, _ := artifact_symbol(artifact, "Source_Code_Location", runtime, .Type_Name, location, false, {})
	owner, _ := artifact_symbol(artifact, "p", pkg, .Procedure, 0, false, {1, 0, 1})
	parameter_scope, _ := artifact_scope(artifact, file, .Block)
	parameter, _ := artifact_symbol(artifact, "loc", parameter_scope, .Variable, location, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	_, _, missing := retained_checked_parameter_default(input, location, &report)
	testing.expect_value(t, missing, Error.Uncovered_Construct)
	input.runtime_scope = runtime
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _, wrong := retained_checked_parameter_default(input, integer, &report)
	testing.expect_value(t, wrong, Error.Uncovered_Construct)
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
	value, is_nil, error := retained_checked_parameter_default(input, location, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, location)
	testing.expect_value(t, value.exact, Exact_ID(0))
	testing.expect(t, !is_nil)
	testing.expect_value(t, retained_record_parameter_default(input, parameter, value, is_nil, &report), Error.None)
	present, proven, proof_error := retained_proven_parameter_default(input, parameter)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, present && proven)
	count, count_error = retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 1) {
		dependency, dependency_error := retention_dependency_at(artifact, 0)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependency.owner, owner)
		testing.expect_value(t, dependency.symbol, location_symbol)
		testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
	}
}

@(test)
retained_caller_expression_default_does_not_prove_call_value :: proc(t: ^testing.T) {
	text := "#caller_expression"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 18}},
		{kind = .EOF, span = {1, 18, 18}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 3}},
		{kind = .Basic_Directive, parent = 1, span = {1, 0, 18}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 18}, tokens = {1, 2}},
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
	scope, _ := artifact_scope(artifact, 0, .Block)
	type, _ := retained_typed_basic(artifact, .String)
	parameter, _ := artifact_symbol(artifact, "message", scope, .Variable, type, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, signature_scope = scope, node = 2,
		snapshot = snapshot, description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	value, is_nil, error := retained_checked_parameter_default(input, type, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, retained_record_parameter_default(input, parameter, value, is_nil, &report), Error.None)
	present, proven, proof_error := retained_proven_parameter_default(input, parameter)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, present && !proven)
}

// Reference: m3expr_default_constant and m3expr_default_runtime.
@(test)
retained_parameter_default_records_checked_constants :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, runtime, mismatch: bool}{
		{false, false, false}, {true, false, false}, {false, true, false},
		{true, true, false}, {false, true, true},
	}) {
		wrapped := example.wrapped
		text := "proc(n:int=(1))" if wrapped else "proc(n:int=1)"
		if example.runtime {text = "proc(n:int=(x))" if wrapped else "proc(n:int=x)"}
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		tokens := [11]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
			{kind = .Identifier, span = {1, 7, 10}}, {kind = .Assign, span = {1, 10, 11}},
			{kind = .Integer, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
			{kind = .EOF, span = {1, 13, 13}}, {}, {},
		}

		nodes := [12]syntax.Node{
			{kind = .File, span = {1, 0, 13}, tokens = {0, 9}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 8}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 13}, tokens = {1, 8}},
			{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 12}, tokens = {2, 7}},
			{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 7, 10}, tokens = {4, 5}},
			{kind = .Operator, parent = 5, span = {1, 10, 11}, tokens = {5, 6}},
			{kind = .Literal_Expression, parent = 5, span = {1, 11, 12}, tokens = {6, 7}}, {},
		}
		token_count, node_count := 9, 11
		if example.runtime {
			tokens[6].kind = .Identifier
			nodes[10].kind = .Identifier_Expression
		}
		if wrapped {
			tokens[6] = {kind = .Open_Paren, span = {1, 11, 12}}
			tokens[7] = {kind = .Integer, span = {1, 12, 13}}
			tokens[8] = {kind = .Close_Paren, span = {1, 13, 14}}
			tokens[9] = {kind = .Close_Paren, span = {1, 14, 15}}
			tokens[10] = {kind = .EOF, span = {1, 15, 15}}
			nodes[0].span.end, nodes[0].tokens.end = 15, 11
			nodes[1].span.end, nodes[1].tokens.end = 15, 10
			nodes[3].span.end, nodes[3].tokens.end = 15, 10
			nodes[4].span.end, nodes[4].tokens.end = 14, 9
			nodes[10] = {kind = .Parenthesized_Expression, parent = 5, span = {1, 11, 14}, tokens = {6, 9}}
			nodes[11] = {kind = .Literal_Expression, parent = 11, span = {1, 12, 13}, tokens = {7, 8}}
			if example.runtime {tokens[7].kind, nodes[11].kind = .Identifier, .Identifier_Expression}
			token_count, node_count = 11, 12
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		variable_type := integer
		if example.mismatch {variable_type, _ = retained_typed_basic(artifact, .Bool)}
		_, _ = retained_universe_add((^Retained_Checker_Data)(checker), "x", .Variable, {mode = .Variable, type = variable_type})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
			number_reader = {user_data = &text, decode = retained_conditional_test_number},
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, len((^Retained_Checker_Data)(checker).parameter_defaults), 0)
		}
		if !example.mismatch && testing.expect_value(t, error, Error.None) {
			info, _ := type_info(artifact, procedure)
			data := (^Artifact_Data)(artifact)
			symbol := Symbol_ID(0)
			for entry, i in data.symbols {if entry.scope == info.params {symbol = Symbol_ID(i + 1)}}
			constant, is_nil, found, default_error := parameter_default_value(artifact, symbol)
			testing.expect_value(t, default_error, Error.None)
			testing.expect(t, found && !is_nil)
			if example.runtime {
				testing.expect_value(t, constant, Constant_ID(0))
			} else {
				value, _ := constant_text(artifact, constant)
				testing.expect_value(t, value, "1")
			}
			proofs := (^Retained_Checker_Data)(checker).parameter_defaults
			testing.expect_value(t, len(proofs), 1)
			if len(proofs) == 1 {
				testing.expect_value(t, proofs[0].symbol, symbol)
				testing.expect_value(t, proofs[0].runtime, example.runtime)
			}
			present, proven, proof_error := retained_proven_parameter_default(input, symbol)
			testing.expect_value(t, proof_error, Error.None)
			testing.expect(t, present && proven)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

// Reference: m3expr_default_nil.
@(test)
retained_parameter_default_records_checked_nil :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "proc(n:^int=nil)"
		if wrapped {text = "proc(n:^int=(nil))"}
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		tokens := [12]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
			{kind = .Pointer, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 11}},
			{kind = .Assign, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 15}},
			{kind = .Close_Paren, span = {1, 15, 16}}, {kind = .EOF, span = {1, 16, 16}}, {}, {},
		}

		nodes := [14]syntax.Node{
			{kind = .File, span = {1, 0, 16}, tokens = {0, 10}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, 16}, tokens = {0, 9}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 16}, tokens = {1, 9}},
			{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 15}, tokens = {2, 8}},
			{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
			{kind = .Pointer_Type, parent = 5, span = {1, 7, 11}, tokens = {4, 6}},
			{kind = .Operator, parent = 9, span = {1, 7, 8}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 8, 11}, tokens = {5, 6}},
			{kind = .Operator, parent = 5, span = {1, 11, 12}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 12, 15}, tokens = {7, 8}}, {},
		}
		token_count, node_count := 10, 13
		if wrapped {
			tokens[7] = {kind = .Open_Paren, span = {1, 12, 13}}
			tokens[8] = {kind = .Identifier, span = {1, 13, 16}}
			tokens[9] = {kind = .Close_Paren, span = {1, 16, 17}}
			tokens[10] = {kind = .Close_Paren, span = {1, 17, 18}}
			tokens[11] = {kind = .EOF, span = {1, 18, 18}}
			nodes[0].span.end, nodes[0].tokens.end = 18, 12
			nodes[1].span.end, nodes[1].tokens.end = 18, 11
			nodes[3].span.end, nodes[3].tokens.end = 18, 11
			nodes[4].span.end, nodes[4].tokens.end = 17, 10
			nodes[12] = {kind = .Parenthesized_Expression, parent = 5, span = {1, 12, 17}, tokens = {7, 10}}
			nodes[13] = {kind = .Identifier_Expression, parent = 13, span = {1, 13, 16}, tokens = {8, 9}}
			token_count, node_count = 12, 14
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if testing.expect_value(t, error, Error.None) {
			info, _ := type_info(artifact, procedure)
			symbol, _ := lookup_name(artifact, info.params, "n")
			constant, is_nil, found, default_error := parameter_default_value(artifact, symbol)
			testing.expect_value(t, default_error, Error.None)
			testing.expect(t, found && is_nil && constant == 0)
			present, proven, proof_error := retained_proven_parameter_default(input, symbol)
			testing.expect_value(t, proof_error, Error.None)
			testing.expect(t, present && proven)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
retained_nil_default_requires_checked_nilable_destination :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	pointer, _ := artifact_pointer(f.artifact, integer)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	bad, _ := artifact_symbol(f.artifact, "bad", params, .Variable, integer, false, {})
	testing.expect_value(t, retained_call_test_nil_default(&f, bad, integer), Error.Uncovered_Construct)
	_, _, found, default_error := parameter_default_value(f.artifact, bad)
	testing.expect_value(t, default_error, Error.None)
	testing.expect(t, !found)
	unchecked, _ := artifact_symbol(f.artifact, "unchecked", params, .Variable, pointer, false, {})
	testing.expect_value(t, artifact_param_default_nil(f.artifact, unchecked, "nil"), Error.None)
	present, proven, proof_error := retained_proven_parameter_default(retained_builtin_test_input(&f), unchecked)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, present && !proven)
}

// Reference: m3fmt_nil_default and its wrapped form.
@(test)
retained_nil_default_accepts_nilable_basic_and_dynamic_types :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	raw, _ := retained_typed_basic(f.artifact, .Rawptr)
	cstring, _ := retained_typed_basic(f.artifact, .CString)
	any_type, _ := retained_typed_basic(f.artifact, .Any)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	dynamic_array, _ := retained_dynamic_array(f.artifact, integer)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	for item in ([?]struct {name: string, type: Type_ID}{
		{"raw", raw}, {"cstring", cstring}, {"any", any_type}, {"dynamic", dynamic_array},
	}) {
		symbol, _ := artifact_symbol(f.artifact, item.name, params, .Variable, item.type, false, {})
		if !testing.expect_value(t, retained_call_test_nil_default(&f, symbol, item.type), Error.None) {continue}
		value, is_nil, found, error := parameter_default_value(f.artifact, symbol)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, found && is_nil && value == 0)
		present, proven, proof_error := retained_proven_parameter_default(retained_builtin_test_input(&f), symbol)
		testing.expect_value(t, proof_error, Error.None)
		testing.expect(t, present && proven)
	}
}

// Reference: m3expr_default_runtime_assign.
@(test)
retained_runtime_default_accepts_checked_assignment :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
	pointer, _ := artifact_pointer(f.artifact, integer)
	_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "x", .Variable, {mode = .Variable, type = pointer})
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	param, _ := artifact_symbol(f.artifact, "v", params, .Variable, rawptr, false, {})
	testing.expect_value(t, retained_call_test_runtime_default(&f, param, rawptr), Error.None)
	present, proven, error := retained_proven_parameter_default(retained_builtin_test_input(&f), param)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, present && proven)
}
