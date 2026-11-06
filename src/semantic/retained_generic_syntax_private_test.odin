package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
Retained_Generic_Syntax_Test :: struct {
	snapshot: source.Snapshot,
	tree: syntax.Tree,
	artifact: Artifact,
	checker: Retained_Checker,
	scope: Scope_ID,
}

@(private="package")
retained_generic_syntax_test_open :: proc(t: ^testing.T, text: string, tokens: []syntax.Token, nodes: []syntax.Node) -> (Retained_Generic_Syntax_Test, bool) {
	fixture: Retained_Generic_Syntax_Test
	snapshot, snapshot_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return {}, false}
	fixture.snapshot = snapshot
	tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return {}, false}
	fixture.tree = tree
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
		return {}, false
	}
	fixture.artifact = artifact
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
		return {}, false
	}
	fixture.checker = checker
	universe, _ := artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	fixture.scope, _ = artifact_scope(artifact, universe, .Package)
	return fixture, true
}

@(private="package")
retained_generic_syntax_test_wrap :: proc(t: ^testing.T, text: string, tokens: []syntax.Token, nodes: []syntax.Node) -> (Retained_Generic_Syntax_Test, bool) {
	if !testing.expect(t, len(nodes) > 1 && len(text) + 2 <= 256 && len(tokens) + 2 <= 128 && len(nodes) + 1 <= 128) {
		return {}, false
	}
	root := nodes[1]
	end := int(root.span.end)
	token_end := int(root.tokens.end)
	if !testing.expect(t, root.parent == 1 && root.span.start == 0 && end <= len(text) && token_end < len(tokens)) {
		return {}, false
	}
	wrapped_text: [256]u8
	wrapped_text[0] = '('
	copy(wrapped_text[1:], text[:end])
	wrapped_text[end + 1] = ')'
	copy(wrapped_text[end + 2:], text[end:])
	wrapped_tokens: [128]syntax.Token
	wrapped_tokens[0] = {kind = .Open_Paren, span = {1, 0, 1}}
	for original, index in tokens {
		token := original
		at := index + 1
		shift := u64(1)
		if index >= token_end {at += 1; shift += 1}
		token.span.start += shift
		token.span.end += shift
		wrapped_tokens[at] = token
	}
	wrapped_tokens[token_end + 1] = {kind = .Close_Paren, span = {1, u64(end + 1), u64(end + 2)}}
	wrapped_nodes: [128]syntax.Node
	wrapped_nodes[0] = nodes[0]
	wrapped_nodes[0].span.end += 2
	wrapped_nodes[0].tokens.end += 2
	wrapped_nodes[1] = {.Parenthesized_Expression, 1, {1, 0, u64(end + 2)}, {0, syntax.Token_Index(token_end + 2)}}
	for original, index in nodes[1:] {
		node := original
		if index == 0 {node.parent = 2} else if node.parent != 1 {node.parent += 1}
		shift := u64(1)
		if node.span.start >= u64(end) {shift += 1}
		node.span.start += shift
		node.span.end += shift
		node.tokens.start += syntax.Token_Index(shift)
		node.tokens.end += syntax.Token_Index(shift)
		wrapped_nodes[index + 2] = node
	}
	return retained_generic_syntax_test_open(t, string(wrapped_text[:len(text) + 2]), wrapped_tokens[:len(tokens) + 2], wrapped_nodes[:len(nodes) + 1])
}

@(private="package")
retained_generic_syntax_test_close :: proc(fixture: ^Retained_Generic_Syntax_Test) {
	destroy_retained_checker(&fixture.checker)
	destroy_artifact(&fixture.artifact)
	syntax.destroy_tree(&fixture.tree)
	source.destroy_snapshot(&fixture.snapshot)
}

@(private="package")
retained_generic_syntax_test_input :: proc(fixture: Retained_Generic_Syntax_Test) -> Retained_Check_Input {
	return {
		checker = fixture.checker, tree = fixture.tree, scope = fixture.scope,
		snapshot = fixture.snapshot, description = target.windows_amd64(), scratch = context.allocator,
	}
}

