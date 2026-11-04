package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_directive_arity and m3expr_assert_arity.
@(test)
retained_directive_arity_precedes_argument_checking :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "#defined() #config((x)) #assert()", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 8}, origin = 1},
		{kind = .Open_Paren, span = {1, 8, 9}, origin = 2}, {kind = .Close_Paren, span = {1, 9, 10}, origin = 3},
		{kind = .Hash, span = {1, 11, 12}, origin = 4}, {kind = .Identifier, span = {1, 12, 18}, origin = 5},
		{kind = .Open_Paren, span = {1, 18, 19}, origin = 6}, {kind = .Open_Paren, span = {1, 19, 20}, origin = 7},
		{kind = .Identifier, span = {1, 20, 21}, origin = 8}, {kind = .Close_Paren, span = {1, 21, 22}, origin = 9},
		{kind = .Close_Paren, span = {1, 22, 23}, origin = 10},
		{kind = .Hash, span = {1, 24, 25}, origin = 11}, {kind = .Identifier, span = {1, 25, 31}, origin = 12},
		{kind = .Open_Paren, span = {1, 31, 32}, origin = 13}, {kind = .Close_Paren, span = {1, 32, 33}, origin = 14},
		{kind = .EOF, span = {1, 33, 33}, origin = 15},
	}

	// Reference: m3expr_assert_arity_operand.
	@(test)
	retained_assert_arity_checks_first_argument :: proc(t: ^testing.T) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "#assert(size_of(&x), true, true)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 7}, origin = 1},
			{kind = .Open_Paren, span = {1, 7, 8}, origin = 2}, {kind = .Identifier, span = {1, 8, 15}, origin = 3},
			{kind = .Open_Paren, span = {1, 15, 16}, origin = 4}, {kind = .And, span = {1, 16, 17}, origin = 5},
			{kind = .Identifier, span = {1, 17, 18}, origin = 6}, {kind = .Close_Paren, span = {1, 18, 19}, origin = 7},
			{kind = .Comma, span = {1, 19, 20}, origin = 8}, {kind = .Identifier, span = {1, 21, 25}, origin = 9},
			{kind = .Comma, span = {1, 25, 26}, origin = 10}, {kind = .Identifier, span = {1, 27, 31}, origin = 11},
			{kind = .Close_Paren, span = {1, 31, 32}, origin = 12}, {kind = .EOF, span = {1, 32, 32}, origin = 13},
		}

		// Reference: m3expr_defined_global.
		@(test)
		retained_defined_requires_procedure_for_valid_argument :: proc(t: ^testing.T) {
			for example in ([?]struct {text: string, wrapped, selector: bool}{
				{"#defined(x)", false, false}, {"#defined((x))", true, false},
				{"#defined(x.y)", false, true}, {"#defined((x.y))", true, true},
			}) {
				snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
				if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
				defer source.destroy_snapshot(&snapshot)
				end := u64(len(example.text))
				start := u64(9)
				if example.wrapped {start += 1}
				arg_end := start + (3 if example.selector else 1)
				tokens: [12]syntax.Token
				tokens[0] = {kind = .Hash, span = {1, 0, 1}}
				tokens[1] = {kind = .Identifier, span = {1, 1, 8}, origin = 1}
				tokens[2] = {kind = .Open_Paren, span = {1, 8, 9}, origin = 2}
				count := 3
				if example.wrapped {
					tokens[count] = {kind = .Open_Paren, span = {1, 9, 10}, origin = type_of((syntax.Token{}).origin)(count)}
					count += 1
				}

				// Reference: m3expr_defined_invalid_argument.
				@(test)
				retained_defined_rejects_non_name_before_context_check :: proc(t: ^testing.T) {
					snapshot, snapshot_error := source.create_snapshot(1, "input", "#defined(123) #defined((123)) #defined(---)", context.allocator)
					if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
					defer source.destroy_snapshot(&snapshot)
					tokens := [?]syntax.Token{
						{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 8}, origin = 1},
						{kind = .Open_Paren, span = {1, 8, 9}, origin = 2}, {kind = .Integer, span = {1, 9, 12}, origin = 3},
						{kind = .Close_Paren, span = {1, 12, 13}, origin = 4},
						{kind = .Hash, span = {1, 14, 15}, origin = 5}, {kind = .Identifier, span = {1, 15, 22}, origin = 6},
						{kind = .Open_Paren, span = {1, 22, 23}, origin = 7}, {kind = .Open_Paren, span = {1, 23, 24}, origin = 8},
						{kind = .Integer, span = {1, 24, 27}, origin = 9}, {kind = .Close_Paren, span = {1, 27, 28}, origin = 10},
						{kind = .Close_Paren, span = {1, 28, 29}, origin = 11},
						{kind = .Hash, span = {1, 30, 31}, origin = 12}, {kind = .Identifier, span = {1, 31, 38}, origin = 13},
						{kind = .Open_Paren, span = {1, 38, 39}, origin = 14}, {kind = .Undefined, span = {1, 39, 42}, origin = 15},
						{kind = .Close_Paren, span = {1, 42, 43}, origin = 16}, {kind = .EOF, span = {1, 43, 43}, origin = 17},
					}

					// Reference: m3expr_defined_special_names.
					@(test)
					retained_defined_rejects_special_identifier_forms :: proc(t: ^testing.T) {
						for example in ([?]struct {source_text, spelling, expected: string, token: type_of((syntax.Token{}).kind), wrapped: bool}{
							{"#defined(context)", "context", "'#defined' expects an identifier or selector expression, got implicit", .Kw_Context, false},
							{"#defined((context))", "context", "'#defined' expects an identifier or selector expression, got implicit", .Kw_Context, true},
							{"#defined(typeid)", "typeid", "'#defined' expects an identifier or selector expression, got typeid", .Kw_Typeid, false},
							{"#defined((typeid))", "typeid", "'#defined' expects an identifier or selector expression, got typeid", .Kw_Typeid, true},
						}) {
								wrapped := example.wrapped
								source_text := example.source_text
								snapshot, snapshot_error := source.create_snapshot(1, "input", source_text, context.allocator)
								if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
								defer source.destroy_snapshot(&snapshot)
								end := u64(len(source_text))
								start := u64(9)
								count := 6
								tokens: [8]syntax.Token
								tokens[0] = {kind = .Hash, span = {1, 0, 1}}
								tokens[1] = {kind = .Identifier, span = {1, 1, 8}, origin = 1}
								tokens[2] = {kind = .Open_Paren, span = {1, 8, 9}, origin = 2}
								if wrapped {
									tokens[3] = {kind = .Open_Paren, span = {1, 9, 10}, origin = 3}
									start, count = 10, 8
								}
								value_index := 4 if wrapped else 3
								tokens[value_index] = {kind = example.token, span = {1, start, start + u64(len(example.spelling))}, origin = type_of((syntax.Token{}).origin)(value_index)}
								if wrapped {tokens[5] = {kind = .Close_Paren, span = {1, end - 2, end - 1}, origin = 5}}
								tokens[count - 2] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = type_of((syntax.Token{}).origin)(count - 2)}
								tokens[count - 1] = {kind = .EOF, span = {1, end, end}, origin = type_of((syntax.Token{}).origin)(count - 1)}
								nodes: [8]syntax.Node
								nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count)}}
								nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count - 1)}}
								nodes[2] = {kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}}
								nodes[3] = {kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}}
								nodes[4] = {kind = .Name, parent = 3, span = {1, 1, 8}, tokens = {1, 2}}
								nodes[5] = {kind = .Argument_List, parent = 2, span = {1, 8, end}, tokens = {2, syntax.Token_Index(count - 1)}}
								node_count := 7
								if wrapped {
									nodes[6] = {kind = .Parenthesized_Expression, parent = 6, span = {1, 9, end - 1}, tokens = {3, 6}}
									nodes[7] = {kind = .Identifier_Expression, parent = 7, span = tokens[4].span, tokens = {4, 5}}
									node_count = 8
								} else {
									nodes[6] = {kind = .Identifier_Expression, parent = 6, span = tokens[3].span, tokens = {3, 4}}
								}
								tree, tree_error := syntax.create_tree(snapshot, tokens[:count], nodes[:node_count], context.allocator)
								if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
								defer syntax.destroy_tree(&tree)
								artifact, artifact_error := create_artifact(context.allocator)
								if !testing.expect_value(t, artifact_error, Error.None) {return}
								defer destroy_artifact(&artifact)
								checker, checker_error := create_retained_checker(artifact, context.allocator)
								if !testing.expect_value(t, checker_error, Error.None) {return}
								defer destroy_retained_checker(&checker)
								scope, _ := artifact_scope(artifact, 0, .Package)
								messages: [1]diagnostic.Message
								buffer: [192]u8
								sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
								input := Retained_Check_Input{
									checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
									diagnostics = &sink, scratch = context.allocator,
								}
								report: Uncovered_Report
								result, error := check_retained_expression(input, &report)
								testing.expect_value(t, error, Error.None)
								testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
								if testing.expect_value(t, sink.message_count, 1) {
									testing.expect_value(t, messages[0].message, example.expected)
								}
						}
					}
					nodes := [?]syntax.Node{
						{kind = .File, span = {1, 0, 43}, tokens = {0, 18}},
						{kind = .Call_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 5}},
						{kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
						{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
						{kind = .Name, parent = 3, span = {1, 1, 8}, tokens = {1, 2}},
						{kind = .Argument_List, parent = 2, span = {1, 8, 13}, tokens = {2, 5}},
						{kind = .Literal_Expression, parent = 6, span = {1, 9, 12}, tokens = {3, 4}},
						{kind = .Call_Expression, parent = 1, span = {1, 14, 29}, tokens = {5, 12}},
						{kind = .Basic_Directive, parent = 8, span = {1, 14, 22}, tokens = {5, 7}},
						{kind = .Operator, parent = 9, span = {1, 14, 15}, tokens = {5, 6}},
						{kind = .Name, parent = 9, span = {1, 15, 22}, tokens = {6, 7}},
						{kind = .Argument_List, parent = 8, span = {1, 22, 29}, tokens = {7, 12}},
						{kind = .Parenthesized_Expression, parent = 12, span = {1, 23, 28}, tokens = {8, 11}},
						{kind = .Literal_Expression, parent = 13, span = {1, 24, 27}, tokens = {9, 10}},
						{kind = .Call_Expression, parent = 1, span = {1, 30, 43}, tokens = {12, 17}},
						{kind = .Basic_Directive, parent = 15, span = {1, 30, 38}, tokens = {12, 14}},
						{kind = .Operator, parent = 16, span = {1, 30, 31}, tokens = {12, 13}},
						{kind = .Name, parent = 16, span = {1, 31, 38}, tokens = {13, 14}},
						{kind = .Argument_List, parent = 15, span = {1, 38, 43}, tokens = {14, 17}},
						{kind = .Literal_Expression, parent = 19, span = {1, 39, 42}, tokens = {15, 16}},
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
					scope, _ := artifact_scope(artifact, 0, .Package)
					messages: [3]diagnostic.Message
					text: [384]u8
					sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
					input := Retained_Check_Input{
						checker = checker, tree = tree, scope = scope, snapshot = snapshot,
						diagnostics = &sink, scratch = context.allocator,
					}
					report: Uncovered_Report
					for id in ([3]syntax.Node_ID{2, 8, 15}) {
						input.node = id
						operand, error := check_retained_expression(input, &report)
						testing.expect_value(t, error, Error.None)
						testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
					}
					if testing.expect_value(t, sink.message_count, 3) {
						testing.expect_value(t, messages[0].message, "'#defined' expects an identifier or selector expression, got basic literal")
						testing.expect_value(t, messages[1].message, messages[0].message)
						testing.expect_value(t, messages[2].message, "'#defined' expects an identifier or selector expression, got uninitialized value")
						testing.expect_value(t, messages[0].primary, source.Span{1, 0, 13})
						testing.expect_value(t, messages[1].primary, source.Span{1, 14, 29})
						testing.expect_value(t, messages[2].primary, source.Span{1, 30, 43})
					}
				}
				arg_first := count
				tokens[count] = {kind = .Identifier, span = {1, start, start + 1}, origin = type_of((syntax.Token{}).origin)(count)}
				count += 1
				if example.selector {
					tokens[count] = {kind = .Dot, span = {1, start + 1, start + 2}, origin = type_of((syntax.Token{}).origin)(count)}
					count += 1
					tokens[count] = {kind = .Identifier, span = {1, start + 2, start + 3}, origin = type_of((syntax.Token{}).origin)(count)}
					count += 1
				}
				arg_last := count
				if example.wrapped {
					tokens[count] = {kind = .Close_Paren, span = {1, arg_end, arg_end + 1}, origin = type_of((syntax.Token{}).origin)(count)}
					count += 1
				}
				tokens[count] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = type_of((syntax.Token{}).origin)(count)}
				count += 1
				tokens[count] = {kind = .EOF, span = {1, end, end}, origin = type_of((syntax.Token{}).origin)(count)}
				count += 1
				nodes: [12]syntax.Node
				nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count)}}
				nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count - 1)}}
				nodes[2] = {kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}}
				nodes[3] = {kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}}
				nodes[4] = {kind = .Name, parent = 3, span = {1, 1, 8}, tokens = {1, 2}}
				nodes[5] = {kind = .Argument_List, parent = 2, span = {1, 8, end}, tokens = {2, syntax.Token_Index(count - 1)}}
				node_count := 6
				parent := syntax.Node_ID(6)
				if example.wrapped {
					nodes[node_count] = {kind = .Parenthesized_Expression, parent = parent, span = {1, 9, arg_end + 1}, tokens = {3, syntax.Token_Index(arg_last + 1)}}
					node_count += 1
					parent = syntax.Node_ID(node_count)
				}
				if example.selector {
					nodes[node_count] = {kind = .Selector_Expression, parent = parent, span = {1, start, arg_end}, tokens = {syntax.Token_Index(arg_first), syntax.Token_Index(arg_last)}}
					node_count += 1
					parent = syntax.Node_ID(node_count)
				}
				nodes[node_count] = {kind = .Identifier_Expression, parent = parent, span = {1, start, start + 1}, tokens = {syntax.Token_Index(arg_first), syntax.Token_Index(arg_first + 1)}}
				node_count += 1
				if example.selector {
					nodes[node_count] = {kind = .Operator, parent = parent, span = {1, start + 1, start + 2}, tokens = {syntax.Token_Index(arg_first + 1), syntax.Token_Index(arg_first + 2)}}
					node_count += 1
					nodes[node_count] = {kind = .Name, parent = parent, span = {1, start + 2, start + 3}, tokens = {syntax.Token_Index(arg_first + 2), syntax.Token_Index(arg_first + 3)}}
					node_count += 1
				}
				tree, tree_error := syntax.create_tree(snapshot, tokens[:count], nodes[:node_count], context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
				defer syntax.destroy_tree(&tree)
				artifact, artifact_error := create_artifact(context.allocator)
				if !testing.expect_value(t, artifact_error, Error.None) {return}
				defer destroy_artifact(&artifact)
				checker, checker_error := create_retained_checker(artifact, context.allocator)
				if !testing.expect_value(t, checker_error, Error.None) {return}
				defer destroy_retained_checker(&checker)
				scope, _ := artifact_scope(artifact, 0, .Package)
				messages: [1]diagnostic.Message
				text: [256]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
				input := Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
					diagnostics = &sink, scratch = context.allocator,
				}
				report: Uncovered_Report
				operand, error := check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "'#defined' is only allowed within a procedure, prefer the replacement '#config(NAME, default_value)'")
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
				}
				input.diagnostics = nil
				_, error = check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.Uncovered_Construct)
				input.diagnostics = &sink
				input.scope, _ = artifact_scope(artifact, scope, .Block)
				_, error = check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 32}, tokens = {0, 14}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 32}, tokens = {0, 13}},
			{kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 7, 32}, tokens = {2, 13}},
			{kind = .Call_Expression, parent = 6, span = {1, 8, 19}, tokens = {3, 8}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 8, 15}, tokens = {3, 4}},
			{kind = .Argument_List, parent = 7, span = {1, 15, 19}, tokens = {4, 8}},
			{kind = .Unary_Expression, parent = 9, span = {1, 16, 18}, tokens = {5, 7}},
			{kind = .Operator, parent = 10, span = {1, 16, 17}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 17, 18}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 21, 25}, tokens = {9, 10}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 27, 31}, tokens = {11, 12}},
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
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		messages: [2]diagnostic.Message
		notes: [1]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = universe, node = 2, snapshot = snapshot,
			description = description, diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
			testing.expect_value(t, messages[0].primary, source.Span{1, 16, 18})
			testing.expect_value(t, messages[1].message, "'#assert' expects either 1 or 2 arguments, got 3")
			testing.expect_value(t, messages[1].primary, source.Span{1, 0, 32})
		}
		empty_scope, _ := artifact_scope(artifact, 0, .Package)
		input.scope = empty_scope
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 33}, tokens = {0, 16}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
		{kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
		{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 1, 8}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 2, span = {1, 8, 10}, tokens = {2, 4}},
		{kind = .Call_Expression, parent = 1, span = {1, 11, 23}, tokens = {4, 11}},
		{kind = .Basic_Directive, parent = 7, span = {1, 11, 18}, tokens = {4, 6}},
		{kind = .Operator, parent = 8, span = {1, 11, 12}, tokens = {4, 5}},
		{kind = .Name, parent = 8, span = {1, 12, 18}, tokens = {5, 6}},
		{kind = .Argument_List, parent = 7, span = {1, 18, 23}, tokens = {6, 11}},
		{kind = .Parenthesized_Expression, parent = 11, span = {1, 19, 22}, tokens = {7, 10}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 20, 21}, tokens = {8, 9}},
		{kind = .Call_Expression, parent = 1, span = {1, 24, 33}, tokens = {11, 15}},
		{kind = .Basic_Directive, parent = 14, span = {1, 24, 31}, tokens = {11, 13}},
		{kind = .Operator, parent = 15, span = {1, 24, 25}, tokens = {11, 12}},
		{kind = .Name, parent = 15, span = {1, 25, 31}, tokens = {12, 13}},
		{kind = .Argument_List, parent = 14, span = {1, 31, 33}, tokens = {13, 15}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	messages: [3]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	for node in ([3]syntax.Node_ID{2, 7, 14}) {
		input.node = node
		result, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	}
	if testing.expect_value(t, sink.message_count, 3) {
		testing.expect_value(t, messages[0].message, "'#defined' expects 1 argument, got 0")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
		testing.expect_value(t, messages[1].message, "'#config' expects 2 arguments, got 1")
		testing.expect_value(t, messages[1].primary, source.Span{1, 11, 23})
		testing.expect_value(t, messages[2].message, "'#assert' expects either 1 or 2 arguments, got 0")
		testing.expect_value(t, messages[2].primary, source.Span{1, 24, 33})
	}
	input.node, input.diagnostics = 2, nil
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
