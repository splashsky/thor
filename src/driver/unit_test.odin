package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(private="package")
Unit_Fixture :: struct {
	snapshot:    source.Snapshot,
	raw:         [512]lexer.Token,
	tokens:      [512]parser.Input_Token,
	nodes:       [1024]syntax.Node,
	messages:    [256]diagnostic.Message,
	scratch:     [512]syntax.Token_Index,
	outlined:    parser.Outline_Result,
	upstream:    bool,
	outcomes:    [32]Unit_Outcome,
	outcome_cap: int,
	stack:       [64]Unit_Pending,
	stack_cap:   int,
	digits:      [256]u8,
	texts:       [256]u8,
	result:      Unit_Result,
}

@(private="package", require_results)
make_unit :: proc(t: ^testing.T, text: string, fixture: ^Unit_Fixture, outcome_cap := 32, stack_cap := 64, message_cap := 256, parsed: Parsed_Unit = nil, text_cap := 256) -> bool {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {
		return false
	}
	fixture.snapshot = snapshot
	fixture.outcome_cap = outcome_cap
	fixture.stack_cap = stack_cap
	lexical, lexical_error := lexer.scan(snapshot, fixture.raw[:], fixture.messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return false
	}
	input, input_error := parser.normalize_input(snapshot, fixture.raw[:lexical.token_count], fixture.tokens[:], fixture.messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {
		return false
	}
	outlined, outline_error := parser.outline(snapshot, fixture.tokens[:input.token_count], fixture.scratch[:], lexical.has_errors || input.has_errors, fixture.nodes[:], fixture.messages[:])
	if !testing.expect_value(t, outline_error, parser.Outline_Error.None) {
		return false
	}
	fixture.outlined = outlined
	fixture.upstream = lexical.has_errors || input.has_errors
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {
		return false
	}
	defer parser.destroy_expression_workspace(&workspace)
	fixture.result = discharge_unit(snapshot, fixture.tokens[:input.token_count], fixture.raw[:lexical.token_count], fixture.nodes[:outlined.node_count], outlined, fixture.upstream, workspace, fixture.nodes[:], fixture.messages[:message_cap], fixture.outcomes[:outcome_cap], fixture.stack[:stack_cap], fixture.digits[:], fixture.texts[:text_cap], parsed)
	return true
}

@(test)
literal_text_scratch_is_reused_between_values :: proc(t: ^testing.T) {
	text :: "package p\na :: ```\n```\nb :: ```\n```\nc :: ```\n```\n"
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, text, &fixture, text_cap = len(text)) {return}
	testing.expect(t, fixture.result.complete)
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, fixture.result.literals_decoded, 3)
}

@(private="package", require_results)
unit_entry_count :: proc(fixture: ^Unit_Fixture, entry: Unit_Entry) -> int {
	found := 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry == entry {
			found += 1
		}
	}
	return found
}

@(test)
clean_unit_with_literals_discharges_fully :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\npi :: 3.14\nname :: \"hi\"\nmain :: proc() {\nx := 0x7\n}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect(t, fixture.result.complete)
	testing.expect(t, fixture.result.api_ok)
	testing.expect_value(t, fixture.result.regions_opaque, 0)
	testing.expect_value(t, fixture.result.literals_decoded, 3)
	testing.expect_value(t, fixture.result.literal_errors, 0)
	testing.expect(t, unit_entry_count(&fixture, .Expression) >= 3)
	testing.expect_value(t, unit_entry_count(&fixture, .Body), 1)
	testing.expect_value(t, fixture.result.regions_discharged, fixture.result.regions_found)
}

@(test)
file_initializer_lists_keep_expression_boundaries :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\na, b :: proc() where true, true {}, 2\n", &fixture) {return}
	testing.expect(t, fixture.result.api_ok && fixture.result.complete && !fixture.result.has_errors)
	testing.expect_value(t, unit_entry_count(&fixture, .Value_List), 1)
	testing.expect_value(t, unit_entry_count(&fixture, .Body), 1)
}