// Reference: m3generics_syntax_array_count and m3generics_syntax_array_reuse.
@(test)
retained_generic_private_array_bindings_are_atomic :: proc(t: ^testing.T) {
	text := "[$N]$T [N]T"
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Dollar, span = {1, 1, 2}}, {kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Bracket, span = {1, 3, 4}},
		{kind = .Dollar, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}}, {kind = .Open_Bracket, span = {1, 7, 8}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .Close_Bracket, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 11}, {0, 11}},
		{.Array_Type, 1, {1, 0, 6}, {0, 6}},
		{.Type_Parameters, 2, {1, 0, 4}, {0, 4}},
		{.Polymorphic_Type, 3, {1, 1, 3}, {1, 3}},
		{.Operator, 4, {1, 1, 2}, {1, 2}}, {.Name, 4, {1, 2, 3}, {2, 3}},
		{.Polymorphic_Type, 2, {1, 4, 6}, {4, 6}},
		{.Operator, 7, {1, 4, 5}, {4, 5}}, {.Name, 7, {1, 5, 6}, {5, 6}},
		{.Array_Type, 1, {1, 7, 11}, {6, 10}},
		{.Type_Parameters, 10, {1, 7, 10}, {6, 9}},
		{.Identifier_Expression, 11, {1, 8, 9}, {7, 8}},
		{.Identifier_Expression, 10, {1, 10, 11}, {9, 10}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
	integer, _ := retained_typed_basic(fixture.artifact, .I32)
	actual, _ := artifact_array(fixture.artifact, integer, 3)
	wrong, _ := artifact_array(fixture.artifact, integer, 4)
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	bindings: [2]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:1], &count, &report)
	testing.expect_value(t, error, Error.Too_Small)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 0)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, bindings[0].name, "N")
	testing.expect_value(t, bindings[0].count, u64(3))
	testing.expect_value(t, bindings[1].name, "T")
	testing.expect_value(t, bindings[1].type, integer)
	second := syntax.Node_ID(10 + index)
	matched, error = retained_deduce_polymorphic_syntax(input, second, wrong, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, bindings[0].count, u64(3))
	matched, error = retained_deduce_polymorphic_syntax(input, second, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	}
}

// Reference: m3generics_syntax_array_concrete.
@(test)
retained_generic_private_array_matches_concrete_element :: proc(t: ^testing.T) {
	text := "[$N]int"
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Dollar, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Bracket, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 7}}, {kind = .EOF, span = {1, 7, 7}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 7}, {0, 6}}, {.Array_Type, 1, {1, 0, 7}, {0, 5}},
		{.Type_Parameters, 2, {1, 0, 4}, {0, 4}}, {.Polymorphic_Type, 3, {1, 1, 3}, {1, 3}},
		{.Operator, 4, {1, 1, 2}, {1, 2}}, {.Name, 4, {1, 2, 3}, {2, 3}},
		{.Identifier_Expression, 2, {1, 4, 7}, {4, 5}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
	int_symbol, _ := lookup_name(fixture.artifact, fixture.scope, "int")
	integer, _ := symbol_type(fixture.artifact, int_symbol)
	short, _ := retained_typed_basic(fixture.artifact, .I32)
	actual, _ := artifact_array(fixture.artifact, integer, 3)
	wrong, _ := artifact_array(fixture.artifact, short, 3)
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	bindings: [1]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, wrong, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 0)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, bindings[0].count, u64(3))
	}
}

