package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
foreign_imports_preserve_keywords_optional_names_and_ordered_path_expressions :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "foreign import lib {\"system:first\", prefix+\"second\", (choice if flag else other),}", &f, foreign_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	selected, _ := syntax.node(f.tree, 2)
	testing.expect_value(t, selected.kind, syntax.Kind.Declaration_Region)
	declaration, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, declaration.kind, syntax.Kind.Foreign_Import_Declaration)
	keyword, _ := syntax.first_child(f.tree, f.result.expression)
	import_keyword, _ := syntax.next_sibling(f.tree, keyword)
	name, _ := syntax.next_sibling(f.tree, import_keyword)
	paths, _ := syntax.next_sibling(f.tree, name)
	testing.expect_value(t, expression_text(&f, keyword), "foreign")
	testing.expect_value(t, expression_text(&f, import_keyword), "import")
	testing.expect_value(t, expression_text(&f, name), "lib")
	list, _ := syntax.node(f.tree, paths)
	testing.expect_value(t, list.kind, syntax.Kind.Foreign_Path_List)
	path, _ := syntax.first_child(f.tree, paths)
	for expected in ([?]string{"\"system:first\"", "prefix+\"second\"", "(choice if flag else other)"}) {
		testing.expect_value(t, expression_text(&f, path), expected)
		path, _ = syntax.next_sibling(f.tree, path)
	}
	testing.expect_value(t, path, syntax.Node_ID(0))
}

