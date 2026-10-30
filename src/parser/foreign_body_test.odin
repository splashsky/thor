package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
foreign_bodies_preserve_ordered_binding_attribute_and_signature_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{@(link_name=\"external_f\") f::proc(x:int)->int ---; a,b:int; ;}", &f, foreign_body = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	root, _ := syntax.node(f.tree, 2)
	block, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Foreign_Body_Region)
	testing.expect_value(t, block.kind, syntax.Kind.Foreign_Declaration_Block)
	declarations, wrappers, signatures, empty := 0, 0, 0, 0
	for node in f.nodes[:f.result.node_count] {
		#partial switch node.kind {
		case .Foreign_Value_Declaration: declarations += 1
		case .Attributed_Declaration: wrappers += 1
		case .Procedure_Type: signatures += 1
		case .Empty_Statement: empty += 1
		}
		testing.expect(t, node.kind != .Local_Declaration)
	}
	testing.expect_value(t, declarations, 2)
	testing.expect_value(t, wrappers, 1)
	testing.expect_value(t, signatures, 1)
	testing.expect_value(t, empty, 1)
}

@(test)
foreign_when_branches_retain_all_declarations_and_selection_dependent_values :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{when false {n::17; x:int=19; f::proc(){}} else when flag do g::proc() ---; else {y:int}; last:int}", &f, foreign_body = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	when_count, declaration_count, do_count := 0, 0, 0
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .When_Statement {when_count += 1}
		if node.kind == .Foreign_Value_Declaration {declaration_count += 1}
		if node.kind == .Do_Body {do_count += 1}
	}
	testing.expect_value(t, when_count, 2)
	testing.expect_value(t, declaration_count, 6)
	testing.expect_value(t, do_count, 1)
}

@(test)
foreign_direct_items_and_file_placement_have_distinct_grammar_constraints :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"{missing(); last:int}", "PAR116"}, {"{x=1; last:int}", "PAR116"},
		{"{when false {if true {}}; last:int}", "PAR117"},
		{"{when false {return}; last:int}", "PAR117"},
		{"{when false {label: if true {}}; last:int}", "PAR117"},
		{"{@() when true {x:int}; last:int}", "PAR108"},
		{"{@(42) f::proc() ---; last:int}", "PAR106"},
		{"{f::proc(x:) ---; last:int}", "PAR025"},
		{"{when {x:int}; last:int}", "PAR055"},
		{"{when true do\nx:int; last:int}", "PAR059"},
		{"{when true {x:int} else; last:int}", "PAR058"},
		{"{x:int", "PAR118"}, {"x:int", "PAR118"}, {"{} extra", "PAR119"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, foreign_body = true) {
			testing.expect(t, f.result.has_errors, example.text)
			found := false
			for message in f.messages[:f.result.diagnostic_count] {found = found || message.code == example.code}
			testing.expect(t, found, example.text)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{when false {if true {}}}", "{when false {return}}", "{when false {missing()}}", "{when false do missing()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, foreign_body = true, foreign_scope = .Procedure) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{}", "{when false {break}}", "{when false {continue}}", "{when false {fallthrough}}", "{when true {missing()}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, foreign_body = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{when false {for i:=0; i<1; i+=1 {x:int}; label: {y:int}; switch 1 {case: z:int}}}", &f, foreign_body = true, foreign_scope = .Procedure) {
		testing.expect(t, !f.result.has_errors)
		declarations := 0
		for node in f.nodes[:f.result.node_count] {
			testing.expect(t, node.kind != .Local_Declaration)
			if node.kind == .Foreign_Value_Declaration {declarations += 1}
		}
		testing.expect_value(t, declarations, 4)
	}
}

@(test)
foreign_body_regions_handoffs_and_required_syntax_survive_selection_and_prior_errors :: proc(t: ^testing.T) {
	for inherited in ([?]bool{false, true}) {
		for text in ([?]string{"{@(42) x:int=#opaque_operand(X,1)}", "{when false {foreign {f::proc() ---}}}", "{import \"core:fmt\"}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, upstream_has_errors = inherited, foreign_body = true) {
				testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
				testing.expect_value(t, f.result.region_count, 1)
				testing.expect_value(t, f.result.diagnostic_count, 0)
				testing.expect_value(t, f.result.has_errors, inherited)
			}
			destroy_expression_fixture(&f)
		}
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{when false {@(42) f::proc() ---}}", &f, foreign_body = true) {
		testing.expect(t, f.result.has_errors)
		testing.expect_value(t, f.messages[0].code, "PAR106")
	}
}

