package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_rodata, m3fmt_rodata_dynamic and their wrapped forms.
@(test)
retained_readonly_global_requires_constant_initializer :: proc(t: ^testing.T) {
	for constant in ([2]bool{true, false}) {
		text := "@(rodata)x:=y;x"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .At, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
			{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
			{kind = .Assign, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
			{kind = .Semicolon, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 15}},
			{kind = .EOF, span = {1, 15, 15}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 15}, tokens = {0, 11}},
			{kind = .Attributed_Declaration, parent = 1, span = {1, 0, 13}, tokens = {0, 8}},
			{kind = .Attribute_List, parent = 2, span = {1, 0, 9}, tokens = {0, 4}},
			{kind = .Attribute_Group, parent = 3, span = {1, 0, 9}, tokens = {0, 4}},
			{kind = .Operator, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Attribute_Argument_List, parent = 4, span = {1, 1, 9}, tokens = {1, 4}},
			{kind = .Attribute_Entry, parent = 6, span = {1, 2, 8}, tokens = {2, 3}},
			{kind = .Name, parent = 7, span = {1, 2, 8}, tokens = {2, 3}},
			{kind = .Value_Declaration, parent = 2, span = {1, 9, 13}, tokens = {4, 8}},
			{kind = .Name, parent = 9, span = {1, 9, 10}, tokens = {4, 5}},
			{kind = .Value_Region, parent = 9, span = {1, 12, 13}, tokens = {7, 8}},
			{kind = .Expression_List, parent = 11, span = {1, 12, 13}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 12, span = {1, 12, 13}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 1, span = {1, 14, 15}, tokens = {9, 10}},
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
		integer, _ := retained_typed_basic(artifact, .Int)
		data := (^Retained_Checker_Data)(checker)
		value := Retained_Operand{mode = .Variable, type = integer}
		kind := Symbol_Kind.Variable
		if constant {
			kind, value.mode = .Constant, .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		_, y_error := retained_universe_add(data, "y", kind, value)
		if !testing.expect_value(t, y_error, Error.None) {return}
		x, _ := artifact_symbol(artifact, "x", pkg, .Variable, 0, false, {1, 9, 10})
		if !testing.expect_value(t, retained_register_entity_declaration(checker, file, {x, 1, 9, 0}), Error.None) {return}
		files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 14, snapshot = snapshot,
			description = description, scratch = context.allocator, declaration_files = files[:],
		}
		report: Uncovered_Report
		result, error := retained_resolve_entity(input, x, &report)
		if !constant {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, result.mode, Addressing_Mode.Variable)
		testing.expect(t, !result.writable_indirect)
		stored := (^Artifact_Data)(artifact).symbols[int(x) - 1]
		testing.expect(t, stored.static_storage && stored.readonly_storage)
		replayed, replay_error := retained_resolve_entity(input, x, &report)
		testing.expect_value(t, replay_error, Error.None)
		testing.expect(t, !replayed.writable_indirect)
	}
}
