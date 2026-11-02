package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
Outline_Fixture :: struct {
	snapshot: source.Snapshot,
	tokens: [1024]Input_Token,
	nodes: [2048]syntax.Node,
	messages: [1024]diagnostic.Message,
	input: Input_Result,
	result: Outline_Result,
}

@(private="package", require_results)
make_outline :: proc(t: ^testing.T, text: string, fixture: ^Outline_Fixture, upstream_has_errors := false) -> bool {
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return false
	}
	fixture.snapshot = snapshot
	raw: [1024]lexer.Token
	messages: [1024]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return false
	}
	input, input_error := normalize_input(snapshot, raw[:lexical.token_count], fixture.tokens[:], messages[:])
	if !testing.expect_value(t, input_error, Input_Error.None) {
		return false
	}
	fixture.input = input
	workspace: [1024]syntax.Token_Index
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measure_error := measure_outline(snapshot, fixture.tokens[:input.token_count], workspace[:], upstream_has_errors || input.has_errors)
	result, error := outline(snapshot, fixture.tokens[:input.token_count], workspace[:], upstream_has_errors || input.has_errors, fixture.nodes[:], fixture.messages[:])
	context.allocator = previous
	if !testing.expect_value(t, measure_error, Outline_Error.None) || !testing.expect_value(t, error, Outline_Error.None) {
		return false
	}
	fixture.result = result
	testing.expect_value(t, required, result)
	for message in fixture.messages[:result.diagnostic_count] {
		testing.expect(t, diagnostic.validate(message))
		testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
	}
	tree, tree_error := syntax.create_tree(snapshot, fixture.tokens[:input.token_count], fixture.nodes[:result.node_count], context.allocator)
	defer syntax.destroy_tree(&tree)
	return testing.expect_value(t, tree_error, syntax.Error.None)
}

@(private="package", require_results)
outline_text :: proc(fixture: ^Outline_Fixture, node: syntax.Node) -> string {
	view, _ := source.view(fixture.snapshot)
	return view.text[int(node.span.start):int(node.span.end)]
}