// Reference: m3generics_syntax_matrix and m3generics_syntax_matrix_conflict.
@(test)
retained_generic_private_matrix_bindings_are_atomic :: proc(t: ^testing.T) {
	text := "matrix[$R,$C]$T matrix[R,C]T"
	tokens := [?]syntax.Token{
		{kind = .Kw_Matrix, span = {1, 0, 6}}, {kind = .Open_Bracket, span = {1, 6, 7}}, {kind = .Dollar, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Comma, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}}, {kind = .Close_Bracket, span = {1, 12, 13}},
		{kind = .Dollar, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 15}}, {kind = .Kw_Matrix, span = {1, 16, 22}},
		{kind = .Open_Bracket, span = {1, 22, 23}}, {kind = .Identifier, span = {1, 23, 24}}, {kind = .Comma, span = {1, 24, 25}},
		{kind = .Identifier, span = {1, 25, 26}}, {kind = .Close_Bracket, span = {1, 26, 27}}, {kind = .Identifier, span = {1, 27, 28}}, {kind = .EOF, span = {1, 28, 28}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 28}, {0, 18}},
		{.Matrix_Type, 1, {1, 0, 15}, {0, 10}}, {.Operator, 2, {1, 0, 6}, {0, 1}},
		{.Type_Parameters, 2, {1, 6, 13}, {1, 8}},
		{.Polymorphic_Type, 4, {1, 7, 9}, {2, 4}}, {.Operator, 5, {1, 7, 8}, {2, 3}}, {.Name, 5, {1, 8, 9}, {3, 4}},
		{.Operator, 4, {1, 9, 10}, {4, 5}},
		{.Polymorphic_Type, 4, {1, 10, 12}, {5, 7}}, {.Operator, 9, {1, 10, 11}, {5, 6}}, {.Name, 9, {1, 11, 12}, {6, 7}},
		{.Polymorphic_Type, 2, {1, 13, 15}, {8, 10}}, {.Operator, 12, {1, 13, 14}, {8, 9}}, {.Name, 12, {1, 14, 15}, {9, 10}},
		{.Matrix_Type, 1, {1, 16, 28}, {10, 17}}, {.Operator, 15, {1, 16, 22}, {10, 11}},
		{.Type_Parameters, 15, {1, 22, 27}, {11, 16}},
		{.Identifier_Expression, 17, {1, 23, 24}, {12, 13}}, {.Operator, 17, {1, 24, 25}, {13, 14}},
		{.Identifier_Expression, 17, {1, 25, 26}, {14, 15}}, {.Identifier_Expression, 15, {1, 27, 28}, {16, 17}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
	element, _ := retained_typed_basic(fixture.artifact, .F32)
	actual, _ := artifact_matrix(fixture.artifact, element, 2, 3)
	wrong, _ := artifact_matrix(fixture.artifact, element, 2, 4)
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	bindings: [3]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, bindings[0].name, "R")
	testing.expect_value(t, bindings[0].count, u64(2))
	testing.expect_value(t, bindings[1].name, "C")
	testing.expect_value(t, bindings[1].count, u64(3))
	testing.expect_value(t, bindings[2].name, "T")
	second := syntax.Node_ID(15 + index)
	matched, error = retained_deduce_polymorphic_syntax(input, second, wrong, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, bindings[1].count, u64(3))
	matched, error = retained_deduce_polymorphic_syntax(input, second, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	}
}

