package parser

import "../source"
import "../syntax"
import "core:testing"

@(private="package", require_results)
count_kind :: proc(fixture: ^Outline_Fixture, kind: syntax.Kind) -> int {
	found := 0
	for node in fixture.nodes[:fixture.result.node_count] {
		if node.kind == kind {
			found += 1
		}
	}
	return found
}

@(private="package", require_results)
first_code :: proc(fixture: ^Outline_Fixture) -> string {
	if fixture.result.diagnostic_count == 0 {
		return ""
	}
	return fixture.messages[0].code
}

@(test)
file_when_structures_chains_with_conditions_and_declarations :: proc(t: ^testing.T) {
	text := "package main\nwhen true {\nfirst :: 1\n} else when false {\nsecond :: 2\n} else {\nthird :: 3\n}\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, fixture.result.diagnostic_count, 0)
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 2)
	testing.expect_value(t, count_kind(&fixture, .Condition), 2)
	testing.expect_value(t, count_kind(&fixture, .Value_Region), 5)
	testing.expect_value(t, count_kind(&fixture, .Block_Statement), 3)
	testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 3)
	testing.expect_value(t, count_kind(&fixture, .Region), 0)
}

@(test)
file_when_keeps_composite_literal_conditions_intact :: proc(t: ^testing.T) {
	text := "package main\nwhen Pair{1, 2} == p {\nhit :: 1\n} else {\nmiss :: 2\n}\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 1)
	conditions := 0
	for i in 0..<fixture.result.node_count {
		if fixture.nodes[i].kind != .Condition {
			continue
		}
		conditions += 1
		testing.expect(t, i + 1 < fixture.result.node_count)
		value := fixture.nodes[i + 1]
		testing.expect_value(t, value.kind, syntax.Kind.Value_Region)
		testing.expect_value(t, outline_text(&fixture, value), "Pair{1, 2} == p")
	}
	testing.expect_value(t, conditions, 1)
}

@(test)
file_when_supports_do_bodies_and_newline_placement :: proc(t: ^testing.T) {
	text := "package main\nwhen true do only :: 1\nwhen false\n{\nother :: 2\n} else do fallback :: 3\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 2)
	testing.expect_value(t, count_kind(&fixture, .Do_Body), 2)
	testing.expect_value(t, count_kind(&fixture, .Block_Statement), 1)
	testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 3)
}

@(test)
file_when_requires_do_bodies_on_the_branch_line :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main; when false { hit :: 1 } else\ndo miss :: 2", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect_value(t, first_code(&fixture), "PAR059")
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 1)
	testing.expect_value(t, count_kind(&fixture, .Do_Body), 1)
}

@(test)
file_when_composes_attributes_foreign_and_nested_selections :: proc(t: ^testing.T) {
	text := "package main\nwhen true {\n@(cold)\nmarked :: 1\nforeign lib {\nexternal :: proc() ---\n}\nwhen false {\ninner :: 2\n}\n}\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 2)
	testing.expect_value(t, count_kind(&fixture, .Attributed_Declaration), 1)
	testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 2)
	testing.expect_value(t, count_kind(&fixture, .Region), 1)
}

