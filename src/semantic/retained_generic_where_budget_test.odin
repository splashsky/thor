package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"
import "core:testing"

// Reference: m3generics_proc_where_repeated_budget and its wrapped form.
@(test)
retained_generic_repeated_false_where_consumes_budget :: proc(t: ^testing.T) {
	text := "false f g"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 5}}, {kind = .Identifier, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 9}, {0, 4}}, {.Identifier_Expression, 1, {1, 0, 5}, {0, 1}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		for variant in 0..<4 {
			limit := 1 + variant / 2
			grow := variant % 2 == 1
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
			defer mem.dynamic_arena_destroy(&arena)
			messages: [1]diagnostic.Message
			notes: [16]string
			storage: [512]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:], error_limit = limit}
			if grow {
				sink.notes, sink.text = notes[:3], storage[:32]
				sink.growth_allocator = mem.dynamic_arena_allocator(&arena)
			}
			input := retained_generic_syntax_test_input(fixture)
			input.node, input.diagnostics = 2, &sink
			report: Uncovered_Report
			first := source.Span{1, 6 + u64(index * 2), 7 + u64(index * 2)}
			second := source.Span{1, 8 + u64(index * 2), 9 + u64(index * 2)}
			testing.expect_value(t, retained_generic_proc_where_false(input, 2, nil, fixture.snapshot, first, &report), Error.None)
			before_notes, before_text := sink.note_count, sink.text_count
			error := retained_generic_proc_where_false(input, 2, nil, fixture.snapshot, second, &report)
			if limit == 1 {
				testing.expect_value(t, error, Error.Diagnostic_Limit)
				testing.expect(t, sink.budget_stopped)
				testing.expect_value(t, sink.note_count, before_notes)
				testing.expect_value(t, sink.text_count, before_text)
				testing.expect_value(t, len(messages[0].notes), 3)
			} else {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, len(messages[0].notes), 7)
			}
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, sink.error_count, 2)
		}
	}
}
