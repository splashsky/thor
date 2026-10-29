package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
aggregate_header_tags_retain_order_names_arguments_and_constraint_boundaries :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct(N:int) #align(0x10) #packed where N>0 {value:[N]u8}", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	kinds := [?]syntax.Kind{.Operator, .Parameter_List, .Aggregate_Tag_List, .Where_Clause, .Field_List}
	texts := [?]string{"struct", "(N:int)", "#align(0x10) #packed", "where N>0", "{value:[N]u8}"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		if node.kind == .Aggregate_Tag_List {
			tag, _ := syntax.first_child(f.tree, child)
			hash, _ := syntax.first_child(f.tree, tag)
			name, _ := syntax.next_sibling(f.tree, hash)
			argument, _ := syntax.next_sibling(f.tree, name)
			testing.expect_value(t, expression_text(&f, hash), "#")
			testing.expect_value(t, expression_text(&f, name), "align")
			testing.expect_value(t, expression_text(&f, argument), "(0x10)")
			tag, _ = syntax.next_sibling(f.tree, tag)
			testing.expect_value(t, expression_text(&f, tag), "#packed")
			last, _ := syntax.next_sibling(f.tree, tag)
			testing.expect_value(t, last, syntax.Node_ID(0))
		}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
deprecated_field_alignment_warning_uses_reference_message_and_point :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #field_align(2){x:u8}", "struct #field_align 2{x:u8}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			testing.expect_value(t, f.messages[0].message, "Syntax Warning: #field_align has been deprecated in favour of #min_field_align")
			testing.expect_value(t, f.messages[0].primary.start, u64(8))
			testing.expect_value(t, f.messages[0].primary.end, u64(8))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
aggregate_tag_families_remain_syntax_without_layout_or_constant_validation :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #packed{}", "struct #all_or_none{x:int}", "struct #raw_union{x:int,y:f32}", "struct #simple{x:int}", "struct #min_field_align(2) #max_field_align(4){x:u8}", "union #align(16) #no_nil{int,string}", "union #shared_nil{^int,^string}", "struct #align(3){x:u8}", "struct #packed #align(8){x:u8}", "struct(N:int) #align(N){x:[N]u8}", "struct #align(missing()){x:Unknown}", "[]struct #packed{x:u8}{ {1} }", "struct #align 4+4 #simple{x:u8}", "struct #align +8 #simple{x:u8}", "struct #align cast(int) 8 #simple{x:u8}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
tag_warnings_preserve_severity_counts_source_names_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #align 16{x:u8}", "struct #field_align(2){x:u8}", "struct #field_align 2{x:u8}", "union #align 8{int,string}"}) {
		for prior in ([?]bool{false,true}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, upstream_has_errors = prior) {
				testing.expect_value(t, f.result.has_errors, prior)
				testing.expect_value(t, f.result.diagnostic_count, 1)
				testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Warning)
				testing.expect_value(t, f.messages[0].primary.start, u64(8) if text[0] == 's' else u64(7))
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
tag_recovery_reports_names_duplicates_conflicts_and_parentheses :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"struct #{}", "PAR086"}, {"struct #42{}", "PAR086"}, {"struct #unknown{}", "PAR087"},
		{"union #packed{int}", "PAR087"}, {"struct #no_nil{x:int}", "PAR087"},
		{"struct #packed #packed{}", "PAR088"}, {"struct #min_field_align(2) #field_align(2){}", "PAR088"},
		{"union #align(8) #align(8){int}", "PAR088"},
		{"struct #raw_union #all_or_none{}", "PAR089"}, {"union #shared_nil #no_nil{int}", "PAR089"},
		{"union #maybe{int}", "PAR092"}, {"struct #align(8", "PAR015"}, {"struct #align {}", "PAR013"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
tag_argument_context_and_newline_rules_do_not_leak_across_headers :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #align(8)\n{x:u8}", "struct #packed\n{x:u8}", "struct(N:int) #align(N)\nwhere N>0\n{x:u8}", "(struct #align(test((8\n))) {x:u8})", "struct #align(check(T{1})) {x:u8}", "struct{value:struct #align {x:u8}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"(struct #packed\n#align(8){x:u8})", "struct #packed(N:int){x:u8}", "struct #align(test(1\n2)){x:u8}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
tagged_composite_types_have_one_owned_header_and_independent_body_regions :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct #align(test(proc(){})) {x:u8}{1}.x", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	tags, lists := 0, 0
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Aggregate_Tag {tags += 1}
		if node.kind == .Aggregate_Tag_List {lists += 1}
	}
	testing.expect_value(t, tags, 1)
	testing.expect_value(t, lists, 1)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Selector_Expression)
}

@(test)
tagged_handoffs_discard_provisional_findings_and_preserve_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #align 8{x:#soa #opaque_operand []T}", "struct #packed #packed{x:proc(#no_alias p:#soa #opaque_operand []T)}", "struct(N:int) #align(8) where #opaque_operand(N) {x:u8}", "union #no_nil{#simd #opaque_operand [4]f32}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
warning_publication_requires_full_capacity_and_survives_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct #field_align 2{x:u8}", &f) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	result, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes, messages[:0])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.diagnostic_count, 1)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Struct_Type)
	testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Warning)
}

@(test)
deep_tagged_headers_and_repeated_tag_diagnostics_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "" if form == 0 else "struct ")
		for _ in 0..<2000 {length += copy(bytes[length:], "struct #packed{x:" if form == 0 else "#align(8) " if form == 1 else "#field_align 2 ")}
		length += copy(bytes[length:], "u8" if form == 0 else "{}")
		if form == 0 {for _ in 0..<2000 {length += copy(bytes[length:], "}")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, type_context = true) {
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.result.has_errors, form != 0)
			testing.expect_value(t, f.result.diagnostic_count, 0 if form == 0 else 1999 if form == 1 else 2000)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_header_tag_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"#", "packed", "align", "field_align", "min_field_align", "max_field_align", "simple", "raw_union", "all_or_none", "no_nil", "shared_nil", "maybe", "unknown", "struct", "union", "T", "x", "u8", "8", "where", "proc", "(", ")", "{", "}", "[", "]", ":", ",", ";", "+", "\n", "case"}
	seed: u32 = 0x7ea209b1
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "struct #" if seed % 2 == 0 else "union #")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		for mode in ([?]bool{false,true}) {
			f: Expression_Fixture
			_ = make_expression(t, string(bytes[:length]), &f, type_context = mode)
			destroy_expression_fixture(&f)
		}
	}
}
