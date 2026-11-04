package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_collection_missing_selector.
@(test)
retained_collection_selector_reports_missing_field :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "v.foo", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [4]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 5}, origin = 2}, {kind = .EOF, span = {1, 5, 5}, origin = 3},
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
	defer syntax.destroy_tree(&tree)
	for example in ([?]struct {kind: Type_Kind, named, pointer, union_element: bool, message: string}{
		{.Slice, false, false, false, "'v' of type '[]int' has no field 'foo'"},
		{.Dynamic_Array, false, false, false, "'v' of type '[dynamic]int' has no field 'foo'"},
		{.Fixed_Dynamic_Array, false, false, false, "'v' of type '[dynamic; 4]int' has no field 'foo'"},
		{.Map, false, false, false, "'v' of type 'map[int]int' has no field 'foo'"},
		{.Slice, true, true, false, "'v' of type '^Items' has no field 'foo'"},
		{.Slice, false, false, true, ""},
	}) {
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
		if example.union_element {
			members, _ := artifact_scope(artifact, scope, .Block)
			testing.expect_value(t, retained_union_add(artifact, members, integer, {}), Error.None)
			integer, _ = retained_union_type(artifact, members)
			_, _ = artifact_symbol(artifact, "U", scope, .Type_Name, integer, false, {})
		}
		type: Type_ID
		#partial switch example.kind {
		case .Slice: type, _ = artifact_slice(artifact, integer)
		case .Dynamic_Array: type, _ = retained_dynamic_array(artifact, integer)
		case .Fixed_Dynamic_Array: type, _ = retained_fixed_dynamic_array(artifact, integer, 4)
		case .Map: type, _ = artifact_map(artifact, integer, integer)
		case: return
		}
		if example.named {
			type, _ = artifact_distinct(artifact, type)
			_, _ = artifact_symbol(artifact, "Items", scope, .Type_Name, type, false, {})
		}
		if example.pointer {type, _ = artifact_pointer(artifact, type)}
		_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "v", .Variable, {mode = .Variable, type = type})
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
		if example.union_element {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			continue
		}
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 1})
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].code, "SEM011")
		}
		input.diagnostics = nil
		_, missing_error := check_retained_expression(input, &report)
		testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	}
}
