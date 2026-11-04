package driver

import "../syntax"
import "../diagnostic"
import "../lexer"
import "../source"
import "core:mem"
import "core:testing"

@(test)
whole_file_budget_uses_emission_order :: proc(t: ^testing.T) {
	budget := diagnostic.Budget{limit = 2}
	text := "package main\na :: .defer\nx :: \"\\z\"\nb :: .defer\n"
	bundle := check_text("input", text, context.allocator, Build_Config{"windows", "amd64"}, budget = &budget)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, budget.stopped && budget.errors == 2)
	if testing.expect_value(t, bundle.finding_count, 2) {
		testing.expect_value(t, bundle.messages[0].code, "PAR147")
		testing.expect_value(t, bundle.messages[1].code, "LEX007")
	}
}

@(test)
whole_file_budget_is_restored_on_buffer_retry :: proc(t: ^testing.T) {
	header, line := "package main\n", "bad :: .defer\n"
	text := make([]u8, len(header) + 100 * len(line), context.allocator)
	defer delete(text, context.allocator)
	copy(text, header)
	for i in 0..<100 {copy(text[len(header) + i * len(line):], line)}
	budget := diagnostic.Budget{limit = 80}
	bundle := check_text("input", string(text), context.allocator, Build_Config{"windows", "amd64"}, budget = &budget)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 80)
	testing.expect_value(t, budget.errors, 80)
	testing.expect(t, budget.stopped)
}

@(test)
whole_file_reports_many_findings_without_buffer_failure :: proc(t: ^testing.T) {
	header := "package main\n"
	line := "bad :: )\n"
	text := make([]u8, len(header) + 2200 * len(line), context.allocator)
	defer delete(text, context.allocator)
	copy(text, header)
	for i in 0..<2200 {copy(text[len(header) + i * len(line):], line)}
	bundle := check_text("pkg/main.odin", string(text), context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.has_errors && bundle.finding_count > 0)
}

@(test)
whole_file_grows_and_retains_keyword_notes :: proc(t: ^testing.T) {
	header := "package main\n"
	line := "bad :: .defer\n"
	text := make([]u8, len(header) + 130 * len(line), context.allocator)
	defer delete(text, context.allocator)
	copy(text, header)
	for i in 0..<130 {copy(text[len(header) + i * len(line):], line)}
	bundle := check_text("pkg/main.odin", string(text), context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	if !testing.expect_value(t, bundle.finding_count, 130) {return}
	for message in bundle.messages[:bundle.finding_count] {
		if testing.expect_value(t, len(message.notes), 1) {
			testing.expect_value(t, message.notes[0], "\tNote: 'defer' is a keyword")
		}
	}
}

@(test)
whole_file_validation_without_retaining_a_unit :: proc(t: ^testing.T) {
	text := "package main\nvalue :: 2\nmain :: proc() { _ = value }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	if !testing.expect(t, len(nodes) > 0) {return}
	digits, literals: [128]u8
	result := unit_file(bundle.snapshot, bundle.front_input[:bundle.front_input_count], bundle.front_raw[:bundle.front_raw_count], nodes, digits[:], literals[:], nil)
	testing.expect(t, result.api_ok && result.complete && !result.has_errors)
	testing.expect_value(t, result.literals_decoded, 1)
}

@(test)
whole_file_literal_capacity_and_owner_identity :: proc(t: ^testing.T) {
	bundle := check_text("pkg/main.odin", "package main\nvalue :: 1234\nmain :: proc() { _ = value }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	tokens := bundle.front_input[:bundle.front_input_count]
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	testing.expect(t, parsed_unit_matches(bundle.front_parsed, bundle.snapshot, tokens))
	copied := make([]syntax.Token, len(tokens), context.allocator)
	defer delete(copied, context.allocator)
	copy(copied, tokens)
	testing.expect(t, !parsed_unit_matches(bundle.front_parsed, bundle.snapshot, copied))
	text: [16]u8
	short := unit_file(bundle.snapshot, tokens, bundle.front_raw[:bundle.front_raw_count], nodes, nil, text[:], nil)
	testing.expect(t, short.capacity_exceeded && !short.complete)
	owner, ok := create_parsed_unit(mem.Allocator{})
	testing.expect(t, !ok && owner == nil)
	destroy_parsed_unit(&owner)
}

@(test)
whole_file_literal_failures_are_reported :: proc(t: ^testing.T) {
	bundle := check_text("pkg/main.odin", "package main\nx :: \"\\U00110000\"\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	testing.expect(t, bundle.has_errors && bundle.front_parsed == nil)
	if testing.expect_value(t, bundle.finding_count, 1) {
		testing.expect_value(t, bundle.messages[0].code, "LIT003")
		testing.expect_value(t, bundle.messages[0].message, "Syntax Error: Invalid string literal")
	}
}

@(test)
whole_file_invalid_imaginary_does_not_mask_decoder_failure :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "1e+i 9", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw := [?]lexer.Token{
		{kind = .Imaginary, span = {1, 0, 4}},
		{kind = .Integer, span = {2, 5, 6}},
	}
	tokens := [?]syntax.Token{
		{kind = .Imaginary, span = raw[0].span, origin = 0},
		{kind = .Integer, span = raw[1].span, origin = 1},
	}
	nodes := [?]syntax.Node{
		{kind = .Literal_Expression, tokens = {0, 1}},
		{kind = .Literal_Expression, tokens = {1, 2}},
	}
	digits, text: [16]u8
	result := unit_file(snapshot, tokens[:], raw[:], nodes[:], digits[:], text[:], nil, retain_invalid_imaginary = true)
	testing.expect(t, result.has_errors && result.complete)
	testing.expect_value(t, result.literals_decoded, 1)
	legacy := unit_file(snapshot, tokens[:], raw[:], nodes[:1], digits[:], text[:], nil)
	testing.expect(t, legacy.has_errors && legacy.complete)
	testing.expect_value(t, legacy.literals_decoded, 0)
}

@(test)
whole_file_asm_group_keeps_checking_obligation :: proc(t: ^testing.T) {
	text := "package main\nmain :: proc() { _ = asm { 1 } }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	testing.expect(t, !bundle.complete)
	testing.expect_value(t, bundle.tool_failure, "")
}

@(test)
whole_file_tree_checks_file_attribute_values :: proc(t: ^testing.T) {
	text := "package main\nwhen true { @(private = \"file\") x :: 3 }\nwhen false do @(private = \"file\") unused :: 4\n@(private = \"file\") @require_results f :: proc() -> int { return x }\nmain :: proc() { _ = f() }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	check_retained(&bundle, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.complete && !bundle.has_errors)
}

@(test)
whole_file_tree_checks_foreign_import :: proc(t: ^testing.T) {
	text := "package main\nforeign import c \"system:c\"\n@() foreign import lib {\"system:a\", \"system:b\",}\nmain :: proc() {}\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	checked := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"})
	defer check_free(&checked)
	testing.expect_value(t, checked.tool_failure, "")
	testing.expect(t, checked.complete && !checked.has_errors)
}

