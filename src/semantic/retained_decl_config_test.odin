package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_config_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if len(output) < 1 {return {}, false, .Too_Small}
	(^int)(user_data)^ += 1
	output[0] = 1
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

// Reference: m3decl_config_nonconstant_default.
@(test)
retained_config_rejects_nonconstant_default_before_override :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "#config(FEATURE, x)" if !wrapped else "#config(FEATURE, (x))"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens: [10]syntax.Token
		tokens[0] = {kind = .Hash, span = {1, 0, 1}}
		tokens[1] = {kind = .Identifier, span = {1, 1, 7}, origin = 1}
		tokens[2] = {kind = .Open_Paren, span = {1, 7, 8}, origin = 2}
		tokens[3] = {kind = .Identifier, span = {1, 8, 15}, origin = 3}
		tokens[4] = {kind = .Comma, span = {1, 15, 16}, origin = 4}
		value_start := u64(17)
		count := 8
		if wrapped {
			tokens[5] = {kind = .Open_Paren, span = {1, 17, 18}, origin = 5}
			value_start = 18
			count = 10
		}

		// Reference: m3decl_config_invalid_name.
		@(test)
		retained_config_rejects_invalid_name_before_default :: proc(t: ^testing.T) {
			for example in ([?]struct {text, name, finding: string, token: type_of((syntax.Token{}).kind), wrapped: bool}{
				{"#config(123, missing)", "123", "'#config' expects an identifier, got basic literal", .Integer, false},
				{"#config((123), missing)", "123", "'#config' expects an identifier, got basic literal", .Integer, true},
				{"#config(context, missing)", "context", "'#config' expects an identifier, got implicit", .Kw_Context, false},
				{"#config((typeid), missing)", "typeid", "'#config' expects an identifier, got typeid", .Kw_Typeid, true},
			}) {
				snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
				if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
				defer source.destroy_snapshot(&snapshot)
				end := u64(len(example.text))
				start := u64(8)
				count := 8
				tokens: [10]syntax.Token
				tokens[0] = {kind = .Hash, span = {1, 0, 1}}
				tokens[1] = {kind = .Identifier, span = {1, 1, 7}, origin = 1}
				tokens[2] = {kind = .Open_Paren, span = {1, 7, 8}, origin = 2}
				if example.wrapped {
					tokens[3] = {kind = .Open_Paren, span = {1, 8, 9}, origin = 3}
					start, count = 9, 10
				}
				name_index := 4 if example.wrapped else 3
				name_end := start + u64(len(example.name))
				tokens[name_index] = {kind = example.token, span = {1, start, name_end}, origin = type_of((syntax.Token{}).origin)(name_index)}
				if example.wrapped {tokens[5] = {kind = .Close_Paren, span = {1, name_end, name_end + 1}, origin = 5}}
				comma := count - 4
				tokens[comma] = {kind = .Comma, span = {1, end - 10, end - 9}, origin = type_of((syntax.Token{}).origin)(comma)}
				tokens[count - 3] = {kind = .Identifier, span = {1, end - 8, end - 1}, origin = type_of((syntax.Token{}).origin)(count - 3)}
				tokens[count - 2] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = type_of((syntax.Token{}).origin)(count - 2)}
				tokens[count - 1] = {kind = .EOF, span = {1, end, end}, origin = type_of((syntax.Token{}).origin)(count - 1)}
				nodes: [9]syntax.Node
				nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count)}}
				nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count - 1)}}
				nodes[2] = {kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}}
				nodes[3] = {kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}}
				nodes[4] = {kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}}
				nodes[5] = {kind = .Argument_List, parent = 2, span = {1, 7, end}, tokens = {2, syntax.Token_Index(count - 1)}}
				kind := syntax.Kind.Identifier_Expression
				if example.token == .Integer {kind = .Literal_Expression}
				node_count := 8
				if example.wrapped {
					nodes[6] = {kind = .Parenthesized_Expression, parent = 6, span = {1, 8, name_end + 1}, tokens = {3, 6}}
					nodes[7] = {kind = kind, parent = 7, span = {1, start, name_end}, tokens = {4, 5}}
					node_count = 9
				} else {
					nodes[6] = {kind = kind, parent = 6, span = {1, start, name_end}, tokens = {3, 4}}
				}
				nodes[node_count - 1] = {kind = .Identifier_Expression, parent = 6, span = {1, end - 8, end - 1}, tokens = {syntax.Token_Index(count - 3), syntax.Token_Index(count - 2)}}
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
				operand, error := check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, example.finding)
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
				}
			}
		}
		value_index := 6 if wrapped else 5
		tokens[value_index] = {kind = .Identifier, span = {1, value_start, value_start + 1}, origin = type_of((syntax.Token{}).origin)(value_index)}
		if wrapped {tokens[7] = {kind = .Close_Paren, span = {1, 19, 20}, origin = 7}}
		end := u64(len(text))
		tokens[count - 2] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = type_of((syntax.Token{}).origin)(count - 2)}
		tokens[count - 1] = {kind = .EOF, span = {1, end, end}, origin = type_of((syntax.Token{}).origin)(count - 1)}
		nodes: [9]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count)}}
		nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, syntax.Token_Index(count - 1)}}
		nodes[2] = {kind = .Basic_Directive, parent = 2, span = {1, 0, 7}, tokens = {0, 2}}
		nodes[3] = {kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}}
		nodes[4] = {kind = .Name, parent = 3, span = {1, 1, 7}, tokens = {1, 2}}
		nodes[5] = {kind = .Argument_List, parent = 2, span = {1, 7, end}, tokens = {2, syntax.Token_Index(count - 1)}}
		nodes[6] = {kind = .Identifier_Expression, parent = 6, span = {1, 8, 15}, tokens = {3, 4}}
		node_count := 8
		if wrapped {
			nodes[7] = {kind = .Parenthesized_Expression, parent = 6, span = {1, 17, 20}, tokens = {5, 8}}
			nodes[8] = {kind = .Identifier_Expression, parent = 8, span = {1, 18, 19}, tokens = {6, 7}}
			node_count = 9
		} else {
			nodes[7] = {kind = .Identifier_Expression, parent = 6, span = {1, 17, 18}, tokens = {5, 6}}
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
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		definitions := [?]Definition{{"FEATURE", "1"}}
		messages: [1]diagnostic.Message
		buffer: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, options = {definitions = definitions[:]}, diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'#config' default value must be a constant")
			testing.expect_value(t, messages[0].primary, source.Span{1, value_start, value_start + 1})
		}
		used, used_error := retained_definition_used(checker, 0)
		testing.expect_value(t, used_error, Error.None)
		testing.expect(t, !used)
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}