@(test)
file_when_reports_imports_and_statements_at_file_scope :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"package main; when true { import \"core:fmt\" }", "PAR137"},
		{"package main; when true { if ready {} }", "PAR117"},
		{"package main; when true { for { break } }", "PAR117"},
		{"package main; when true { return }", "PAR117"},
		{"package main; when true { defer effect() }", "PAR117"},
		{"package main; when true { using helper }", "PAR117"},
		{"package main; if ready {}", "PAR117"},
		{"package main; for { break }", "PAR117"},
		{"package main; { effect() }", "PAR117"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, first_code(&fixture), example.code)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_item_rejects_misplaced_known_directives :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"package main; #force_inline foreign import foo \"foo\"", "PAR146"},
		{"package main; #force_inline when true { hit :: 1 }", "PAR146"},
		{"package main; #force_inline import \"core:fmt\"", "PAR146"},
		{"package main; #force_inline\nx :: 1", "PAR146"},
		{"package main; when true { #force_inline x :: proc() {} }", "PAR146"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, first_code(&fixture), example.code)
			testing.expect_value(t, count_kind(&fixture, .Region), 1)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
	// The finding points at the directive name, matching the
	// reference offset.
	named: Outline_Fixture
	defer source.destroy_snapshot(&named.snapshot)
	if !make_outline(t, "package main; #force_inline foreign import foo \"foo\"", &named) {
		return
	}
	testing.expect_value(t, first_code(&named), "PAR146")
	testing.expect_value(t, named.messages[0].primary.start, u64(15))
	testing.expect_value(t, named.messages[0].primary.end, u64(27))
	// Assert statements and unknown directives keep their paths.
	legacy := [?]string{
		"package main; #assert(true)",
		"package main; #frobnicate foreign import foo \"foo\"",
	}
	for text in legacy {
		fixture: Outline_Fixture
		if make_outline(t, text, &fixture) {
			testing.expect_value(t, first_code(&fixture), "")
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_when_import_finding_points_at_path :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main; when true { import \"core:fmt\" }", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect_value(t, first_code(&fixture), "PAR137")
	// `import ` is 7 bytes after the branch brace space: the path
	// quote sits at offset 33.
	testing.expect_value(t, fixture.messages[0].primary.start, u64(33))
}

@(test)
file_when_reports_missing_conditions_and_bodies :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"package main; when { hit :: 1 }", "PAR138"},
		{"package main; when true", "PAR139"},
		{"package main; when true else { hit :: 1 }", "PAR139"},
		{"package main; when true { hit :: 1 } else", "PAR139"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, first_code(&fixture), example.code)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_when_recovers_unbalanced_selections_without_inventing_syntax :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"package main; when true { hit :: 1", "PAR012"},
		{"package main; when (ready { hit :: 1 }", "PAR012"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, first_code(&fixture), example.code)
			testing.expect_value(t, count_kind(&fixture, .When_Statement), 0)
			testing.expect(t, count_kind(&fixture, .Region) > 0)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_when_keeps_structure_and_reports_stray_delimiters :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main; when ready ) { hit :: 1 }", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect_value(t, first_code(&fixture), "PAR011")
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 1)
	testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 1)
}

@(test)
file_tags_inside_branches_are_rejected :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nwhen true {\n#+build windows\nhit :: 1\n}\n", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	testing.expect_value(t, first_code(&fixture), "PAR141")
	testing.expect_value(t, count_kind(&fixture, .When_Statement), 1)
	testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 1)
}

@(test)
outline_file_placement_reports_reference_nouns_at_points :: proc(t: ^testing.T) {
	Example :: struct {text, message: string, point: u64}
	examples := [?]Example{
		{"package main; if ready {}", "Syntax Error: You cannot use an if statement in the file scope", 14},
		{"package main; for { break }", "Syntax Error: You cannot use a for statement in the file scope", 14},
		{"package main; switch x {}", "Syntax Error: You cannot use a switch statement in the file scope", 14},
		{"package main; defer effect()", "Syntax Error: You cannot use a defer statement in the file scope", 14},
		{"package main; { effect() }", "Syntax Error: You cannot use a block statement in the file scope", 14},
		{"package main; return", "Syntax Error: You cannot use a return statement in the file scope", 14},
		{"package main; x=1", "Syntax Error: You cannot use a simple statement in the file scope", 15},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect_value(t, fixture.result.diagnostic_count, 1)
			if fixture.result.diagnostic_count == 1 {
				testing.expect_value(t, fixture.messages[0].code, "PAR117")
				testing.expect_value(t, fixture.messages[0].message, example.message)
				testing.expect_value(t, fixture.messages[0].primary.start, example.point)
				testing.expect_value(t, fixture.messages[0].primary.end, example.point)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_when_handles_deep_nesting_without_growing_the_call_stack :: proc(t: ^testing.T) {
	text: [4096]u8
	count := copy(text[:], "package main\n")
	for _ in 0..<100 {
		count += copy(text[count:], "when true { ")
	}
	count += copy(text[count:], "deep :: 1; ")
	for _ in 0..<100 {
		text[count] = '}'
		count += 1
	}
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if make_outline(t, string(text[:count]), &fixture) {
		testing.expect(t, !fixture.result.has_errors)
		testing.expect_value(t, count_kind(&fixture, .When_Statement), 100)
		testing.expect_value(t, count_kind(&fixture, .Value_Declaration), 1)
	}
}
