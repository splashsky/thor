package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_scalar_selector, m3expr_string_missing_selector and m3expr_scalar_pointer_selector.
@(test)
retained_scalar_selector_reports_missing_field :: proc(t: ^testing.T) {
	for example in ([?]struct {
		kind: target.Basic_Kind,
		alias, pointer, named, covered: bool,
		message: string,
	}{
		{.Int, false, false, false, true, "'v' of type 'int' has no field 'foo'"},
		{.Bool, false, false, false, true, "'v' of type 'bool' has no field 'foo'"},
		{.F32, false, false, false, true, "'v' of type 'f32' has no field 'foo'"},
		{.String, false, false, false, true, "'v' of type 'string' has no field 'foo'"},
		{.CString, false, false, false, true, "'v' of type 'cstring' has no field 'foo'"},
		{.String16, false, false, false, true, "'v' of type 'string16' has no field 'foo'"},
		{.CString16, false, false, false, true, "'v' of type 'cstring16' has no field 'foo'"},
		{.Int, true, false, false, true, "'v' of type 'int' has no field 'foo'"},
		{.Int, false, true, false, true, "'v' of type '^int' has no field 'foo'"},
		{.String, false, true, false, true, "'v' of type '^string' has no field 'foo'"},
		{.Int, false, false, true, true, "'v' of type 'Count' has no field 'foo'"},
		{.Int, false, true, true, true, "'v' of type '^Count' has no field 'foo'"},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "v.foo", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [4]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Dot, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 5}, origin = 2},
			{kind = .EOF, span = {1, 5, 5}, origin = 3},
		}


		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 4}},
			{kind = .Selector_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		type, type_error := retained_typed_basic(artifact, example.kind)
		if !testing.expect_value(t, type_error, Error.None) {return}
		if example.alias {type, _ = artifact_alias(artifact, type)}
		if example.named {
			type, _ = artifact_distinct(artifact, type)
			_, _ = artifact_symbol(artifact, "Count", scope, .Type_Name, type, false, {})
		}
		if example.pointer {type, _ = artifact_pointer(artifact, type)}
		data := (^Retained_Checker_Data)(checker)
		_, add_error := retained_universe_add(data, "v", .Variable, {mode = .Variable, type = type})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 5}})
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 1})
			}
			input.diagnostics = nil
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

// Reference: m3expr_scalar_selector and m3expr_simd_selector.
@(test)
retained_scalar_and_simd_selector_accept_wrapped_base :: proc(t: ^testing.T) {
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
	integer, _ := retained_typed_basic(artifact, .Int)
	element, _ := retained_typed_basic(artifact, .F32)
	vector, _ := retained_simd_type(artifact, element, 4)
	data := (^Retained_Checker_Data)(checker)
	for binding in ([?]struct {name: string, type: Type_ID}{{"v", integer}, {"w", vector}}) {
		_, add_error := retained_universe_add(data, binding.name, .Variable, {mode = .Variable, type = binding.type})
		if !testing.expect_value(t, add_error, Error.None) {return}
	}
	for simd in ([2]bool{false, true}) {
		for wrapped in ([2]bool{false, true}) {
			text := "( w ).foo" if simd else "( v ).foo"
			if !wrapped {text = "w.foo" if simd else "v.foo"}
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			bare_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 5}}, {kind = .EOF, span = {1, 5, 5}},
			}
			bare_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 5}, tokens = {0, 4}},
				{kind = .Selector_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Name, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
			}
			wrapped_tokens := [?]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 2, 3}},
				{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Dot, span = {1, 5, 6}},
				{kind = .Identifier, span = {1, 6, 9}}, {kind = .EOF, span = {1, 9, 9}},
			}
			wrapped_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 9}, tokens = {0, 6}},
				{kind = .Selector_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 5}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 2, 3}, tokens = {1, 2}},
				{kind = .Operator, parent = 2, span = {1, 5, 6}, tokens = {3, 4}},
				{kind = .Name, parent = 2, span = {1, 6, 9}, tokens = {4, 5}},
			}
			tokens := wrapped_tokens[:] if wrapped else bare_tokens[:]
			nodes := wrapped_nodes[:] if wrapped else bare_nodes[:]
			tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			messages: [1]diagnostic.Message
			message_text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
				description = description, scratch = context.allocator, diagnostics = &sink,
			}
			report: Uncovered_Report
			value, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "'(v)' of type 'int' has no field 'foo'" if wrapped else "'v' of type 'int' has no field 'foo'"
				if simd {expected = "Extracting elements from a #simd array using .foo syntax is disallowed, prefer `swizzle`"}
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5} if wrapped else source.Span{1, 0, 1})
			}
			syntax.destroy_tree(&tree)
			source.destroy_snapshot(&snapshot)
		}
	}
}
