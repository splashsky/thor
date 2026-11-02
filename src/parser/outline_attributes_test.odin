package parser

import "../source"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
file_attributes_preserve_groups_entries_values_and_declaration_boundaries :: proc(t: ^testing.T) {
	text := "package main\n@cold\n@(custom=call(1, [2]int{2,3}), flag, nested=proc()\n{x:=1;_=x},)\na,b:int=4,5\nplain::6\n"
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, text, &f) {return}
	testing.expect(t, !f.result.has_errors)
	expected := [?]string{"main", "cold", "custom", "flag", "nested", "a", "b", "plain"}
	values := [?]string{"call(1, [2]int{2,3})", "proc()\n{x:=1;_=x}", "4,5", "6"}
	names, value_count, groups, wrappers := 0, 0, 0, 0
	for node in f.nodes[:f.result.node_count] {
		#partial switch node.kind {
		case .Name:
			if testing.expect(t, names < len(expected)) {testing.expect_value(t, outline_text(&f, node), expected[names])}
			names += 1
		case .Value_Region:
			if testing.expect(t, value_count < len(values)) {testing.expect_value(t, outline_text(&f, node), values[value_count])}
			value_count += 1
		case .Attribute_Group: groups += 1
		case .Attributed_Declaration:
			wrappers += 1
			testing.expect_value(t, node.parent, syntax.Node_ID(1))
			testing.expect_value(t, outline_text(&f, node), "@cold\n@(custom=call(1, [2]int{2,3}), flag, nested=proc()\n{x:=1;_=x},)\na,b:int=4,5")
		case .Value_Declaration:
			if outline_text(&f, node) == "plain::6" {testing.expect_value(t, node.parent, syntax.Node_ID(1))} else {
				testing.expect_value(t, f.nodes[int(node.parent) - 1].kind, syntax.Kind.Attributed_Declaration)
			}
		}
	}
	testing.expect_value(t, names, len(expected))
	testing.expect_value(t, value_count, len(values))
	testing.expect_value(t, groups, 2)
	testing.expect_value(t, wrappers, 1)
}

@(test)
file_attributes_attach_to_imports_and_preserve_foreign_grammar_regions :: proc(t: ^testing.T) {
	text := "package main\n@() import io \"core:fmt\"\n@cold\nforeign lib {f::proc()---}\n@() foreign import \"system:example\"\nlast::7\n"
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, text, &f) {return}
	testing.expect(t, !f.result.has_errors)
	wrappers, imports, regions := 0, 0, 0
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Attributed_Declaration {wrappers += 1}
		if node.kind == .Import_Declaration || node.kind == .Region {
			testing.expect_value(t, f.nodes[int(node.parent) - 1].kind, syntax.Kind.Attributed_Declaration)
			if node.kind == .Region {regions += 1} else {imports += 1}
		}
	}
	testing.expect_value(t, wrappers, 3)
	testing.expect_value(t, imports, 1)
	testing.expect_value(t, regions, 2)
	testing.expect_value(t, outline_text(&f, f.nodes[f.result.node_count - 1]), "7")
}

@(test)
file_attribute_recovery_preserves_later_declarations_and_reports_attachment_errors :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"@(); x::1", "PAR108"}, {"@cold", "PAR108"}, {"@{}", "PAR105"},
		{"@(42) x::1", "PAR106"}, {"@(custom=) x::1", "PAR013"},
		{"@(cold;) x::1", "PAR107"}, {"@(cold warm) x::1", "PAR107"},
		{"@cold when true {x::1}", "PAR108"}, {"@() using import \"core:fmt\"", "PAR008"},
		{"@(custom=([)]) x::1", "PAR011"}, {"@(custom=(1", "PAR012"},
	}
	for example in examples {
		bytes: [256]u8
		count := copy(bytes[:], "package main\n")
		count += copy(bytes[count:], example.text)
		// A separator cannot recover an unterminated nested value.
		if example.code != "PAR012" && example.text != "@cold" {count += copy(bytes[count:], "\nlast::7\n")}
		f: Outline_Fixture
		if make_outline(t, string(bytes[:count]), &f) {
			testing.expect(t, f.result.has_errors)
			found := false
			for message in f.messages[:f.result.diagnostic_count] {found = found || message.code == example.code}
			testing.expect(t, found)
			if example.code != "PAR012" && example.text != "@cold" {
				testing.expect_value(t, outline_text(&f, f.nodes[f.result.node_count - 1]), "7")
			}
		}
		source.destroy_snapshot(&f.snapshot)
	}
}

@(test)
file_attribute_missing_operand_points_at_the_closing_token :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main\n@(custom=) x::1\n", &f) {return}
	testing.expect(t, f.result.diagnostic_count > 0)
	if f.result.diagnostic_count > 0 {
		testing.expect_value(t, f.messages[0].code, "PAR013")
		testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected an operand")
		testing.expect_value(t, f.messages[0].primary.start, u64(22))
		testing.expect_value(t, f.messages[0].primary.end, u64(22))
	}
}

@(test)
file_attribute_values_retain_independent_grammar_and_semantic_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package main; @(unknown=1 +, unknown=2) x::3",
		"package main; @private\n@(private=42\n) x:int=3",
		"package main; @()\n@()\nx::3",
	}) {
		f: Outline_Fixture
		if make_outline(t, text, &f) {testing.expect(t, !f.result.has_errors)}
		source.destroy_snapshot(&f.snapshot)
	}
}

