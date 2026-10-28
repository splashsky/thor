package parser

import "core:testing"

@(test)
do_body_diagnostics_follow_unwrapped_statement :: proc(t: ^testing.T) {
	cases := [?]struct {text, code, message: string, start, end: u64}{
		{"{if true do #bounds_check {}}", "PAR060", "Syntax Error: Expected a normal statement rather than a block statement", 26, 28},
		{"{for true do ;}", "PAR060", "Syntax Error: Expected a non-empty statement", 13, 14},
		{"{if true do\nf()}", "PAR059", "Syntax Error: The body of a 'do' must be on the same line as the if statement", 12, 13},
		{"{if true do {\nf()\n}}", "PAR060", "Syntax Error: Expected a normal statement rather than a block statement", 12, 12},
	}
	for example in cases {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			if f.result.diagnostic_count == 1 {
				testing.expect_value(t, f.messages[0].code, example.code)
				testing.expect_value(t, f.messages[0].message, example.message)
				testing.expect_value(t, f.messages[0].primary.start, example.start)
				testing.expect_value(t, f.messages[0].primary.end, example.end)
			}
		}
		destroy_expression_fixture(&f)
	}
}
