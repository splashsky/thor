package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
basic_directives_retain_hash_and_name_without_resolving_values :: proc(t: ^testing.T) {
	for name in ([?]string{"file", "directory", "line", "procedure", "location", "caller_location", "caller_expression", "branch_location", "assert", "panic", "defined", "config", "exists", "load", "load_hash", "load_directory", "hash"}) {
		bytes: [64]u8
		bytes[0] = '#'
		count := 1 + copy(bytes[1:], name)
		for annotation in ([?]bool{false, true}) {
			f: Expression_Fixture
			if make_expression(t, string(bytes[:count]), &f, type_context = annotation) {
				testing.expect(t, !f.result.has_errors)
				testing.expect_value(t, f.result.region_count, 0)
				root, _ := syntax.node(f.tree, f.result.expression)
				testing.expect_value(t, root.kind, syntax.Kind.Basic_Directive)
				hash, _ := syntax.first_child(f.tree, f.result.expression)
				identifier, _ := syntax.next_sibling(f.tree, hash)
				testing.expect_value(t, expression_text(&f, hash), "#")
				testing.expect_value(t, expression_text(&f, identifier), name)
				end, _ := syntax.next_sibling(f.tree, identifier)
				testing.expect_value(t, end, syntax.Node_ID(0))
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
basic_directive_calls_keep_normal_argument_and_postfix_grammar :: proc(t: ^testing.T) {
	for text in ([?]string{"#location().line + #line", "#defined(pkg.item) && #config(ENABLED,true)", "#assert(test = true, ..values)", "#load(\"data\", []u8)[0]", "#caller_expression(value)", "(#location\n())", "#assert(true,\n\"message\",)", "proc(x:int, loc:=#caller_location, text:=#caller_expression(x))", "struct{value:[#config(COUNT,4)]int}", "#simd [#config(COUNT,4)]f32", "struct(T:typeid) where #defined(T) {x:T}", "struct #align(#config(ALIGN,8)){x:u8}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			count := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Basic_Directive {count += 1}}
			testing.expect(t, count > 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"#assert(true\n,\"message\")", "#config(COUNT 4)", "#location(", "#defined(x)+"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
assertion_and_panic_statements_keep_direct_call_boundaries_and_context :: proc(t: ^testing.T) {
	for text in ([?]string{"{#assert(true);#panic(\"message\")}", "{defer #assert(true);_=#branch_location}", "{when false {#assert(false)} else {#panic(\"message\")}}", "{if #defined(ready) {return #config(VALUE,0)}}", "{for #defined(ready) {break}}", "{switch #line {case #config(VALUE,1): #assert(true)}}", "{x:=#location();_=x}", "{(#assert(true))}", "{#assert(proc(){}==nil)}", "{@(custom=#config(TAG,1)) x:=0}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 1 if text == "{#assert(proc(){}==nil)}" else 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#assert true}", "{#panic\n(\"message\")}", "{#assert(true)+1}", "{#panic(\"message\").field}", "{#assert(true)()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{#assert}", &f, body_context = true) {
		testing.expect_value(t, f.messages[0].code, "PAR121")
	}
}

@(test)
basic_directive_semantic_requirements_do_not_become_grammar_findings :: proc(t: ^testing.T) {
	for text in ([?]string{"#assert(false)", "#assert()", "#assert(condition=true)", "#defined(1)", "#config(\"NAME\",1)", "#line()", "#load(\"missing\")", "#caller_location", "#branch_location", "#location", "#location{1}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			if text == "#location{1}" {testing.expect(t, f.result.has_errors)} else {
				testing.expect(t, !f.result.has_errors, text)
				testing.expect_value(t, f.result.region_count, 0)
			}
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#assert(true)}", "{when true {#assert(true)}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, foreign_body = true) {
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.result.has_errors, text == "{#assert(true)}")
			if f.result.has_errors {testing.expect_value(t, f.messages[0].code, "PAR116")}
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "foreign import lib {#config(PATH,\"data\")}", &f, foreign_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	g: Expression_Fixture
	defer destroy_expression_fixture(&g)
	if make_expression(t, "proc(x:$T) where #defined(T) {}", &g) {
		testing.expect(t, !g.result.has_errors)
		testing.expect_value(t, g.result.region_count, 1)
	}
}

@(test)
opaque_directives_discard_provisional_findings_and_keep_prior_errors :: proc(t: ^testing.T) {
	for inherited in ([?]bool{false, true}) {
		for text in ([?]string{"#opaque_operand()", "#assert(1+,#opaque_operand)", "{#assert(1+,#opaque_operand)}", "{#location()}", "{#bounds_check #opaque_operand(true)}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, upstream_has_errors = inherited, body_context = text[0] == '{') {
				testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
				testing.expect_value(t, f.result.region_count, 1)
				testing.expect_value(t, f.result.diagnostic_count, 0)
				testing.expect_value(t, f.result.has_errors, inherited)
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
basic_directive_calls_preserve_atomic_buffers_and_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#assert(true);_=#load(\"data\")}", &f, body_context = true, upstream_has_errors = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	messages: [1]diagnostic.Message
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	short, short_error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes[:len(nodes)-1], messages[:])
	context.allocator = previous
	testing.expect_value(t, short_error, Expression_Error.Insufficient_Buffers)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	for _ in 0..<3 {
		_, other_error := measure_type(f.snapshot, f.tokens, f.range, f.workspace, false)
		testing.expect_value(t, other_error, Expression_Error.None)
		parsed, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages[:])
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect_value(t, parsed, short)
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
directive_statement_findings_preserve_atomic_message_publication :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#assert}", &f, body_context = true, upstream_has_errors = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	short, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, nil)
	context.allocator = previous
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	testing.expect_value(t, short.diagnostic_count, 1)
	messages: [1]diagnostic.Message
	parsed, publish_error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages[:])
	testing.expect_value(t, publish_error, Expression_Error.None)
	testing.expect_value(t, parsed, short)
	testing.expect_value(t, messages[0].code, "PAR121")
	testing.expect(t, parsed.has_errors)
}

@(test)
deep_and_generated_directive_calls_publish_valid_iterative_storage :: proc(t: ^testing.T) {
	bytes := make([]u8, 24000)
	defer delete(bytes)
	count := 0
	for _ in 0..<2000 {count += copy(bytes[count:], "#assert(")}
	count += copy(bytes[count:], "true")
	for _ in 0..<2000 {bytes[count] = ')';count += 1}
	f: Expression_Fixture
	if make_expression(t, string(bytes[:count]), &f) {testing.expect(t, !f.result.has_errors)}
	destroy_expression_fixture(&f)
	words := [?]string{"#assert", "#panic", "#location", "#defined", "#config", "#load", "#caller_location", "#opaque_operand", "x", "1", "\"text\"", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "+", "\n"}
	seed: u32 = 0x79d43ac1
	for index in 0..<1024 {
		count = copy(bytes, "{#assert(" if index%2 == 0 else "#location(")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13);seed = seed ~ (seed >> 17);seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' ';count += 1
		}
		g: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &g, body_context = index%2 == 0)
		destroy_expression_fixture(&g)
	}
}