// Reference: m3generics_syntax_nested_map.
@(test)
retained_generic_private_nested_bindings_are_atomic :: proc(t: ^testing.T) {
	text := "map[$K]^[$N]$T"
	tokens := [?]syntax.Token{
		{kind = .Kw_Map, span = {1, 0, 3}}, {kind = .Open_Bracket, span = {1, 3, 4}}, {kind = .Dollar, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
		{kind = .Close_Bracket, span = {1, 6, 7}}, {kind = .Pointer, span = {1, 7, 8}}, {kind = .Open_Bracket, span = {1, 8, 9}},
		{kind = .Dollar, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}}, {kind = .Close_Bracket, span = {1, 11, 12}},
		{kind = .Dollar, span = {1, 12, 13}}, {kind = .Identifier, span = {1, 13, 14}}, {kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 14}, {0, 13}}, {.Map_Type, 1, {1, 0, 14}, {0, 12}},
		{.Operator, 2, {1, 0, 3}, {0, 1}}, {.Type_Parameters, 2, {1, 3, 7}, {1, 5}},
		{.Polymorphic_Type, 4, {1, 4, 6}, {2, 4}}, {.Operator, 5, {1, 4, 5}, {2, 3}}, {.Name, 5, {1, 5, 6}, {3, 4}},
		{.Pointer_Type, 2, {1, 7, 14}, {5, 12}}, {.Operator, 8, {1, 7, 8}, {5, 6}},
		{.Array_Type, 8, {1, 8, 14}, {6, 12}}, {.Type_Parameters, 10, {1, 8, 12}, {6, 10}},
		{.Polymorphic_Type, 11, {1, 9, 11}, {7, 9}}, {.Operator, 12, {1, 9, 10}, {7, 8}}, {.Name, 12, {1, 10, 11}, {8, 9}},
		{.Polymorphic_Type, 10, {1, 12, 14}, {10, 12}}, {.Operator, 15, {1, 12, 13}, {10, 11}}, {.Name, 15, {1, 13, 14}, {11, 12}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
	key, _ := artifact_integer(fixture.artifact, true, 64)
	element, _ := artifact_integer(fixture.artifact, true, 32)
	array, _ := artifact_array(fixture.artifact, element, 3)
	pointer, _ := artifact_pointer(fixture.artifact, array)
	actual, _ := artifact_map(fixture.artifact, key, pointer)
	other_array, _ := artifact_array(fixture.artifact, element, 4)
	other_pointer, _ := artifact_pointer(fixture.artifact, other_array)
	other, _ := artifact_map(fixture.artifact, key, other_pointer)
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	bindings: [3]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:2], &count, &report)
	testing.expect_value(t, error, Error.Too_Small)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 0)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, bindings[0].name, "K")
	testing.expect_value(t, bindings[0].type, key)
	testing.expect_value(t, bindings[1].name, "N")
	testing.expect_value(t, bindings[1].count, u64(3))
	testing.expect_value(t, bindings[2].name, "T")
	testing.expect_value(t, bindings[2].type, element)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, other, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, bindings[1].count, u64(3))
	}
}

// Reference: m3generics_syntax_specialized_slice and m3generics_syntax_plain_distinct_slice.
@(test)
retained_generic_private_specialization_preserves_identity :: proc(t: ^testing.T) {
	text := "$T/[]$E []$F"
	tokens := [?]syntax.Token{
		{kind = .Dollar, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}}, {kind = .Divide, span = {1, 2, 3}},
		{kind = .Open_Bracket, span = {1, 3, 4}}, {kind = .Close_Bracket, span = {1, 4, 5}}, {kind = .Dollar, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .Open_Bracket, span = {1, 8, 9}}, {kind = .Close_Bracket, span = {1, 9, 10}},
		{kind = .Dollar, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}}, {kind = .EOF, span = {1, 12, 12}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 12}, {0, 12}}, {.Polymorphic_Type, 1, {1, 0, 7}, {0, 7}},
		{.Operator, 2, {1, 0, 1}, {0, 1}}, {.Name, 2, {1, 1, 2}, {1, 2}}, {.Operator, 2, {1, 2, 3}, {2, 3}},
		{.Slice_Type, 2, {1, 3, 7}, {3, 7}}, {.Type_Parameters, 6, {1, 3, 5}, {3, 5}},
		{.Polymorphic_Type, 6, {1, 5, 7}, {5, 7}}, {.Operator, 8, {1, 5, 6}, {5, 6}}, {.Name, 8, {1, 6, 7}, {6, 7}},
		{.Slice_Type, 1, {1, 8, 12}, {7, 11}}, {.Type_Parameters, 11, {1, 8, 10}, {7, 9}},
		{.Polymorphic_Type, 11, {1, 10, 12}, {9, 11}}, {.Operator, 13, {1, 10, 11}, {9, 10}}, {.Name, 13, {1, 11, 12}, {10, 11}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
	element, _ := artifact_integer(fixture.artifact, true, 32)
	slice, _ := artifact_slice(fixture.artifact, element)
	named, _ := artifact_distinct(fixture.artifact, slice)
	other_element, _ := artifact_integer(fixture.artifact, true, 64)
	other_slice, _ := artifact_slice(fixture.artifact, other_element)
	other_named, _ := artifact_distinct(fixture.artifact, other_slice)
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	bindings: [3]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, named, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, bindings[0].name, "E")
	testing.expect_value(t, bindings[0].type, element)
	testing.expect_value(t, bindings[1].name, "T")
	testing.expect_value(t, bindings[1].type, named)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, other_named, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 2)
	second := syntax.Node_ID(11 + index)
	matched, error = retained_deduce_polymorphic_syntax(input, second, named, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 2)
	matched, error = retained_deduce_polymorphic_syntax(input, second, slice, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, bindings[2].name, "F")
	testing.expect_value(t, bindings[2].type, element)
	}
}

