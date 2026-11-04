package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3directive_assert_procedure.
@(test)
retained_assert_reports_authenticated_procedure :: proc(t: ^testing.T) {
	text := "f::proc(){#assert(false)}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Hash, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 17}}, {kind = .Open_Paren, span = {1, 17, 18}},
		{kind = .Identifier, span = {1, 18, 23}}, {kind = .Close_Paren, span = {1, 23, 24}},
		{kind = .Close_Brace, span = {1, 24, 25}}, {kind = .EOF, span = {1, 25, 25}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 14}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 25}, tokens = {0, 13}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 25}, tokens = {3, 13}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 25}, tokens = {3, 13}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 25}, tokens = {3, 13}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 25}, tokens = {6, 13}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 25}, tokens = {6, 13}},
		{kind = .Expression_Statement, parent = 11, span = {1, 10, 24}, tokens = {7, 12}},
		{kind = .Expression_List, parent = 12, span = {1, 10, 24}, tokens = {7, 12}},
		{kind = .Call_Expression, parent = 13, span = {1, 10, 24}, tokens = {7, 12}},
		{kind = .Basic_Directive, parent = 14, span = {1, 10, 17}, tokens = {7, 9}},
		{kind = .Operator, parent = 15, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Name, parent = 15, span = {1, 11, 17}, tokens = {8, 9}},
		{kind = .Argument_List, parent = 14, span = {1, 17, 24}, tokens = {9, 12}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 18, 23}, tokens = {10, 11}},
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
	messages: [1]diagnostic.Message
	notes: [1]string
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = description,
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	handle, handle_error := retained_prepare_procedure_handle(input, &report)
	if !testing.expect_value(t, handle_error, Error.None) {return}
	info, info_error := retained_procedure_info(artifact, handle)
	if !testing.expect_value(t, info_error, Error.None) {return}
	procedure_scope, scope_error := artifact_scope(artifact, file, .Procedure)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	if !testing.expect_value(t, retained_check_prepared_body(input, info.signature, info.body, procedure_scope, &report), Error.Uncovered_Construct) {return}
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 10, 24})
		testing.expect_value(t, messages[0].message, "Compile time assertion: false")
		if testing.expect_value(t, len(messages[0].notes), 1) {
			testing.expect_value(t, messages[0].notes[0], "\tCalled within 'f' :: proc()")
		}
	}
}

