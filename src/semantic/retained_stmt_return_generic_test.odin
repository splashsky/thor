package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_return_count_renders_checked_generic_instances :: proc(t: ^testing.T) {
	for example in ([?]struct {complete, alias, is_union: bool, error: Error}{
		{true, false, false, .None},
		{true, true, false, .None},
		{true, false, true, .None},
		{false, false, false, .Uncovered_Construct},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "return x", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Return, span = {1, 0, 6}},
			{kind = .Identifier, span = {1, 7, 8}, origin = 1},
			{kind = .EOF, span = {1, 8, 8}, origin = 2},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 8}, tokens = {0, 3}},
			{kind = .Procedure_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Return_Statement, parent = 2, span = {1, 0, 8}, tokens = {0, 2}},
			{kind = .Operator, parent = 3, span = {1, 0, 6}, tokens = {0, 1}},
			{kind = .Expression_List, parent = 3, span = {1, 7, 8}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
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
		pkg, _ := artifact_scope(artifact, 0, .Package)
		scope, _ := artifact_scope(artifact, pkg, .Procedure)
		members, _ := artifact_scope(artifact, pkg, .Block)
		base := Type_ID(0)
		integer, _ := retained_typed_basic(artifact, .Int)
		if example.is_union {
			boolean, _ := retained_typed_basic(artifact, .Bool)
			if !testing.expect_value(t, retained_union_add(artifact, members, integer, {}), Error.None) ||
			   !testing.expect_value(t, retained_union_add(artifact, members, boolean, {}), Error.None) {return}
			union_error: Error
			base, union_error = retained_union_type(artifact, members, description = target.windows_amd64())
			if !testing.expect_value(t, union_error, Error.None) {return}
		} else {
			base, _ = retained_struct_type(artifact, members)
		}
		owner, _ := artifact_symbol(artifact, "Box", pkg, .Constant, 0, false, {})
		args := [?]Retained_Operand{{mode = .Type, type = integer}}
		instance, _, instance_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
		if !testing.expect_value(t, instance_error, Error.None) {return}
		names := [?]Retained_Generic_Record_Parameter{{name = "T"}}
		if !testing.expect_value(t, retained_generic_instance_names(checker, instance, names[:]), Error.None) {return}
		if example.complete {
			if !testing.expect_value(t, retained_generic_instance_complete(artifact, instance, base), Error.None) {return}
		}
		if example.alias {
			instance, instance_error = artifact_alias(artifact, instance)
			if !testing.expect_value(t, instance_error, Error.None) {return}
		}
		value, _ := artifact_symbol(artifact, "x", scope, .Variable, instance, false, {})
		if !testing.expect_value(t, retained_register_lexical_operand(checker, value, .Value), Error.None) {return}
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		for _ in 0..<2 {
			if !testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None) {return}
		}
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		messages: [2]diagnostic.Message
		buffer: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
			description = target.windows_amd64(), enclosing_procedure = signature,
			diagnostics = &sink, scratch = context.allocator,
		}
		report: Uncovered_Report
		got := check_retained_statement(input, &report)
		if !testing.expect_value(t, got, example.error) {continue}
		if example.complete && testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expected 2 return values, got 1 (Box($T=int))")
			testing.expect_value(t, messages[0].primary, nodes[2].span)
		} else if !example.complete {
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}