// Reference: m3_type_specialized_slice_binding.
@(test)
retained_type_resolves_bound_specialized_slice :: proc(t: ^testing.T) {
	text := "$T/[]$E"
	tokens := [?]syntax.Token{
		{kind = .Dollar, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
		{kind = .Divide, span = {1, 2, 3}}, {kind = .Open_Bracket, span = {1, 3, 4}},
		{kind = .Close_Bracket, span = {1, 4, 5}}, {kind = .Dollar, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .EOF, span = {1, 7, 7}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 7}, {0, 8}}, {.Polymorphic_Type, 1, {1, 0, 7}, {0, 7}},
		{.Operator, 2, {1, 0, 1}, {0, 1}}, {.Name, 2, {1, 1, 2}, {1, 2}},
		{.Operator, 2, {1, 2, 3}, {2, 3}}, {.Slice_Type, 2, {1, 3, 7}, {3, 7}},
		{.Type_Parameters, 6, {1, 3, 5}, {3, 5}}, {.Polymorphic_Type, 6, {1, 5, 7}, {5, 7}},
		{.Operator, 8, {1, 5, 6}, {5, 6}}, {.Name, 8, {1, 6, 7}, {6, 7}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	integer, _ := retained_typed_basic(fixture.artifact, .Int)
	other, _ := retained_typed_basic(fixture.artifact, .F32)
	slice, _ := artifact_slice(fixture.artifact, integer)
	named, _ := artifact_distinct(fixture.artifact, slice)
	for element, index in ([2]Type_ID{integer, other}) {
		input := retained_generic_syntax_test_input(fixture)
		scope, _ := artifact_scope(fixture.artifact, input.scope, .Block)
		t_value := Retained_Operand{mode = .Type, type = named}
		e_value := Retained_Operand{mode = .Type, type = element}
		testing.expect_value(t, retained_generic_bind(fixture.checker, scope, "T", t_value, {1, 1, 2}), Error.None)
		testing.expect_value(t, retained_generic_bind(fixture.checker, scope, "E", e_value, {1, 6, 7}), Error.None)
		bindings := [?]Retained_Polymorphic_Binding{{"T", t_value}, {"E", e_value}}
		input.scope, input.node, input.polymorphic_bindings = scope, 2, bindings[:]
		report: Uncovered_Report
		resolved, error := retained_resolve_type(input, &report)
		if index == 0 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, resolved, named)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
	}
}

@(private="package")
retained_generic_syntax_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if len(output) == 0 {return {}, true, .Too_Small}
	output[0] = 3
	return {kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

// Reference: m3generics_proc_where_count and m3generics_proc_where_count_false.
@(test)
retained_generic_private_where_evaluates_bindings :: proc(t: ^testing.T) {
	text := "$N $T where N < 3"
	tokens := [?]syntax.Token{
		{kind = .Dollar, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}}, {kind = .Dollar, span = {1, 3, 4}}, {kind = .Identifier, span = {1, 4, 5}},
		{kind = .Kw_Where, span = {1, 6, 11}}, {kind = .Identifier, span = {1, 12, 13}}, {kind = .Less, span = {1, 14, 15}}, {kind = .Integer, span = {1, 16, 17}}, {kind = .EOF, span = {1, 17, 17}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 17}, {0, 9}}, {.Where_Clause, 1, {1, 6, 17}, {4, 8}},
		{.Operator, 2, {1, 6, 11}, {4, 5}}, {.Expression_List, 2, {1, 12, 17}, {5, 8}},
		{.Binary_Expression, 4, {1, 12, 17}, {5, 8}}, {.Identifier_Expression, 5, {1, 12, 13}, {5, 6}},
		{.Operator, 5, {1, 14, 15}, {6, 7}}, {.Literal_Expression, 5, {1, 16, 17}, {7, 8}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	integer, _ := retained_typed_basic(fixture.artifact, .I32)
	bindings := [?]Retained_Polymorphic_Syntax_Binding{
		{"N", {1, 1, 2}, .Count, 0, 2, {}}, {"T", {1, 4, 5}, .Type, integer, 0, {}},
	}
	messages: [2]diagnostic.Message
	notes: [32]string
	storage: [1024]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := retained_generic_syntax_test_input(fixture)
	input.diagnostics = &sink
	input.number_reader = {decode = retained_generic_syntax_test_number}
	checker_data := (^Retained_Checker_Data)(input.checker)
	checker_data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, context.allocator)
	checker_data.program_obligations_enabled = true
	report: Uncovered_Report
	caller := source.Span{1, 0, 1}
	valid, error := retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, valid)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, len(checker_data.program_obligations), 0)
	bindings[0].count = 3
	valid, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, valid, false)
	if testing.expect_value(t, len(checker_data.program_obligations), 1) {
		testing.expect_value(t, checker_data.program_obligations[0].kind, "Generic_Where_False")
		testing.expect_value(t, checker_data.program_obligations[0].span, source.Span{1, 12, 17})
	}
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'where' clause evaluated to false:\n\tN < 3")
		testing.expect_value(t, messages[0].primary, source.Span{1, 12, 17})
		if testing.expect_value(t, len(messages[0].notes), 5) {
			testing.expect_value(t, messages[0].notes[2], "\t\tN :: 3;")
			testing.expect_value(t, messages[0].notes[3], "\t\tT :: i32;")
			testing.expect_value(t, messages[0].notes[4], "input.odin(1:1) at caller location")
		}
	}
	bindings[0].count = 4
	before_notes, before_text := sink.note_count, sink.text_count
	sink.notes = notes[:before_notes]
	_, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, {1, 3, 4}, &report)
	testing.expect_value(t, error, Error.Exhausted)
	testing.expect_value(t, sink.note_count, before_notes)
	testing.expect_value(t, sink.text_count, before_text)
	testing.expect_value(t, len(messages[0].notes), 5)
	sink.notes = notes[:]
	valid, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, {1, 3, 4}, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !valid)
	if testing.expect_value(t, sink.message_count, 1) && testing.expect_value(t, len(messages[0].notes), 11) {
		testing.expect_value(t, messages[0].notes[5], "\tN < 3")
		testing.expect_value(t, messages[0].notes[8], "\t\tN :: 4;")
		testing.expect_value(t, messages[0].notes[9], "\t\tT :: i32;")
		testing.expect_value(t, messages[0].notes[10], "input.odin(1:4) at caller location")
	}
	input.diagnostics = nil
	_, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	short_messages: [1]diagnostic.Message
	short_notes: [8]string
	short_storage: [1]u8
	short_sink := Retained_Diagnostic_Sink{messages = short_messages[:], notes = short_notes[:], text = short_storage[:]}
	input.diagnostics = &short_sink
	_, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.Exhausted)
	testing.expect_value(t, short_sink.message_count, 0)
	testing.expect_value(t, short_sink.text_count, 0)
	exact_two, _ := retained_store_exact((^Retained_Checker_Data)(fixture.checker), 0, exact_test_int("2"))
	exact_three, _ := retained_store_exact((^Retained_Checker_Data)(fixture.checker), 0, exact_test_int("3"))
	bindings[0] = {name = "N", span = {1, 1, 2}, kind = .Value, value = {mode = .Constant, type = integer, exact = exact_two}}
	sink = {messages = messages[:], notes = notes[:], text = storage[:]}
	input.diagnostics = &sink
	report = {}
	valid, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, valid)
	bindings[0].value.exact = exact_three
	valid, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !valid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].notes[2], "\t\tN : i32 : 3;")
		testing.expect_value(t, messages[0].notes[3], "\t\tT :: i32;")
	}
	bindings[0].value.mode = .Value
	_, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, caller, &report)
	testing.expect_value(t, error, Error.Invalid_Value)
}
