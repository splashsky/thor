package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_scalar_selector.
@(test)
retained_scalar_selector_reports_missing_field :: proc(t: ^testing.T) {
	for example in ([?]struct {
		kind: target.Basic_Kind,
		alias, pointer, covered: bool,
		message: string,
	}{
		{.Int, false, false, true, "'v' of type 'int' has no field 'foo'"},
		{.Bool, false, false, true, "'v' of type 'bool' has no field 'foo'"},
		{.F32, false, false, true, "'v' of type 'f32' has no field 'foo'"},
		{.String, false, false, false, ""},
		{.Int, true, false, false, ""},
		{.Int, false, true, false, ""},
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