@(test)
recovered_unit_with_source_errors_fails_the_gate :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nbad :: ;\ngood :: 1\n", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect(t, fixture.result.complete)
}

@(test)
opaque_statements_keep_the_gate_closed :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nif ready {}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.complete)
	testing.expect_value(t, fixture.result.regions_opaque, 1)
	testing.expect_value(t, fixture.result.regions_discharged, 0)
	testing.expect(t, fixture.result.has_errors)
}

@(test)
when_foreign_and_attribute_regions_discharge_together :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nforeign import libc \"system:c\"\n@(tag = 0x7)\ntagged :: 1\nwhen 1 == 1 {\npicked :: 2\n} else {\npicked :: 3\n}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect(t, fixture.result.complete)
	testing.expect_value(t, fixture.result.regions_opaque, 0)
	testing.expect_value(t, unit_entry_count(&fixture, .Foreign), 1)
	testing.expect(t, unit_entry_count(&fixture, .Expression) >= 5)
	testing.expect_value(t, fixture.result.regions_discharged, fixture.result.regions_found)
}

@(test)
literal_value_errors_fail_the_gate :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\ns :: 0b2\n", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect_value(t, fixture.result.literal_errors, 1)
	testing.expect_value(t, fixture.result.diagnostics, 0)
	testing.expect_value(t, fixture.result.literal_findings, 0)
}

@(test)
literal_text_findings_are_published :: proc(t: ^testing.T) {
	Example :: struct {text, code, message: string, offset: u64}
	examples := [?]Example{
		{"package p\nx :: \"\\U00110000\"\n", "LIT003", "Syntax Error: Invalid string literal", 15},
		{"package p\nx :: '\\777'\n", "LIT003", "Syntax Error: Invalid rune literal", 15},
		{"package p\nx :: \"\"\"\\U00110000\"\"\"\n", "LIT003", "Syntax Error: Invalid escape sequence in string literal", 15},
		{"package p\nx :: \"\"\"abc\n\"\"\"\n", "LIT004", "Syntax Error: A multi-line string literal must begin on the line after the opening delimiter", 18},
		{"package p\nx :: \"\"\"\n  abc\"\"\"\n", "LIT005", "Syntax Error: The closing delimiter of a multi-line string literal must be on its own line", 21},
		{"package p\nx :: \"\"\"\n  x\n y\n  \"\"\"\n", "LIT006", "Syntax Error: This line is indented less than the closing delimiter of the multi-line string literal", 24},
	}
	for example in examples {
		fixture: Unit_Fixture
		if !make_unit(t, example.text, &fixture) {
			source.destroy_snapshot(&fixture.snapshot)
			return
		}
		testing.expect(t, fixture.result.has_errors)
		testing.expect_value(t, fixture.result.literal_errors, 1)
		testing.expect_value(t, fixture.result.literal_findings, 1)
		testing.expect_value(t, fixture.result.diagnostics, 1)
		testing.expect_value(t, fixture.messages[0].code, example.code)
		testing.expect_value(t, fixture.messages[0].message, example.message)
		testing.expect_value(t, fixture.messages[0].primary, source.Span{1, example.offset, example.offset})
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
literal_findings_share_the_message_capacity :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package p\nx :: \"\"\"\n  x\n y\n  \"\"\"\n", &fixture, message_cap = 0) {return}
	testing.expect(t, fixture.result.capacity_exceeded)
	testing.expect(t, !fixture.result.complete)
}

@(test)
import_paths_are_not_grammar_obligations :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nimport \"core:fmt\"\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, fixture.result.regions_skipped, 1)
	testing.expect_value(t, fixture.result.regions_opaque, 0)
	testing.expect(t, fixture.result.complete)
}

@(test)
exhausted_caller_buffers_leave_the_gate_open :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\npi :: 3.14\nname :: \"hi\"\n", &fixture, 1, 64) {
		return
	}
	testing.expect(t, fixture.result.capacity_exceeded)
	testing.expect(t, !fixture.result.complete)
}