@(test)
foreign_body_publication_is_atomic_and_scope_is_validated_and_retained :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{missing(); x:int}", &f, foreign_body = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	messages := make([]diagnostic.Message, f.result.diagnostic_count)
	defer delete(messages)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	for &message in messages {message.code = "sentinel"}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	a, short_nodes := parse_foreign_body(f.snapshot, f.tokens, f.range, f.workspace, false, .File, nodes[:len(nodes)-1], messages)
	b, short_messages := parse_foreign_body(f.snapshot, f.tokens, f.range, f.workspace, false, .File, nodes, messages[:len(messages)-1])
	_, invalid_scope := parse_foreign_body(f.snapshot, f.tokens, f.range, f.workspace, false, Foreign_Body_Scope(17), nodes, messages)
	context.allocator = previous
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, invalid_scope, Expression_Error.Invalid_Context)
	testing.expect_value(t, a, b)
	testing.expect_value(t, a.scope, Foreign_Body_Scope.File)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	for message in messages {testing.expect_value(t, message.code, "sentinel")}
	for scope in ([?]Foreign_Body_Scope{.Procedure, .File, .Procedure}) {
		_, expression_error := measure_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false)
		testing.expect_value(t, expression_error, Expression_Error.None)
		parsed, error := parse_foreign_body(f.snapshot, f.tokens, f.range, f.workspace, true, scope, nodes, messages)
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect(t, parsed.has_errors)
		testing.expect_value(t, parsed.scope, scope)
		testing.expect_value(t, parsed.node_count, f.result.node_count)
	}
}

@(test)
foreign_when_and_attribute_nesting_use_iterative_bounded_scratch :: proc(t: ^testing.T) {
	for attributes in ([?]bool{false, true}) {
		bytes := make([]u8, 30000)
		count := copy(bytes, "{")
		for _ in 0..<2000 {count += copy(bytes[count:], "@()" if attributes else "when true {")}
		count += copy(bytes[count:], "x:int")
		if !attributes {for _ in 0..<2000 {bytes[count] = '}'; count += 1}}
		bytes[count] = '}'; count += 1
		f: Expression_Fixture
		if make_expression(t, string(bytes[:count]), &f, foreign_body = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
		delete(bytes)
	}
}

@(test)
foreign_file_placement_reports_reference_nouns_at_points :: proc(t: ^testing.T) {
	Example :: struct {text, message: string, point: u64}
	examples := [?]Example{
		{"{when false {if true {}}; last:int}", "Syntax Error: You cannot use an if statement in the file scope", 13},
		{"{when false {for {}}; last:int}", "Syntax Error: You cannot use a for statement in the file scope", 13},
		{"{when false {switch 1 {}}; last:int}", "Syntax Error: You cannot use a switch statement in the file scope", 13},
		{"{when false {defer missing()}; last:int}", "Syntax Error: You cannot use a defer statement in the file scope", 13},
		{"{when false {{}}; last:int}", "Syntax Error: You cannot use a block statement in the file scope", 13},
		{"{when false {return}; last:int}", "Syntax Error: You cannot use a return statement in the file scope", 19},
		{"{when false {x=1}; last:int}", "Syntax Error: You cannot use a simple statement in the file scope", 14},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, foreign_body = true) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			if f.result.diagnostic_count == 1 {
				testing.expect_value(t, f.messages[0].code, "PAR117")
				testing.expect_value(t, f.messages[0].message, example.message)
				testing.expect_value(t, f.messages[0].primary.start, example.point)
				testing.expect_value(t, f.messages[0].primary.end, example.point)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
generated_foreign_bodies_publish_valid_recovered_storage_in_both_placements :: proc(t: ^testing.T) {
	words := [?]string{"when", "if", "else", "do", "true", "false", "x", "int", "17", "proc", "---", "return", "@", "#", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "+", "\n"}
	seed: u32 = 0x4e1c97b2
	for index in 0..<1024 {
		bytes: [512]u8
		count := copy(bytes[:], "{")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' '; count += 1
		}
		f: Expression_Fixture
		scope := Foreign_Body_Scope.File if index%2 == 0 else Foreign_Body_Scope.Procedure
		_ = make_expression(t, string(bytes[:count]), &f, foreign_body = true, foreign_scope = scope)
		destroy_expression_fixture(&f)
	}
}
