package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3numeric_uninitialized_local and m3numeric_uninitialized_local_wrapped.
@(test)
retained_local_uninitialized_value_requires_explicit_storage :: proc(t: ^testing.T) {
	text := "x:u128=---"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 6}, origin = 2}, {kind = .Assign, span = {1, 6, 7}, origin = 3},
		{kind = .Undefined, span = {1, 7, 10}, origin = 4}, {kind = .EOF, span = {1, 10, 10}, origin = 5},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 6}},
		{kind = .Local_Declaration, parent = 1, span = {1, 0, 10}, tokens = {0, 5}},
		{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 2, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Expression_List, parent = 2, span = {1, 7, 10}, tokens = {4, 5}},
		{kind = .Literal_Expression, parent = 8, span = {1, 7, 10}, tokens = {4, 5}},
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
	scope, _ := artifact_scope(artifact, pkg, .Procedure)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {bedrock_known = true}), Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_stmt_declaration_storage(input, &report, {is_static = true}), Error.Uncovered_Construct)
	if !testing.expect_value(t, retained_stmt_declaration(input, &report), Error.None) {return}
	symbol, lookup_error := lookup_name(artifact, scope, "x")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	operand, operand_error := retained_lexical_operand(checker, scope, symbol)
	if !testing.expect_value(t, operand_error, Error.None) {return}
	testing.expect_value(t, operand.mode, Addressing_Mode.Variable)
	basic, basic_error := retained_underlying_basic(artifact, operand.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.U128)
}

@(test)
retained_local_variable_checks_initializer_and_binds_name :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string}{
		{"x := 1", "x"},
		{"_ := 1", "_"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Colon, span = {1, 2, 3}, origin = 1},
			{kind = .Assign, span = {1, 3, 4}, origin = 2},
			{kind = .Integer, span = {1, 5, 6}, origin = 3},
			{kind = .EOF, span = {1, 6, 6}, origin = 4},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 5}},
			{kind = .Local_Declaration, parent = 1, span = {1, 0, 6}, tokens = {0, 4}},
			{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
			{kind = .Operator, parent = 2, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Expression_List, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 7, span = {1, 5, 6}, tokens = {3, 4}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		if example.name == "_" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, nodes[1].span)
				testing.expect_value(t, messages[0].message, "No new declarations on the left hand side")
				if testing.expect_value(t, len(messages[0].notes), 1) {
					testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Try changing the declaration (:=) to an assignment (=)")
				}
			}
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, sink.message_count, 0)
			symbol, lookup_error := lookup_name(artifact, scope, example.name)
			if testing.expect_value(t, lookup_error, Error.None) {
				info, info_error := symbol_info(artifact, symbol)
				testing.expect_value(t, info_error, Error.None)
				testing.expect_value(t, info.kind, Symbol_Kind.Variable)
				basic, basic_error := retained_basic_info(artifact, info.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
				operand, operand_error := retained_lexical_operand(checker, scope, symbol)
				if testing.expect_value(t, operand_error, Error.None) {
					testing.expect_value(t, operand.mode, Addressing_Mode.Variable)
					testing.expect_value(t, operand.type, info.type)
					testing.expect_value(t, operand.symbol, symbol)
				}
			}
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		}
	}
}

// Reference: m3stmt_named_result_shadow.
@(test)
retained_local_declaration_checks_named_result_shadow :: proc(t: ^testing.T) {
	for nested in ([2]bool{false, true}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "x:=1", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [5]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}, origin = 1},
			{kind = .Assign, span = {1, 2, 3}, origin = 2}, {kind = .Integer, span = {1, 3, 4}, origin = 3},
			{kind = .EOF, span = {1, 4, 4}, origin = 4},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
			{kind = .Local_Declaration, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Expression_List, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 7, span = {1, 3, 4}, tokens = {3, 4}},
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
		procedure, _ := artifact_scope(artifact, 0, .Procedure)
		params, _ := artifact_scope(artifact, procedure, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		integer, _ := retained_typed_basic(artifact, .Int)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "x", integer, {1, 0, 1}), Error.None)
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		scope, _ := artifact_scope(artifact, procedure, .Block)
		if nested {scope, _ = artifact_scope(artifact, scope, .Block)}
		messages: [1]diagnostic.Message
		labels: [1]diagnostic.Label
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink, enclosing_procedure = signature,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), Error.None)
		if nested {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Direct shadowing of the named return value 'x' in this scope")
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
			if testing.expect_value(t, len(messages[0].labels), 1) {
				testing.expect_value(t, messages[0].labels[0].span, source.Span{1, 0, 1})
			}
			_, lookup_error := lookup_name(artifact, scope, "x")
			testing.expect_value(t, lookup_error, Error.Unresolved)
		}
	}
}