// Reference: m3decl_config_override and m3decl_config_decimal.
@(test)
retained_config_uses_default_and_defined_value :: proc(t: ^testing.T) {
	for example in ([?]struct {
		name, value: string,
		kind: Exact_Kind,
		text: string,
		boolean, used: bool,
		error: Error,
	}{
		{"OTHER", "true", .Integer, "1", false, false, .None},
		{"FEATURE", "TrUe", .Bool, "", true, true, .None},
		{"FEATURE", "F", .Bool, "", false, true, .None},
		{"FEATURE", "example", .String, "example", false, true, .None},
		{"FEATURE", "'true'", .String, "true", false, true, .None},
		{"FEATURE", "12", .Integer, "12", false, true, .None},
		{"FEATURE", "00012", .Integer, "12", false, true, .None},
		{"FEATURE", "0", .Integer, "0", false, true, .None},
		{"FEATURE", "18446744073709551616", .Integer, "18446744073709551616", false, true, .None},
		{"FEATURE", "-18446744073709551616", .Integer, "-18446744073709551616", false, true, .None},
		{"FEATURE", "-0", .Integer, "0", false, true, .None},
		{"FEATURE", "0x12", .Invalid, "", false, false, .Uncovered_Construct},
		{"FEATURE", "-1.5", .Invalid, "", false, false, .Uncovered_Construct},
	}) {
		text := "# config(FEATURE, 1)"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [8]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 2, 8}, origin = 1},
			{kind = .Open_Paren, span = {1, 8, 9}, origin = 2},
			{kind = .Identifier, span = {1, 9, 16}, origin = 3},
			{kind = .Comma, span = {1, 16, 17}, origin = 4},
			{kind = .Integer, span = {1, 18, 19}, origin = 5},
			{kind = .Close_Paren, span = {1, 19, 20}, origin = 6},
			{kind = .EOF, span = {1, 20, 20}, origin = 7},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 20}, tokens = {0, 8}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 20}, tokens = {0, 7}},
			{kind = .Basic_Directive, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 3, span = {1, 2, 8}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 8, 20}, tokens = {2, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 9, 16}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 6, span = {1, 18, 19}, tokens = {5, 6}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		scope, _ := artifact_scope(artifact, 0, .Package)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		definitions := [?]Definition{{example.name, example.value}}
		evaluations := 0
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), options = {definitions = definitions[:]},
			number_reader = {user_data = &evaluations, decode = retained_config_test_number}, scratch = context.allocator,
		}
		report: Uncovered_Report
		operand, error := retained_decl_config(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, evaluations, 1)
		used, used_error := retained_definition_used(checker, 0)
		testing.expect_value(t, used_error, Error.None)
		testing.expect_value(t, used, example.used)
		if error != .None {continue}
		testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
		testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, {1, 0, 20}})
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect_value(t, value.kind, example.kind)
		basic, basic_error := retained_basic_info(artifact, operand.type)
		testing.expect_value(t, basic_error, Error.None)
		#partial switch value.kind {
		case .Bool:
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			testing.expect_value(t, value.boolean, example.boolean)
		case .Integer:
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Integer)
			testing.expect_value(t, value.components[0].text, example.text)
		case .String:
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.String)
			testing.expect_value(t, value.string_value, example.text)
		case: testing.expect(t, false)
		}
	}
}
