package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_value_bool_binding and its wrapped form.
@(test)
retained_generic_boolean_value_argument_is_constant :: proc(t: ^testing.T) {
	text := "true"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 4}}, {kind = .EOF, span = {1, 4, 4}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 4}, {0, 2}}, {.Identifier_Expression, 1, {1, 0, 4}, {0, 1}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		input := retained_generic_syntax_test_input(fixture)
		input.node = 2
		value, error := retained_generic_value_argument(input, 2, boolean)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.type, boolean)
		data := (^Retained_Checker_Data)(fixture.checker)
		if testing.expect(t, value.exact > 0 && u64(value.exact) <= u64(len(data.values))) {
			testing.expect_value(t, data.values[int(value.exact) - 1].value.kind, Exact_Kind.Bool)
			testing.expect(t, data.values[int(value.exact) - 1].value.boolean)
		}
	}
}