@(test)
retained_block_dispatches_local_constants_and_vet :: proc(t: ^testing.T) {
	for example in ([?]struct {constant, vet: bool, error: Error}{
		{false, false, .None},
		{true, false, .Uncovered_Construct},
		{false, true, .Uncovered_Construct},
	}) {
		text := "{x:=1;y::1}" if example.constant else "{x:=1;y:=1}"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [12]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Colon, span = {1, 2, 3}, origin = 2},
			{kind = .Assign, span = {1, 3, 4}, origin = 3},
			{kind = .Integer, span = {1, 4, 5}, origin = 4},
			{kind = .Semicolon, span = {1, 5, 6}, origin = 5},
			{kind = .Identifier, span = {1, 6, 7}, origin = 6},
			{kind = .Colon, span = {1, 7, 8}, origin = 7},
			{kind = .Assign, span = {1, 8, 9}, origin = 8},
			{kind = .Integer, span = {1, 9, 10}, origin = 9},
			{kind = .Close_Brace, span = {1, 10, 11}, origin = 10},
			{kind = .EOF, span = {1, 11, 11}, origin = 11},
		}
		if example.constant {tokens[8].kind = .Colon}
		nodes := [16]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 12}},
			{kind = .Block_Statement, parent = 1, span = {1, 0, 11}, tokens = {0, 11}},
			{kind = .Local_Declaration, parent = 2, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Name_List, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 3, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 3, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Literal_Expression, parent = 8, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Local_Declaration, parent = 2, span = {1, 6, 10}, tokens = {6, 10}},
			{kind = .Name_List, parent = 10, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Name, parent = 11, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Operator, parent = 10, span = {1, 7, 8}, tokens = {7, 8}},
			{kind = .Operator, parent = 10, span = {1, 8, 9}, tokens = {8, 9}},
			{kind = .Expression_List, parent = 10, span = {1, 9, 10}, tokens = {9, 10}},
			{kind = .Literal_Expression, parent = 15, span = {1, 9, 10}, tokens = {9, 10}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(),
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
			scratch = context.allocator,
		}
		if example.vet {input.options.vet = {.Unused_Variables}}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
		data := (^Artifact_Data)(artifact)
		if example.error == .None {
			testing.expect_value(t, len(data.symbols), 2)
			testing.expect_value(t, data.symbols[0].scope, data.symbols[1].scope)
			testing.expect_value(t, data.scopes[int(data.symbols[0].scope) - 1].parent, scope)
		} else {
			testing.expect_value(t, len(data.symbols), 1 if example.constant else 0)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Local_Declaration)], u64(1))
		}
	}
}