// Reference: m3expr_assert_true.
@(test)
retained_assert_checks_constant_true :: proc(t: ^testing.T) {
	for example in ([?]struct {text, condition, message: string, covered, parenthesized: bool, finding: string}{
		{`#assert(true)`, "true", "", true, false, ""},
		{`#assert(true, "ok")`, "true", `"ok"`, true, false, ""},
		{`#assert(true, ("ok"))`, "true", `"ok"`, true, true, ""},
		{"#assert(true, `ok`)", "true", "`ok`", true, false, ""},
		{"#assert(true, (```ok```))", "true", "```ok```", true, true, ""},
		{`#assert(true, """ok""")`, "true", `"""ok"""`, true, false, ""},
		{`#assert(typed)`, "typed", "", true, false, ""},
		{`#assert(distx)`, "distx", "", true, false, ""},
		{`#assert(false)`, "false", "", false, false, ""},
		{`#assert(varxx)`, "varxx", "", false, false, ""},
		{`#assert(intxx)`, "intxx", "", false, false, ""},
		{`#assert(bool, varxx)`, "bool", "varxx", false, false, ""},
		{`#assert(true, varxx)`, "true", "varxx", false, false, ""},
		{`#assert(varxx)`, "varxx", "", false, false, "'varxx' is not a constant boolean"},
		{`#assert(intxx, varxx)`, "intxx", "varxx", false, false, "'intxx' is not a constant boolean"},
		{`#assert(true, varxx)`, "true", "varxx", false, false, "'varxx' is not a constant string"},
		{`#assert(false, (varxx))`, "false", "varxx", false, true, "'varxx' is not a constant string"},
		{`#assert(true, 12)`, "true", "12", false, false, "'12' is not a constant string"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.text))
		condition_end := u64(8 + len(example.condition))
		tokens: [10]syntax.Token
		tokens[0] = {kind = .Hash, span = {1, 0, 1}}
		tokens[1] = {kind = .Identifier, span = {1, 1, 7}, origin = 1}
		tokens[2] = {kind = .Open_Paren, span = {1, 7, 8}, origin = 2}
		tokens[3] = {kind = .Identifier, span = {1, 8, condition_end}, origin = 3}
		token_count := 6
		if example.message != "" {
			message_start := condition_end + 2
			message_kind := type_of((syntax.Token{}).kind).String
			if example.message[0] == '`' {
				message_kind = .Raw_String
				if len(example.message) >= 3 && example.message[:3] == "```" {message_kind = .Multiline_Raw_String}
			} else if example.message[0] == '"' {
				if len(example.message) >= 3 && example.message[:3] == `"""` {message_kind = .Multiline_String}
			} else if example.message[0] >= '0' && example.message[0] <= '9' {
				message_kind = .Integer
			} else {
				message_kind = .Identifier
			}
			tokens[4] = {kind = .Comma, span = {1, condition_end, condition_end + 1}, origin = 4}
			if example.parenthesized {
				tokens[5] = {kind = .Open_Paren, span = {1, message_start, message_start + 1}, origin = 5}
				tokens[6] = {kind = message_kind, span = {1, message_start + 1, end - 2}, origin = 6}
				tokens[7] = {kind = .Close_Paren, span = {1, end - 2, end - 1}, origin = 7}
				token_count = 10
			} else {
				tokens[5] = {kind = message_kind, span = {1, message_start, end - 1}, origin = 5}
				token_count = 8
			}

		}
		tokens[token_count - 2] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = type_of((syntax.Token{}).origin)(token_count - 2)}
		tokens[token_count - 1] = {kind = .EOF, span = {1, end, end}, origin = type_of((syntax.Token{}).origin)(token_count - 1)}
		nodes: [9]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count)}}
		nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(token_count - 1)}}
		nodes[2] = {kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}}
		nodes[3] = {kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}}
		nodes[4] = {kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}}
		nodes[5] = {kind = .Argument_List, parent = 2, span = {1, 7, end}, tokens = {2, syntax.Token_Index(token_count - 1)}}
		nodes[6] = {kind = .Identifier_Expression, parent = 6, span = {1, 8, condition_end}, tokens = {3, 4}}
		node_count := 7
		if example.message != "" {
			message_kind := syntax.Kind.Literal_Expression
			if example.message[0] != '"' && example.message[0] != '`' &&
			   (example.message[0] < '0' || example.message[0] > '9') {message_kind = .Identifier_Expression}
			if example.parenthesized {
				nodes[7] = {kind = .Parenthesized_Expression, parent = 6, span = {1, condition_end + 2, end - 1}, tokens = {5, 8}}
				nodes[8] = {kind = message_kind, parent = 8, span = tokens[6].span, tokens = {6, 7}}
				node_count = 9
			} else {
				nodes[7] = {kind = message_kind, parent = 6, span = tokens[5].span, tokens = {5, 6}}
				node_count = 8
			}
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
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
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		distinct_boolean, _ := artifact_distinct(artifact, boolean)
		integer, _ := retained_typed_basic(artifact, .Int)
		true_value, _ := retained_store_exact(data, 0, exact_bool(true))
		integer_value, _ := retained_store_exact(data, 0, exact_test_int("1"))
		_, _ = retained_universe_add(data, "typed", .Constant, {mode = .Constant, type = boolean, exact = true_value})
		_, _ = retained_universe_add(data, "distx", .Constant, {mode = .Constant, type = distinct_boolean, exact = true_value})
		_, _ = retained_universe_add(data, "varxx", .Variable, {mode = .Variable, type = boolean})
		_, _ = retained_universe_add(data, "intxx", .Constant, {mode = .Constant, type = integer, exact = integer_value})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, expected_type = integer, scratch = context.allocator,
		}
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		if example.finding != "" {input.diagnostics = &sink}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.finding != "" {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.finding)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
			}
			continue
		}
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Call_Expression)], u64(1))
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, end}})
		basic, basic_error := retained_basic_info(artifact, result.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
		if testing.expect(t, result.exact != 0) {
			value := data.values[int(result.exact) - 1].value
			testing.expect_value(t, value.kind, Exact_Kind.Bool)
			testing.expect(t, value.boolean)
		}
		testing.expect_value(t, report.node_total, u64(0))
	}
}

@(test)
retained_assert_wrapped_condition_diagnostic :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "#assert((intxx))", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 7}, origin = 1},
		{kind = .Open_Paren, span = {1, 7, 8}, origin = 2}, {kind = .Open_Paren, span = {1, 8, 9}, origin = 3},
		{kind = .Identifier, span = {1, 9, 14}, origin = 4}, {kind = .Close_Paren, span = {1, 14, 15}, origin = 5},
		{kind = .Close_Paren, span = {1, 15, 16}, origin = 6}, {kind = .EOF, span = {1, 16, 16}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 8}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 16}, tokens = {0, 7}},
		{kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}},
		{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 2, span = {1, 7, 16}, tokens = {2, 7}},
		{kind = .Parenthesized_Expression, parent = 6, span = {1, 8, 15}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 9, 14}, tokens = {4, 5}},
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
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	data := (^Retained_Checker_Data)(checker)
	integer, _ := retained_typed_basic(artifact, .Int)
	value, _ := retained_store_exact(data, 0, exact_test_int("1"))
	_, _ = retained_universe_add(data, "intxx", .Constant, {mode = .Constant, type = integer, exact = value})
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'(intxx)' is not a constant boolean")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 16})
	}
}
