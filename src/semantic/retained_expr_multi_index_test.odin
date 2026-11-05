package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_multipointer_index_requires_writable_origin_proof :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "p[i]", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Bracket, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Bracket, span = {1, 3, 4}},
		{kind = .EOF, span = {1, 4, 4}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
		{kind = .Index_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Subscript, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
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
	integer, _ := retained_typed_basic(artifact, .Int)
	pointer, _ := artifact_multi_pointer(artifact, integer)
	global, _ := artifact_symbol(artifact, "global", pkg, .Variable, pointer, false, {})
	local, _ := artifact_symbol(artifact, "p", scope, .Variable, pointer, false, {})
	index, _ := artifact_symbol(artifact, "i", scope, .Variable, integer, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local, .Value), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, index, .Value), Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	for example in ([?]struct {symbol: Symbol_ID, writable: bool}{{global, false}, {local, true}}) {
		base := Retained_Operand{mode = .Value, type = pointer, symbol = example.symbol}
		value, error := retained_runtime_index(input, &report, nodes[1], base, 5)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Variable)
		testing.expect_value(t, value.type, integer)
		testing.expect_value(t, value.writable_indirect, example.writable)
	}
	array, _ := artifact_array(artifact, integer, 4)
	slice, _ := artifact_slice(artifact, integer)
	array_pointer, _ := artifact_pointer(artifact, array)
	local_array, _ := artifact_symbol(artifact, "a", scope, .Variable, array, false, {})
	array_parameter, _ := artifact_symbol(artifact, "v", scope, .Variable, array, false, {})
	slice_parameter, _ := artifact_symbol(artifact, "s", scope, .Variable, slice, false, {})
	global_array, _ := artifact_symbol(artifact, "ga", pkg, .Variable, array, false, {})
	global_slice, _ := artifact_symbol(artifact, "gs", pkg, .Variable, slice, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local_array, .Variable), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, array_parameter, .Value), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, slice_parameter, .Value), Error.None)
	for example in ([?]struct {
		base: Retained_Operand,
		mode: Addressing_Mode,
		writable: bool,
	}{
		{{mode = .Variable, type = array, symbol = local_array}, .Variable, true},
		{{mode = .Value, type = array, symbol = array_parameter}, .Value, false},
		{{mode = .Variable, type = array, symbol = global_array}, .Variable, false},
		{{mode = .Variable, type = array}, .Variable, false},
		{{mode = .Value, type = array_pointer}, .Variable, true},
		{{mode = .Value, type = slice, symbol = slice_parameter}, .Variable, true},
		{{mode = .Value, type = slice, symbol = global_slice}, .Variable, false},
		{{mode = .Value, type = slice}, .Variable, true},
	}) {
		value, error := retained_runtime_index(input, &report, nodes[1], example.base, 5)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.mode)
		testing.expect_value(t, value.type, integer)
		testing.expect_value(t, value.writable_indirect, example.writable)
	}
}