@(test)
whole_file_tree_supplies_foreign_body :: proc(t: ^testing.T) {
	text := "package main\nforeign import c \"system:c\"\nforeign c { value: int; f :: proc(x: int) -> int ---; when true { other: int } }\nmain :: proc() { _ = value; _ = f(1); _ = other }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	found_body := false
	for node in data.file_nodes {
		if node.kind != .Foreign_Body_Region {continue}
		part, found := parsed_unit_region(bundle.front_parsed, .Foreign_Body, node.tokens)
		if !testing.expect(t, found && &part.nodes[0] == &data.file_nodes[0]) {continue}
		testing.expect_value(t, part.nodes[int(part.root) - 1].kind, syntax.Kind.Foreign_Declaration_Block)
		found_body = true
	}
	testing.expect(t, found_body)
	checked := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"})
	defer check_free(&checked)
	testing.expect_value(t, checked.tool_failure, "")
	testing.expect(t, checked.complete && !checked.has_errors)
}

@(test)
whole_file_tree_supplies_expression_type_and_body_subtrees :: proc(t: ^testing.T) {
	text := "package main\nvalue: int = 2\nmain :: proc() { local := value; _ = local }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	expressions, types, bodies := 0, 0, 0
	for node in data.file_nodes {
		entry := Unit_Entry.None
		#partial switch node.kind {
		case .Value_Region: entry = .Expression
		case .Type_Region: entry = .Type
		case .Region: entry = .Body
		}

		if entry == .None {continue}
		part, found := parsed_unit_region(bundle.front_parsed, entry, node.tokens)
		if !testing.expect(t, found && len(part.nodes) == len(data.file_nodes)) {continue}
		testing.expect(t, &part.nodes[0] == &data.file_nodes[0])
		#partial switch entry {
		case .Expression: expressions += 1
		case .Type: types += 1
		case .Body:
			bodies += 1
			testing.expect_value(t, part.nodes[int(part.root) - 1].kind, syntax.Kind.Block_Statement)
		}

	}
	testing.expect_value(t, expressions, 2)
	testing.expect_value(t, types, 1)
	testing.expect_value(t, bodies, 1)
	check_retained(&bundle, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.complete && !bundle.has_errors)
}

@(test)
whole_file_tree_preserves_import_inspection :: proc(t: ^testing.T) {
	text := "package main\nimport f \"./sub\"\nmain :: proc() {}\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	testing.expect(t, len((^Parsed_Unit_Data)(bundle.front_parsed).file_nodes) > 0)
	if !testing.expect_value(t, len(bundle.imports), 1) {return}
	testing.expect_value(t, bundle.imports[0].alias, "f")
	testing.expect_value(t, bundle.imports[0].path, "./sub")
}

@(test)
whole_file_tree_checks_selected_when_branches :: proc(t: ^testing.T) {
	text := "package main\nwhen true { value :: 2 } else when false { value :: 3 } else { value :: 4 }\nmain :: proc() { _ = value }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	conditions := 0
	for node, index in data.file_nodes {
		if node.kind != .Condition {continue}
		child, ok := parsed_file_child(data.file_nodes, syntax.Node_ID(index + 1))
		if !testing.expect(t, ok) {continue}
		region := data.file_nodes[int(child) - 1]
		part, found := parsed_unit_region(bundle.front_parsed, .Expression, region.tokens)
		if !testing.expect(t, found && &part.nodes[0] == &data.file_nodes[0]) {continue}
		conditions += 1
	}
	testing.expect_value(t, conditions, 2)
	check_retained(&bundle, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.complete && !bundle.has_errors)
}

@(test)
whole_file_tree_checks_selected_when_do_declaration :: proc(t: ^testing.T) {
	text := "package main\nwhen false do value :: 3\nelse do value :: 4\nmain :: proc() { _ = value }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	testing.expect(t, len((^Parsed_Unit_Data)(bundle.front_parsed).file_nodes) > 0)
	check_retained(&bundle, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.complete && !bundle.has_errors)
}
