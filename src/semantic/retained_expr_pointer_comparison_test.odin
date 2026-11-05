package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_pointer_comparison and its wrapped form.
@(test)
retained_pointer_comparisons_use_assignment_relations :: proc(t: ^testing.T) {
	for example in ([?]struct {left, right: int, ordered, covered: bool}{
		{0, 1, false, true}, {1, 0, false, true},
		{0, 2, false, true}, {2, 0, true, true},
		{0, 0, true, true}, {1, 1, true, true},
		{3, 1, false, true}, {0, 4, false, false},
		{0, 5, false, false},
	}) {
		text := "a<b" if example.ordered else "a==b"
		op_end := u64(len(text) - 1)
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Less if example.ordered else .Equal, span = {1, 1, op_end}, origin = 1},
			{kind = .Identifier, span = {1, op_end, op_end + 1}, origin = 2},
			{kind = .EOF, span = {1, op_end + 1, op_end + 1}, origin = 3},
		}

		@(test)
		retained_context_pointer_field_compares_with_pointer :: proc(t: ^testing.T) {
			snapshot, source_error := source.create_snapshot(1, "input", "context.data==b", context.allocator)
			if !testing.expect_value(t, source_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Kw_Context, span = {1, 0, 7}},
				{kind = .Dot, span = {1, 7, 8}, origin = 1},
				{kind = .Identifier, span = {1, 8, 12}, origin = 2},
				{kind = .Equal, span = {1, 12, 14}, origin = 3},
				{kind = .Identifier, span = {1, 14, 15}, origin = 4},
				{kind = .EOF, span = {1, 15, 15}, origin = 5},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 15}, tokens = {0, 6}},
				{kind = .Binary_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 5}},
				{kind = .Selector_Expression, parent = 2, span = {1, 0, 12}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 0, 7}, tokens = {0, 1}},
				{kind = .Operator, parent = 3, span = {1, 7, 8}, tokens = {1, 2}},
				{kind = .Name, parent = 3, span = {1, 8, 12}, tokens = {2, 3}},
				{kind = .Operator, parent = 2, span = {1, 12, 14}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 14, 15}, tokens = {4, 5}},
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
			file, _ := artifact_scope(artifact, 0, .File)
			scope, _ := artifact_scope(artifact, file, .Procedure)
			params, _ := artifact_scope(artifact, scope, .Block)
			results, _ := artifact_scope(artifact, scope, .Block)
			signature, _ := retained_proc_type(artifact, params, results, "odin")
			runtime, _ := artifact_scope(artifact, 0, .Package)
			members, _ := artifact_scope(artifact, 0, .Block)
			raw, _ := retained_typed_basic(artifact, .Rawptr)
			_, _ = artifact_symbol(artifact, "data", members, .Variable, raw, false, {})
			context_type, _ := retained_struct_type(artifact, members)
			_, _ = artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
			integer, _ := retained_typed_basic(artifact, .Int)
			pointer, _ := artifact_pointer(artifact, integer)
			b, _ := artifact_symbol(artifact, "b", scope, .Variable, pointer, false, {})
			if !testing.expect_value(t, retained_register_lexical_operand(checker, b, .Variable), Error.None) {return}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
				description = target.windows_amd64(), scratch = context.allocator,
				enclosing_procedure = signature, runtime_scope = runtime, context_availability = .Available,
			}
			report: Uncovered_Report
			value, error := check_retained_expression(input, &report)
			if !testing.expect_value(t, error, Error.None) {return}
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			basic, basic_error := retained_basic_info(artifact, value.type)
			if testing.expect_value(t, basic_error, Error.None) {
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			}
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, op_end + 1}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, op_end + 1}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[0].span, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = tokens[1].span, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = tokens[2].span, tokens = {2, 3}},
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
		scope, _ := artifact_scope(artifact, pkg, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		raw, _ := retained_typed_basic(artifact, .Rawptr)
		pointer, _ := artifact_pointer(artifact, integer)
		multi, _ := artifact_multi_pointer(artifact, integer)
		named_pointer, _ := artifact_distinct(artifact, pointer)
		named_raw, _ := artifact_distinct(artifact, raw)
		other_pointer, _ := artifact_pointer(artifact, boolean)
		types := [?]Type_ID{pointer, raw, multi, named_pointer, named_raw, other_pointer}
		a, _ := artifact_symbol(artifact, "a", scope, .Variable, types[example.left], false, {})
		b, _ := artifact_symbol(artifact, "b", scope, .Variable, types[example.right], false, {})
		if !testing.expect_value(t, retained_register_lexical_operand(checker, a, .Variable), Error.None) ||
		   !testing.expect_value(t, retained_register_lexical_operand(checker, b, .Variable), Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Value)
		basic, basic_error := retained_basic_info(artifact, value.type)
		if testing.expect_value(t, basic_error, Error.None) {
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
		}
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		testing.expect_value(t, value.nonconstant_origin, syntax.Node_ID(2))
	}
}
