package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_value_array_count and m3generics_value_array_mismatch.
@(test)
retained_generic_value_parameter_matches_array_count :: proc(t: ^testing.T) {
	text := "[N]$T"
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
		{kind = .Close_Bracket, span = {1, 2, 3}}, {kind = .Dollar, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 5}, {0, 6}}, {.Array_Type, 1, {1, 0, 5}, {0, 5}},
		{.Type_Parameters, 2, {1, 0, 3}, {0, 3}}, {.Identifier_Expression, 3, {1, 1, 2}, {1, 2}},
		{.Polymorphic_Type, 2, {1, 3, 5}, {3, 5}}, {.Operator, 5, {1, 3, 4}, {3, 4}},
		{.Name, 5, {1, 4, 5}, {4, 5}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	integer, _ := retained_typed_basic(fixture.artifact, .Int)
	element, _ := retained_typed_basic(fixture.artifact, .I32)
	actual, _ := artifact_array(fixture.artifact, element, 3)
	wrong, _ := artifact_array(fixture.artifact, element, 4)
	exact, exact_error := retained_store_exact((^Retained_Checker_Data)(fixture.checker), 0, exact_test_int("3"))
	if !testing.expect_value(t, exact_error, Error.None) {return}
	bindings: [2]Retained_Polymorphic_Syntax_Binding
	bindings[0] = {name = "N", span = {1, 1, 2}, kind = .Value, value = {mode = .Constant, type = integer, exact = exact}}
	count := 1
	input := retained_generic_syntax_test_input(fixture)
	report: Uncovered_Report
	matched, error := retained_deduce_polymorphic_syntax(input, 2, wrong, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !matched)
	testing.expect_value(t, count, 1)
	matched, error = retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, bindings[1].type, element)
}