@(test)
invalid_file_statement_starters_report_the_reference_token_at_a_point :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	examples := [?]Example{
		{"package main\n:\n", "Syntax Error: Expected a statement, got ':'"},
		{"package main\n$\n", "Syntax Error: Expected a statement, got '$'"},
		{"package main\n/\n", "Syntax Error: Expected a statement, got '/'"},
		{"package main\n->\n", "Syntax Error: Expected a statement, got '->'"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			testing.expect_value(t, fixture.result.diagnostic_count, 1)
			if fixture.result.diagnostic_count == 1 {
				testing.expect_value(t, fixture.messages[0].message, example.message)
				testing.expect_value(t, fixture.messages[0].primary, source.Span{1, 13, 13})
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
file_outlines_preserve_imports_names_types_values_and_procedure_bodies :: proc(t: ^testing.T) {
	text := "#+vet !tabs\npackage main\nimport io \"core:fmt\"\nfirst, second :: 1, 2\ntyped: [2]int = {3, 4}\nzero: int\nmain :: proc()\n{\n if false { keep := \"}\" }\n}\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect_value(t, fixture.result.diagnostic_count, 0)
	root, root_error := source.view(fixture.snapshot)
	testing.expect_value(t, root_error, source.Error.None)
	testing.expect_value(t, fixture.nodes[0].span, source.Span{root.file, 0, u64(len(text))})
	expected := [?]string{"main", "io", "first", "second", "typed", "zero", "main"}
	names := 0
	declarations := 0
	for node in fixture.nodes[:fixture.result.node_count] {
		if node.kind == .Name {
			if testing.expect(t, names < len(expected)) {
				testing.expect_value(t, outline_text(&fixture, node), expected[names])
			}
			names += 1
		}
		if node.kind == .Value_Declaration {
			declarations += 1
		}
	}
	testing.expect_value(t, names, len(expected))
	testing.expect_value(t, declarations, 4)
	last := fixture.nodes[fixture.result.node_count - 1]
	testing.expect_value(t, last.kind, syntax.Kind.Value_Region)
	testing.expect_value(t, outline_text(&fixture, last), "proc()\n{\n if false { keep := \"}\" }\n}")
	testing.expect_value(t, fixture.nodes[1].kind, syntax.Kind.File_Tag)
}

@(test)
outlines_retain_attributes_conditionals_and_foreign_structure_without_liveness_filtering :: proc(t: ^testing.T) {
	text := "package main\n@(export)\nentry :: proc() {}\nwhen false { dead :: proc() { missing() } }\nforeign lib { external :: proc() --- }\n"
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, text, &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	regions, whens, conditions, blocks := 0, 0, 0, 0
	declarations := 0
	for node in fixture.nodes[:fixture.result.node_count] {
		if node.kind == .Region {
			regions += 1
			testing.expect(t, node.tokens.end > node.tokens.start)
		}
		if node.kind == .When_Statement {
			whens += 1
		}
		if node.kind == .Condition {
			conditions += 1
		}
		if node.kind == .Block_Statement {
			blocks += 1
		}
		if node.kind == .Value_Declaration {
			declarations += 1
		}
	}
	testing.expect_value(t, regions, 1)
	testing.expect_value(t, whens, 1)
	testing.expect_value(t, conditions, 1)
	testing.expect_value(t, blocks, 1)
	testing.expect_value(t, declarations, 2)
	view, _ := source.view(fixture.snapshot)
	testing.expect_value(t, view.text, text)
}

@(test)
outline_recovery_reports_errors_and_retains_later_declarations :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package _; import fmt; bad :: ; good :: 7; package again; orphan :: ([)]; final :: 9", &fixture) {
		return
	}
	testing.expect(t, fixture.result.has_errors)
	expected := [?]string{"PAR003", "PAR006", "PAR010", "PAR005", "PAR011", "PAR011"}
	testing.expect_value(t, fixture.result.diagnostic_count, len(expected))
	for message, i in fixture.messages[:fixture.result.diagnostic_count] {
		if i < len(expected) {
			testing.expect_value(t, message.code, expected[i])
		}
	}
	last := fixture.nodes[fixture.result.node_count - 1]
	testing.expect_value(t, outline_text(&fixture, last), "9")
}

@(test)
file_tags_after_package_clause_are_rejected :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"package main\n#+build windows\nmain :: proc() {}\n", "PAR141"},
		{"package main\nmain :: proc() {}\n#+build windows\n", "PAR141"},
		{"#+build windows\n#+build amd64\npackage main\nmain :: proc() {}\n", ""},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			if example.code == "" {
				testing.expect(t, !fixture.result.has_errors)
				testing.expect_value(t, fixture.result.diagnostic_count, 0)
			} else {
				testing.expect(t, fixture.result.has_errors)
				testing.expect_value(t, first_code(&fixture), example.code)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
missing_package_stops_before_file_items :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	examples := [?]Example{
		{"#+private\nx\npackage main\nbad :: )\n", "Syntax Error: Expected only comments or lines starting with '#+' before the package declaration"},
		{"x :: \"package\"\n", "Syntax Error: Expected a package declaration at the beginning of the file"},
		{"x :: 1 // package\n", "Syntax Error: Expected a package declaration at the beginning of the file"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture, true) {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, fixture.result.node_count, 1)
			testing.expect_value(t, fixture.result.diagnostic_count, 1)
			testing.expect_value(t, fixture.messages[0].code, "PAR002")
			testing.expect_value(t, fixture.messages[0].message, example.message)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
package_missing_separator_reports_previous_end_and_token_kind :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main extra\n", "Syntax Error: Expected ';', got identifier"},
		{"package main 42\n", "Syntax Error: Expected ';', got integer"},
		{"package main \"x\"\n", "Syntax Error: Expected ';', got string"},
	}
	for item in cases {
		fixture: Outline_Fixture
		if make_outline(t, item.text, &fixture) {
			testing.expect(t, fixture.result.has_errors)
			if testing.expect_value(t, fixture.result.diagnostic_count, 1) {
				testing.expect_value(t, fixture.messages[0].message, item.message)
				testing.expect_value(t, fixture.messages[0].primary.start, u64(12))
				testing.expect_value(t, fixture.messages[0].primary.end, u64(12))
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
package_import_and_declaration_errors_are_structured :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"", "PAR002"},
		{"main :: proc() {}", "PAR002"},
		{"package", "PAR003"},
		{"package 1", "PAR003"},
		{"package main extra", "PAR004"},
		{"package main; import", "PAR006"},
		{"package main; import alias 7", "PAR006"},
		{"package main; import \"core:fmt\" extra", "PAR007"},
		{"package main; using import \"core:fmt\"", "PAR008"},
		{"package main; missing:; good :: 1", "PAR009"},
		{"package main; missing: int =; good :: 1", "PAR010"},
		{"package main; a :: (1", "PAR012"},
		{"package main; a :: 1)", "PAR011"},
	}
	for example in examples {
		fixture: Outline_Fixture
		ok := make_outline(t, example.text, &fixture)
		if ok {
			testing.expect(t, fixture.result.has_errors)
			testing.expect_value(t, fixture.result.diagnostic_count, 1)
			testing.expect_value(t, fixture.messages[0].code, example.code)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
upstream_errors_cannot_be_lost_when_the_outline_is_structurally_valid :: proc(t: ^testing.T) {
	for text in ([?]string{"package main; a :: 0b2", "package main; a :: 1 \\ + 2", "package main; a :: §"}) {
		fixture: Outline_Fixture
		if make_outline(t, text, &fixture, true) {
			testing.expect(t, fixture.result.has_errors)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
outline_api_failures_leave_node_and_diagnostic_outputs_untouched :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main; bad :: ; good :: 2", &fixture) {
		return
	}
	tokens := fixture.tokens[:fixture.input.token_count]
	workspace: [1024]syntax.Token_Index
	sentinel := syntax.Node{kind = .Invalid, span = {77, 2, 3}}
	nodes: [1024]syntax.Node
	for &node in nodes {
		node = sentinel
	}
	messages := [?]diagnostic.Message{{code = "sentinel"}}
	required, too_few_nodes := outline(fixture.snapshot, tokens, workspace[:], false, nodes[:1], messages[:])
	_, too_few_messages := outline(fixture.snapshot, tokens, workspace[:], false, nodes[:], nil)
	_, too_little_workspace := outline(fixture.snapshot, tokens, workspace[:len(tokens) - 1], false, nodes[:], messages[:])
	_, invalid_source := outline(nil, tokens, workspace[:], false, nodes[:], messages[:])
	_, missing_eof := outline(fixture.snapshot, tokens[:len(tokens) - 1], workspace[:], false, nodes[:], messages[:])
	testing.expect_value(t, required, fixture.result)
	testing.expect_value(t, too_few_nodes, Outline_Error.Insufficient_Buffers)
	testing.expect_value(t, too_few_messages, Outline_Error.Insufficient_Buffers)
	testing.expect_value(t, too_little_workspace, Outline_Error.Insufficient_Workspace)
	testing.expect_value(t, invalid_source, Outline_Error.Invalid_Source)
	testing.expect_value(t, missing_eof, Outline_Error.Invalid_Stream)
	for node in nodes {
		testing.expect_value(t, node, sentinel)
	}
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
outlines_handle_deep_groups_without_using_the_call_stack :: proc(t: ^testing.T) {
	text: [815]u8
	prefix := "package main; value :: "
	count := copy(text[:], prefix)
	for _ in 0..<300 {text[count] = '('; count += 1}
	text[count] = '1'; count += 1
	for _ in 0..<300 {text[count] = ')'; count += 1}
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if make_outline(t, string(text[:count]), &fixture) {
		testing.expect(t, !fixture.result.has_errors)
		testing.expect_value(t, fixture.result.diagnostic_count, 0)
	}
}

@(test)
mixed_source_bytes_always_produce_a_valid_owned_outline :: proc(t: ^testing.T) {
	seed: u32 = 0x4a78610b
	for _ in 0..<128 {
		bytes: [192]u8
		prefix := copy(bytes[:], "package main; ")
		for &b in bytes[prefix:] {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = u8(seed)
		}
		fixture: Outline_Fixture
		_ = make_outline(t, string(bytes[:]), &fixture)
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
mixed_delimiters_and_declaration_separators_have_bounded_recovery :: proc(t: ^testing.T) {
	alphabet := "()[]{}:;=, a\n"
	seed: u32 = 0x392f1b52
	for _ in 0..<128 {
		bytes: [192]u8
		prefix := copy(bytes[:], "package main; ")
		for &b in bytes[prefix:] {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = alphabet[int(seed % u32(len(alphabet)))]
		}
		fixture: Outline_Fixture
		_ = make_outline(t, string(bytes[:]), &fixture)
		source.destroy_snapshot(&fixture.snapshot)
	}
}
