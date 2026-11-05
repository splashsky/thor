package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3stmt_optional_return_boolean.
@(test)
retained_optional_return_checks_boolean_results :: proc(t: ^testing.T) {
	for example in ([?]struct {
		status, result: target.Basic_Kind,
		untyped, multiple, named, deferred, void: bool,
		error: Error,
		message: string,
	}{
		{.Bool, .Bool, true, false, false, false, false, .None, ""},
		{.B32, .Bool, false, false, false, false, false, .None, ""},
		{.Invalid, .Invalid, false, false, false, false, false, .None, ""},
		{.Invalid, .Invalid, false, true, true, false, false, .None, ""},
		{.Invalid, .Any, false, false, false, false, false, .None, ""},
		{.Invalid, .Bool, false, false, false, false, false, .Uncovered_Construct, ""},
		{.Bool, .B8, false, true, true, false, false, .None, ""},
		{.Bool, .Any, true, false, false, false, false, .None, ""},
		{.B32, .Any, false, true, true, false, false, .None, ""},
		{.Bool, .Any, false, true, false, false, false, .None, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return"},
		{.Bool, .Any, false, false, false, true, false, .None, "'or_return' cannot be used within a defer statement"},
		{.Bool, .Bool, false, true, false, false, false, .None, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return"},
		{.Bool, .Int, false, false, false, false, false, .None, "Cannot assign end value of type 'bool' to 'int' in 'or_return'"},
		{.Int, .Int, false, false, false, false, false, .None, "'or_return' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got int"},
		{.Bool, .Int, true, false, false, false, false, .None, "Cannot assign end value of type 'untyped bool' to 'int' in 'or_return'"},
		{.Bool, .Int, false, true, true, false, false, .None, "Cannot assign end value of type 'bool' to 'int' in 'or_return'"},
		{.Bool, .Int, false, true, false, false, false, .None, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return"},
		{.Bool, .Bool, false, false, false, true, false, .None, "'or_return' cannot be used within a defer statement"},
		{.Bool, .Bool, false, false, false, true, true, .None, "'or_return' requires the current procedure to have at least one return value"},
		{.Bool, .Int, false, false, false, true, false, .None, "Cannot assign end value of type 'bool' to 'int' in 'or_return'"},
		{.Bool, .Bool, false, true, false, true, false, .None, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return"},
		{.Bool, .Int, false, true, false, true, false, .None, "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return"},
	}) {
		text := "b or_return"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [3]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Kw_Or_Return, span = {1, 2, 11}, origin = 1},
			{kind = .EOF, span = {1, 11, 11}, origin = 2},
		}
		nodes: [8]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, 11}, tokens = {0, 3}}
		nodes[1] = {kind = .Procedure_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 2}}
		parent := syntax.Node_ID(2)
		count := 2
		if example.deferred {
			nodes[count] = {kind = .Defer_Statement, parent = parent, span = {1, 0, 11}, tokens = {0, 2}}
			count += 1
			parent += 1
		}
		statement := syntax.Node_ID(count + 1)
		nodes[count] = {kind = .Expression_Statement, parent = parent, span = {1, 0, 11}, tokens = {0, 2}}
		nodes[count + 1] = {kind = .Expression_List, parent = statement, span = {1, 0, 11}, tokens = {0, 2}}
		nodes[count + 2] = {kind = .Or_Return_Expression, parent = statement + 1, span = {1, 0, 11}, tokens = {0, 2}}
		nodes[count + 3] = {kind = .Identifier_Expression, parent = statement + 2, span = {1, 0, 1}, tokens = {0, 1}}
		nodes[count + 4] = {kind = .Operator, parent = statement + 2, span = {1, 2, 11}, tokens = {1, 2}}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:count + 5], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Procedure)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		result_type, _ := retained_typed_basic(artifact, example.result)
		if example.result == .Invalid {
			integer, _ := retained_typed_basic(artifact, .Int)
			result_type, _ = artifact_pointer(artifact, integer)
		}
		if example.multiple {
			integer, _ := retained_typed_basic(artifact, .Int)
			name := "value" if example.named else ""
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, integer, {}), Error.None)
		}
		name := "success" if example.named else ""
		if !example.void {
			testing.expect_value(t, retained_proc_add(artifact, params, results, true, name, result_type, {}), Error.None)
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) ||
		   !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		status, _ := retained_typed_basic(artifact, example.status)
		if example.status == .Invalid {
			integer, _ := retained_typed_basic(artifact, .Int)
			status, _ = artifact_pointer(artifact, integer)
		}
		operand := Retained_Operand{mode = .Variable, type = status}
		kind := Symbol_Kind.Variable
		if example.untyped {
			operand.type, _ = retained_untyped_basic(artifact, .Bool)
			operand.exact, _ = retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_bool(true))
			operand.mode, kind = .Constant, .Constant
		}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "b", kind, operand)
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [3]diagnostic.Message
		notes: [3]string
		buffer: [1024]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = statement, snapshot = snapshot,
			enclosing_procedure = signature, diagnostics = &sink, scratch = context.allocator,
			description = target.windows_amd64(),
		}
		report: Uncovered_Report
		testing.expect_value(t, check_retained_statement(input, &report), example.error)
		if example.status == .Invalid && example.result == .Any {
			input.options.no_rtti = true
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
			input.options.no_rtti = false
		}
		expected_count := 0
		if example.message != "" {expected_count += 1}
		if example.multiple && !example.named && example.result == .Int {expected_count += 1}
		if example.deferred && (example.void || example.multiple && !example.named || example.result == .Int) {
			expected_count += 1
		}
		if example.message != "" && testing.expect_value(t, sink.message_count, expected_count) {
			testing.expect_value(t, messages[0].message, example.message)
			span := source.Span{1, 0, 11}
			if example.status == .Int {span.end = 1}
			testing.expect_value(t, messages[0].primary, span)
			if example.result == .Int && example.status != .Int {
				mismatch := 0
				if example.multiple && !example.named {
					mismatch = 1
					testing.expect_value(t, messages[mismatch].message, "Cannot assign end value of type 'bool' to 'int' in 'or_return'")
				}
				testing.expect_value(t, len(messages[mismatch].notes), 1)
				if len(messages[mismatch].notes) == 1 {
					note := "\tProcedure return value type: int"
					if example.multiple {note = "\tProcedure return value types: (int, int)"}
					testing.expect_value(t, messages[mismatch].notes[0], note)
				}
			}
			if example.deferred {
				testing.expect_value(t, messages[expected_count - 1].message, "'or_return' cannot be used within a defer statement")
			}
			if expected_count > 1 {
				sink = Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:], error_limit = 1}
				testing.expect_value(t, check_retained_statement(input, &report), Error.Diagnostic_Limit)
				testing.expect_value(t, sink.error_count, 2)
			}
			input.diagnostics = nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		} else if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}