@(test)
retained_block_with_file_tag_does_not_assume_vet_policy :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "#+vet\n{x:=1}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [8]syntax.Token{
		{kind = .File_Tag, span = {1, 0, 5}},
		{kind = .Open_Brace, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 8}, origin = 2},
		{kind = .Colon, span = {1, 8, 9}, origin = 3},
		{kind = .Assign, span = {1, 9, 10}, origin = 4},
		{kind = .Integer, span = {1, 10, 11}, origin = 5},
		{kind = .Close_Brace, span = {1, 11, 12}, origin = 6},
		{kind = .EOF, span = {1, 12, 12}, origin = 7},
	}
	nodes := [10]syntax.Node{
		{kind = .File, span = {1, 0, 12}, tokens = {0, 8}},
		{kind = .File_Tag, parent = 1, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Block_Statement, parent = 1, span = {1, 6, 12}, tokens = {1, 7}},
		{kind = .Local_Declaration, parent = 3, span = {1, 7, 11}, tokens = {2, 6}},
		{kind = .Name_List, parent = 4, span = {1, 7, 8}, tokens = {2, 3}},
		{kind = .Name, parent = 5, span = {1, 7, 8}, tokens = {2, 3}},
		{kind = .Operator, parent = 4, span = {1, 8, 9}, tokens = {3, 4}},
		{kind = .Operator, parent = 4, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Expression_List, parent = 4, span = {1, 10, 11}, tokens = {5, 6}},
		{kind = .Literal_Expression, parent = 9, span = {1, 10, 11}, tokens = {5, 6}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
		scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	testing.expect_value(t, report.node_first[int(syntax.Kind.Local_Declaration)], nodes[3].span)
	testing.expect_value(t, len((^Artifact_Data)(artifact).symbols), 0)
}

@(test)
retained_local_explicit_type_checks_conversion :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string}{
		{"_: bool = 1", "_"},
		{"x: u128 = 1", "x"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Colon, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 3, 7}, origin = 2},
			{kind = .Assign, span = {1, 8, 9}, origin = 3},
			{kind = .Integer, span = {1, 10, 11}, origin = 4},
			{kind = .EOF, span = {1, 11, 11}, origin = 5},
		}
		nodes := [9]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 6}},
			{kind = .Local_Declaration, parent = 1, span = {1, 0, 11}, tokens = {0, 5}},
			{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 3, 7}, tokens = {2, 3}},
			{kind = .Operator, parent = 2, span = {1, 8, 9}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 2, span = {1, 10, 11}, tokens = {4, 5}},
			{kind = .Literal_Expression, parent = 8, span = {1, 10, 11}, tokens = {4, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {bedrock_known = true}), Error.None)
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		digits := [1]u8{1}
		number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink,
			number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		error := check_retained_statement(input, &report)
		if example.name == "_" {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "No new declarations on the left hand side")
			}
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, sink.message_count, 0)
			symbol, lookup_error := lookup_name(artifact, scope, example.name)
			if testing.expect_value(t, lookup_error, Error.None) {
				info, info_error := symbol_info(artifact, symbol)
				testing.expect_value(t, info_error, Error.None)
				basic, basic_error := retained_basic_info(artifact, info.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.typed, target.Basic_Kind.U128)
			}
		}
	}
}

@(test)
retained_local_call_accepts_proven_result_arity :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "x := (size_of(int))", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [10]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .Colon, span = {1, 2, 3}, origin = 1},
		{kind = .Assign, span = {1, 3, 4}, origin = 2},
		{kind = .Open_Paren, span = {1, 5, 6}, origin = 3},
		{kind = .Identifier, span = {1, 6, 13}, origin = 4},
		{kind = .Open_Paren, span = {1, 13, 14}, origin = 5},
		{kind = .Identifier, span = {1, 14, 17}, origin = 6},
		{kind = .Close_Paren, span = {1, 17, 18}, origin = 7},
		{kind = .Close_Paren, span = {1, 18, 19}, origin = 8},
		{kind = .EOF, span = {1, 19, 19}, origin = 9},
	}
	nodes := [12]syntax.Node{
		{kind = .File, span = {1, 0, 19}, tokens = {0, 10}},
		{kind = .Local_Declaration, parent = 1, span = {1, 0, 19}, tokens = {0, 9}},
		{kind = .Name_List, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
		{kind = .Operator, parent = 2, span = {1, 3, 4}, tokens = {2, 3}},
		{kind = .Expression_List, parent = 2, span = {1, 5, 19}, tokens = {3, 9}},
		{kind = .Parenthesized_Expression, parent = 7, span = {1, 5, 19}, tokens = {3, 9}},
		{kind = .Call_Expression, parent = 8, span = {1, 6, 18}, tokens = {4, 8}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 6, 13}, tokens = {4, 5}},
		{kind = .Argument_List, parent = 9, span = {1, 13, 18}, tokens = {5, 8}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 14, 17}, tokens = {6, 7}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	scope, _ := artifact_scope(artifact, universe, .Procedure)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 8, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	operand, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
	input.node = 2
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	testing.expect_value(t, report.node_total, u64(0))
	_, lookup_error := lookup_name(artifact, scope, "x")
	testing.expect_value(t, lookup_error, Error.None)
}