@(test)
file_attribute_measurement_and_capacity_failure_are_atomic :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main; @(42, custom=) x::1; last::7", &f, true) {return}
	workspace: [1024]syntax.Token_Index
	tokens := f.tokens[:f.input.token_count]
	sentinel := syntax.Node{kind = .Invalid, span = {99, 1, 2}}
	nodes: [2048]syntax.Node
	messages: [1024]diagnostic.Message
	for &node in nodes {node = sentinel}
	for &message in messages {message.code = "sentinel"}
	for short_nodes in ([?]bool{false, true}) {
		node_count := len(nodes) if !short_nodes else f.result.node_count - 1
		message_count := f.result.diagnostic_count - 1 if !short_nodes else len(messages)
		result, error := outline(f.snapshot, tokens, workspace[:], true, nodes[:node_count], messages[:message_count])
		testing.expect_value(t, error, Outline_Error.Insufficient_Buffers)
		testing.expect_value(t, result, f.result)
	}
	for node in nodes {testing.expect_value(t, node, sentinel)}
	for message in messages {testing.expect_value(t, message.code, "sentinel")}
	result, error := outline(f.snapshot, tokens, workspace[:], true, nodes[:], messages[:])
	testing.expect_value(t, error, Outline_Error.None)
	testing.expect_value(t, result, f.result)
	for node, i in nodes[:result.node_count] {testing.expect_value(t, node, f.nodes[i])}
}

@(test)
file_attribute_chains_and_nested_values_use_bounded_iterative_workspace :: proc(t: ^testing.T) {
	for chained in ([?]bool{false, true}) {
		bytes: [4096]u8
		count := copy(bytes[:], "package main\n")
		if chained {
			for _ in 0..<300 {count += copy(bytes[count:], "@cold\n")}
		} else {
			count += copy(bytes[count:], "@(custom=")
			for _ in 0..<300 {bytes[count] = '('; count += 1}
			bytes[count] = '1'; count += 1
			for _ in 0..<300 {bytes[count] = ')'; count += 1}
			count += copy(bytes[count:], ")\n")
		}
		count += copy(bytes[count:], "x::1\n")
		f: Outline_Fixture
		if make_outline(t, string(bytes[:count]), &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		source.destroy_snapshot(&f.snapshot)
	}
}

@(test)
file_attribute_constraint_commas_retain_a_whole_group_grammar_obligation :: proc(t: ^testing.T) {
	for value in ([?]string{
		"proc(x:$T) where T==int, T!=string {_=x}",
		"struct($T:typeid) where T==int, T!=string {x:T}",
	}) {
		bytes: [256]u8
		count := copy(bytes[:], "package main\n@(custom=")
		count += copy(bytes[count:], value)
		count += copy(bytes[count:], ", other=17)\n@cold\nx::3\nlast::7\n")
		f: Outline_Fixture
		if make_outline(t, string(bytes[:count]), &f) {
			testing.expect(t, !f.result.has_errors)
			groups, opaque, names := 0, 0, 0
			for node in f.nodes[:f.result.node_count] {
				if node.kind == .Attribute_Group {groups += 1}
				if node.kind == .Region {
					opaque += 1
					testing.expect_value(t, f.nodes[int(node.parent) - 1].kind, syntax.Kind.Attribute_Group)
					testing.expect_value(t, f.tokens[int(node.tokens.start)].kind, .Open_Paren)
					testing.expect_value(t, f.tokens[int(node.tokens.end) - 1].kind, .Close_Paren)
				}
				if node.kind == .Name {names += 1}
			}
			testing.expect_value(t, groups, 2)
			testing.expect_value(t, opaque, 1)
			testing.expect_value(t, names, 4)
			testing.expect_value(t, outline_text(&f, f.nodes[f.result.node_count - 1]), "7")
			workspace: [1024]syntax.Token_Index
			result, error := outline(f.snapshot, f.tokens[:f.input.token_count], workspace[:], false, f.nodes[:f.result.node_count], nil)
			testing.expect_value(t, error, Outline_Error.None)
			testing.expect_value(t, result, f.result)
		}
		source.destroy_snapshot(&f.snapshot)
	}
}

@(test)
file_attributes_compose_with_directive_led_values :: proc(t: ^testing.T) {
	text := "package main\n@cold f :: #force_inline proc() {}\n@cold @private g :: proc() {}\n"
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, text, &f) {return}
	testing.expect(t, !f.result.has_errors)
	wrappers, declarations := 0, 0
	values := [?]string{"#force_inline proc() {}", "proc() {}"}
	value_count := 0
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Attributed_Declaration {wrappers += 1}
		if node.kind == .Value_Declaration {
			declarations += 1
			testing.expect_value(t, f.nodes[int(node.parent) - 1].kind, syntax.Kind.Attributed_Declaration)
		}
		if node.kind == .Value_Region {
			if testing.expect(t, value_count < len(values)) {testing.expect_value(t, outline_text(&f, node), values[value_count])}
			value_count += 1
		}
	}
	testing.expect_value(t, wrappers, 2)
	testing.expect_value(t, declarations, 2)
	testing.expect_value(t, value_count, len(values))
}

@(test)
generated_file_attributes_publish_valid_recovered_storage :: proc(t: ^testing.T) {
	alphabet := "@()[]{}:;=, ab01\n"
	seed: u32 = 0x938e724b
	for _ in 0..<512 {
		bytes: [192]u8
		prefix := copy(bytes[:], "package main; @(")
		for &b in bytes[prefix:] {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = alphabet[int(seed % u32(len(alphabet)))]
		}
		f: Outline_Fixture
		_ = make_outline(t, string(bytes[:]), &f)
		source.destroy_snapshot(&f.snapshot)
	}
}
