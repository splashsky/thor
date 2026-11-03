package driver

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
package_merges_escape_and_terminator_at_same_reference_position :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "\"\\z", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	graph := graph_create(graph_test_fs(), context.allocator)
	defer graph_free(&graph)
	graph_add_finding(&graph, {code = "LEX007", severity = .Error, primary = {1, 2, 2}, message = "escape"}, snapshot)
	graph_add_finding(&graph, {code = "LEX008", severity = .Error, primary = {1, 3, 3}, message = "unterminated"}, snapshot)
	testing.expect(t, package_sort_findings(&graph))
	if testing.expect_value(t, graph.finding_count, 1) {
		testing.expect_value(t, graph.findings[0].message.message, "escape")
	}

	@(test)
	source_finding_sort_preserves_equal_position_order :: proc(t: ^testing.T) {
		messages := [?]diagnostic.Message{
			{code = "late", primary = {1, 8, 8}},
			{code = "first", primary = {1, 2, 2}},
			{code = "second", primary = {1, 2, 2}},
			{code = "middle", primary = {1, 5, 5}},
		}
		testing.expect(t, sort_source_findings(messages[:], "012345678", context.allocator))
		testing.expect_value(t, messages[0].code, "first")
		testing.expect_value(t, messages[1].code, "second")
		testing.expect_value(t, messages[2].code, "middle")
		testing.expect_value(t, messages[3].code, "late")
	}
}

@(test)
source_finding_sort_uses_tokenizer_offset :: proc(t: ^testing.T) {
	messages := [?]diagnostic.Message{
		{code = "LEX005", primary = {1, 5, 5}},
		{code = "PAR147", primary = {1, 5, 5}},
	}
	testing.expect(t, sort_source_findings(messages[:], "0h1_2g", context.allocator))
	testing.expect_value(t, messages[0].code, "PAR147")
	testing.expect_value(t, messages[1].code, "LEX005")
}