@(test)
foreign_single_paths_and_anonymous_blocks_do_not_invent_binding_tokens :: proc(t: ^testing.T) {
	for text in ([?]string{"foreign import `system:example`", "foreign import lib \"system:example\"", "foreign {}", "foreign _\n{f::proc()---; when false {x:int}}", "foreign lib {f::proc()---}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, foreign_context = true) {
			testing.expect(t, !f.result.has_errors)
			names, bodies := 0, 0
			for node in f.nodes[:f.result.node_count] {
				if node.kind == .Name {names += 1}
				if node.kind == .Foreign_Body_Region {bodies += 1}
			}
			expected_names := 0 if text == "foreign {}" || text == "foreign import `system:example`" else 1
			testing.expect_value(t, names, expected_names)
			testing.expect_value(t, f.result.region_count, bodies)
			testing.expect_value(t, bodies, 0 if text[8] == 'i' else 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
foreign_grammar_findings_preserve_recovered_storage_and_value_errors :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"", "PAR109"}, {"import \"x\"", "PAR109"}, {"foreign", "PAR110"},
		{"foreign 17 {}", "PAR110"}, {"foreign lib", "PAR114"}, {"foreign {", "PAR114"},
		{"foreign import _ \"x\"", "PAR111"}, {"foreign import", "PAR112"},
		{"foreign import lib path", "PAR112"}, {"foreign import lib {}", "PAR112"},
		{"foreign import lib {\"x\"", "PAR113"}, {"foreign import lib {\"x\";}", "PAR113"},
		{"foreign import lib {\"x\" \"y\"}", "PAR113"}, {"foreign import lib {\"x\"\n\"y\"}", "PAR113"},
		{"foreign import lib {1 +}", "PAR013"}, {"foreign import lib\n{\"x\"}", "PAR112"},
		{"foreign {} extra", "PAR115"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, foreign_context = true) {
			testing.expect(t, f.result.has_errors)
			found := false
			for message in f.messages[:f.result.diagnostic_count] {found = found || message.code == example.code}
			testing.expect(t, found, example.text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
foreign_values_and_bodies_keep_grammar_policy_and_nested_regions_independent :: proc(t: ^testing.T) {
	for text in ([?]string{"foreign import lib {17, get_path(), proc(){return}}", "foreign {if true {x:=missing()}}", "foreign import lib {\"x\"\n}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, foreign_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0 if text == "foreign import lib {\"x\"\n}" else 1)
		}
		destroy_expression_fixture(&f)
	}
	for inherited in ([?]bool{false, true}) {
		f: Expression_Fixture
		if make_expression(t, "foreign import _ {#opaque_operand(PATH, \"x\")}", &f, upstream_has_errors = inherited, foreign_context = true) {
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.has_errors, inherited)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
foreign_publication_is_atomic_and_workspace_reuse_keeps_entry_context_explicit :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "foreign import _ {\"x\";}", &f, upstream_has_errors = true, foreign_context = true) {return}
	small, small_error := create_expression_workspace(1, context.allocator)
	if !testing.expect_value(t, small_error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&small)
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	messages := make([]diagnostic.Message, f.result.diagnostic_count)
	defer delete(messages)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	for &message in messages {message.code = "sentinel"}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	short_nodes, node_error := parse_foreign(f.snapshot, f.tokens, f.range, f.workspace, true, nodes[:len(nodes) - 1], messages)
	short_messages, message_error := parse_foreign(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages[:len(messages) - 1])
	_, invalid_workspace := measure_foreign(f.snapshot, f.tokens, f.range, nil, false)
	_, invalid_source := measure_foreign(nil, f.tokens, f.range, f.workspace, false)
	_, invalid_stream := measure_foreign(f.snapshot, f.tokens[:len(f.tokens) - 1], f.range, f.workspace, false)
	_, invalid_range := measure_foreign(f.snapshot, f.tokens, {f.range.end, f.range.start}, f.workspace, false)
	_, short_workspace := measure_foreign(f.snapshot, f.tokens, f.range, small, false)
	context.allocator = previous
	testing.expect_value(t, node_error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, message_error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_nodes, short_messages)
	testing.expect_value(t, short_nodes.node_count, f.result.node_count)
	testing.expect(t, short_nodes.has_errors)
	testing.expect_value(t, invalid_workspace, Expression_Error.Invalid_Workspace)
	testing.expect_value(t, invalid_source, Expression_Error.Invalid_Source)
	testing.expect_value(t, invalid_stream, Expression_Error.Invalid_Stream)
	testing.expect_value(t, invalid_range, Expression_Error.Invalid_Range)
	testing.expect_value(t, short_workspace, Expression_Error.Insufficient_Workspace)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	for message in messages {testing.expect_value(t, message.code, "sentinel")}
	for _ in 0..<3 {
		_, expression_error := measure_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false)
		testing.expect_value(t, expression_error, Expression_Error.None)
		_, type_error := measure_type(f.snapshot, f.tokens, f.range, f.workspace, false)
		testing.expect_value(t, type_error, Expression_Error.None)
		_, body_error := measure_body(f.snapshot, f.tokens, f.range, f.workspace, false)
		testing.expect_value(t, body_error, Expression_Error.None)
		parsed, error := parse_foreign(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages)
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect_value(t, parsed, short_nodes)
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
foreign_path_groups_and_lists_keep_iterative_capacity_bounds :: proc(t: ^testing.T) {
	for grouped in ([?]bool{false, true}) {
		bytes := make([]u8, 20000)
		count := copy(bytes, "foreign import lib {")
		if grouped {
			for _ in 0..<2000 {bytes[count] = '('; count += 1}
			count += copy(bytes[count:], "\"x\"")
			for _ in 0..<2000 {bytes[count] = ')'; count += 1}
		} else {
			for _ in 0..<2000 {count += copy(bytes[count:], "\"x\",")}
		}
		bytes[count] = '}'; count += 1
		f: Expression_Fixture
		if make_expression(t, string(bytes[:count]), &f, foreign_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
		delete(bytes)
	}
}

@(test)
generated_foreign_declarations_publish_bounded_recovered_storage :: proc(t: ^testing.T) {
	words := [?]string{"foreign", "import", "lib", "_", "\"x\"", "17", "proc", "where", "return", "#", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "+", "\n"}
	seed: u32 = 0x92e1b4d7
	for _ in 0..<1024 {
		bytes: [512]u8
		count := copy(bytes[:], "foreign import lib {")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' '; count += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &f, foreign_context = true)
		destroy_expression_fixture(&f)
	}
}
