package driver

import "core:mem"
import "core:testing"

import "../source"
import "../syntax"
import "../parser"
import "../diagnostic"

@(private="package")
parsed_subtrees_equal :: proc(a: []syntax.Node, aid: syntax.Node_ID, b: []syntax.Node, bid: syntax.Node_ID, depth: int) -> bool {
	if depth > 64 {return false}
	x, x_ok := check_at(a, aid)
	y, y_ok := check_at(b, bid)
	if !x_ok || !y_ok || x.kind != y.kind || x.span != y.span || x.tokens != y.tokens {return false}
	a_children, b_children: [128]syntax.Node_ID
	a_count := check_children(a, aid, a_children[:])
	b_count := check_children(b, bid, b_children[:])
	if a_count < 0 || a_count != b_count {return false}
	for i in 0..<a_count {
		if !parsed_subtrees_equal(a, a_children[i], b, b_children[i], depth + 1) {return false}
	}
	return true
}

@(test)
parsed_unit_rejects_unavailable_allocators :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(mem.Allocator{})
	testing.expect(t, !ok && unit == nil)
	unit, ok = create_parsed_unit(mem.nil_allocator())
	testing.expect(t, !ok && unit == nil)
	destroy_parsed_unit(&unit)
}

@(test)
parsed_unit_reports_region_allocation_failure :: proc(t: ^testing.T) {
	storage: [1024]u8
	arena: mem.Arena
	mem.arena_init(&arena, storage[:])
	unit, ok := create_parsed_unit(mem.arena_allocator(&arena))
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	nodes: [128]syntax.Node
	testing.expect(t, !parsed_unit_add(unit, .Expression, {}, 1, 0, nodes[:]))
}

@(test)
parsed_unit_exhaustion_fails_discharge :: proc(t: ^testing.T) {
	storage: [1024]u8
	arena: mem.Arena
	mem.arena_init(&arena, storage[:])
	unit, ok := create_parsed_unit(mem.arena_allocator(&arena))
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nvalue :: 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	testing.expect(t, fixture.result.capacity_exceeded)
	testing.expect(t, !fixture.result.api_ok && !fixture.result.complete)
}

@(test)
parsed_unit_retains_regions_for_the_matching_source :: proc(t: ^testing.T) {
	parsed, created := create_parsed_unit(context.allocator)
	if !testing.expect(t, created) {return}
	defer destroy_parsed_unit(&parsed)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nvalue: int = 1 + 2\nmain :: proc() { _ = value }\n", &fixture, parsed = parsed) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	count := 0
	for token, i in fixture.tokens {
		if token.kind == .EOF {count = i + 1; break}
	}
	if !testing.expect(t, count > 0) {return}
	tokens := fixture.tokens[:count]
	testing.expect(t, parsed_unit_matches(parsed, fixture.snapshot, tokens))
	copied: [512]syntax.Token
	copy(copied[:], tokens)
	testing.expect(t, !parsed_unit_matches(parsed, fixture.snapshot, copied[:count]))
	other, error := source.create_snapshot(2, "other", "package main\n", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&other)
	testing.expect(t, !parsed_unit_matches(parsed, other, tokens))
	testing.expect(t, !parsed_unit_begin(parsed, fixture.snapshot, tokens))

	expressions, types, bodies := 0, 0, 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Expression && outcome.entry != .Type && outcome.entry != .Body {continue}
		region, found := parsed_unit_region(parsed, outcome.entry, outcome.tokens)
		if !testing.expect(t, found && region.root != 0 && int(region.root) <= len(region.nodes)) {continue}
		if outcome.entry == .Body {
			bodies += 1
			testing.expect_value(t, region.nodes[int(region.root) - 1].kind, syntax.Kind.Block_Statement)
		} else if outcome.entry == .Type {
			types += 1
		} else {
			expressions += 1
			scratch: [512]syntax.Node
			state := Check_State{parsed = parsed, nodes = scratch[:]}
			cached_root, ok := check_clean_parse(&state, outcome.tokens)
			testing.expect(t, ok && cached_root == region.root && len(state.active) == len(region.nodes))
			selected_root, selected := check_select_parse(&state, outcome.tokens)
			testing.expect(t, selected && selected_root == region.root)
			if len(region.nodes) > 1 {
				short: [1]syntax.Node
				limited := Check_State{parsed = parsed, nodes = short[:]}
				_, limited_ok := check_clean_parse(&limited, outcome.tokens)
				testing.expect(t, !limited_ok && limited.error == .Artifact_Failure)
				_, selected_ok := check_select_parse(&limited, outcome.tokens)
				testing.expect(t, !selected_ok)
			}
		}
	}
	testing.expect(t, expressions > 0 && types > 0 && bodies > 0)
}

@(test)
parsed_unit_reuses_file_scope_foreign_bodies :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nforeign { x: int; f :: proc() --- }\nmain :: proc() {}\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	found_body := false
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		found_body = true
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens)
		if !testing.expect(t, found) {continue}
		buffers: [1][]syntax.Node
		state := Check_State{parsed = unit, allocator = context.allocator}
		state.select.bufs = buffers[:]
		nodes, root, reused := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1)
		testing.expect(t, reused && root == region.root && len(nodes) == len(region.nodes))
		testing.expect_value(t, state.select.buf_count, 1)
		testing.expect(t, state.select.bufs[0] == nil)
		_, _, exhausted := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1)
		testing.expect(t, !exhausted)
		for &item in (^Parsed_Unit_Data)(unit).regions {
			if item.entry != .Foreign_Body || item.range != outcome.tokens {continue}
			item.diagnostics = 65
			state.select.buf_count = 0
			_, _, warning_overflow := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1)
			testing.expect(t, !warning_overflow)
			testing.expect_value(t, state.select.buf_count, 0)
			item.diagnostics = region.diagnostics
		}
	}
	testing.expect(t, found_body)
}

@(test)
foreign_direct_declarations_match_in_both_placement_contexts :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nmain :: proc() { foreign {} }\n",
		"package main\nmain :: proc() { foreign { x: int; y: ^int; f :: proc(x: int) -> int --- } }\n",
		"package main\nmain :: proc() { foreign { x: [2]int; f :: proc(x: int = 1) --- } }\n",
		"package main\nmain :: proc() { foreign { @(link_name = \"native_f\") f :: proc(x: int) -> int --- } }\n",
		"package main\nmain :: proc() { foreign { @(link_name = \"native_x\") x: int; @(link_prefix = \"p\") y: ^int } }\n",
		"package main\nmain :: proc() { foreign { @(a = (1 + 2), b = true) @(c = foo(1, 2)) f :: proc() ---; ; } }\n",
	}
	for text in cases {
		fixture: Unit_Fixture
		if !make_unit(t, text, &fixture) {source.destroy_snapshot(&fixture.snapshot); continue}
		if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {source.destroy_snapshot(&fixture.snapshot); continue}
		token_count := 0
		for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
		workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
		if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {source.destroy_snapshot(&fixture.snapshot); continue}
		found := false
		for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
			if outcome.entry != .Foreign_Body {continue}
			found = true
			file_nodes, local_nodes: [1024]syntax.Node
			file_messages, local_messages: [64]diagnostic.Message
			file, file_error := parser.parse_foreign_body(fixture.snapshot, fixture.tokens[:token_count], outcome.tokens, workspace, false, .File, file_nodes[:], file_messages[:])
			local, local_error := parser.parse_foreign_body(fixture.snapshot, fixture.tokens[:token_count], outcome.tokens, workspace, false, .Procedure, local_nodes[:], local_messages[:])
			if !testing.expect(t, file_error == .None && local_error == .None && !file.has_errors && !local.has_errors && file.diagnostic_count == 0 && local.diagnostic_count == 0, text) {continue}
			if testing.expect_value(t, file.node_count, local.node_count) {
				for i in 0..<file.node_count {testing.expect_value(t, file_nodes[i], local_nodes[i])}
			}
			testing.expect_value(t, file.body, local.body)
			testing.expect_value(t, file.region_count, local.region_count)
		}
		testing.expect(t, found, text)
		parser.destroy_expression_workspace(&workspace)
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
parsed_unit_does_not_reuse_procedure_scope_foreign_bodies_as_file_scope :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nmain :: proc() { foreign { x: int } }\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	token_count := 0
	for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
	workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	found_body := false
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		found_body = true
		_, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens)
		testing.expect(t, !found)
		region, local_found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens, .Procedure)
		if !testing.expect(t, local_found) {continue}
		buffers: [1][]syntax.Node
		state := Check_State{snapshot = fixture.snapshot, tokens = fixture.tokens[:token_count], workspace = workspace, allocator = context.allocator}
		state.select.bufs = buffers[:]
		old_nodes, old_root, old_ok := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
		if testing.expect(t, old_ok && old_root == region.root && len(old_nodes) == len(region.nodes) && state.select.bufs[0] != nil) {
			for i in 0..<len(old_nodes) {testing.expect_value(t, old_nodes[i], region.nodes[i])}
		}
		delete(state.select.bufs[0], context.allocator)
		state.select.bufs[0] = nil
		state.select.buf_count = 0
		state.parsed = unit
		nodes, root, reused := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
		testing.expect(t, reused && root == region.root && len(nodes) == len(region.nodes) && &nodes[0] == &region.nodes[0])
		testing.expect_value(t, state.select.buf_count, 1)
		testing.expect(t, state.select.bufs[0] == nil)
		state.select.buf_count = 0
		state.workspace = nil
		_, _, missing_workspace := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
		testing.expect(t, !missing_workspace)
		short, short_error := parser.create_expression_workspace(1, context.allocator)
		if testing.expect_value(t, short_error, parser.Expression_Error.None) {
			state.workspace = short
			_, _, insufficient_workspace := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
			testing.expect(t, !insufficient_workspace)
			parser.destroy_expression_workspace(&short)
		}
	}
	testing.expect(t, found_body)
}

@(test)
parsed_unit_reuses_attributed_local_foreign_declarations :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nmain :: proc() { foreign { @(link_name = \"native_x\") x: int; @(link_name = \"native_f\") f :: proc() --- } }\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	token_count := 0
	for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
	workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	found_body := false
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		found_body = true
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens, .Procedure)
		if !testing.expect(t, found) {continue}
		buffers: [1][]syntax.Node
		state := Check_State{snapshot = fixture.snapshot, tokens = fixture.tokens[:token_count], workspace = workspace, allocator = context.allocator}
		state.select.bufs = buffers[:]
		old, old_root, old_ok := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
		if testing.expect(t, old_ok && old_root == region.root && len(old) == len(region.nodes) && state.select.bufs[0] != nil) {
			for i in 0..<len(old) {testing.expect_value(t, old[i], region.nodes[i])}
		}
		delete(state.select.bufs[0], context.allocator)
		state.select.bufs[0] = nil
		state.select.buf_count = 0
		state.parsed = unit
		borrowed, root, reused := check_consume_foreign_body(&state, int(outcome.tokens.start), int(outcome.tokens.end) - 1, .Procedure)
		testing.expect(t, reused && root == region.root && len(borrowed) == len(region.nodes) && &borrowed[0] == &region.nodes[0])
		testing.expect_value(t, state.select.buf_count, 1)
		testing.expect(t, state.select.bufs[0] == nil)
	}
	testing.expect(t, found_body)
}

@(test)
parsed_unit_keeps_non_direct_and_warning_foreign_bodies_on_fallback :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nmain :: proc() { foreign { when true { x: int } } }\n",
		"package main\nmain :: proc() { foreign { x: struct #align 16 {value: u8} } }\n",
	}
	for text in cases {
		unit, ok := create_parsed_unit(context.allocator)
		if !testing.expect(t, ok) {continue}
		fixture: Unit_Fixture
		if make_unit(t, text, &fixture, parsed = unit) && testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {
			found_body := false
			for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
				if outcome.entry != .Foreign_Body {continue}
				found_body = true
				_, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens, .Procedure)
				testing.expect(t, !found, text)
			}
			testing.expect(t, found_body)
		}
		destroy_parsed_unit(&unit)
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
local_foreign_type_subtrees_match_standalone_parsing :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nmain :: proc() { foreign { a: int; b: ^int; c: [2]int; d: struct{x:int}; e: proc(x:int)->int; f: matrix[2,2]int; g: map[int]int; h :: proc(x: ^int, y: []u8) -> int ---; @(link_name = \"native_x\") x: ^int; @(link_name = \"native_y\") y :: proc(x: int) -> int --- } }\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	token_count := 0
	for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
	workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	view, view_error := source.view(fixture.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	state := Check_State{snapshot = fixture.snapshot, tokens = fixture.tokens[:token_count], text = view.text}
	checked := 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens, .Procedure)
		if !testing.expect(t, found && region.diagnostics == 0) {continue}
		for node, i in region.nodes {
			if node.kind != .Foreign_Value_Declaration {continue}
			id := syntax.Node_ID(i + 1)
			shape, kind, shaped := check_classify_foreign_value(&state, region.nodes, id)
			if !shaped || (kind != .Var && kind != .Proc_Sig) {continue}
			root, needed, reused := parsed_foreign_type(unit, region.nodes, id, shape.type_range, kind == .Proc_Sig)
			if !testing.expect(t, reused, shape.name) {continue}
			nodes: [1024]syntax.Node
			messages: [8]diagnostic.Message
			parsed, parse_error := parser.parse_type(fixture.snapshot, fixture.tokens[:token_count], shape.type_range, workspace, false, nodes[:], messages[:])
			if !testing.expect(t, parse_error == .None && !parsed.has_errors && parsed.diagnostic_count == 0 && parsed.type_node != 0, shape.name) {continue}
			testing.expect_value(t, needed, parsed.node_count)
			testing.expect(t, parsed_subtrees_equal(region.nodes, root, nodes[:parsed.node_count], parsed.type_node, 0), shape.name)
			scratch_nodes: [1024]syntax.Node
			state.parsed = unit
			state.workspace = workspace
			state.nodes = scratch_nodes[:]
			scratch_nodes[0].kind = .Invalid
			reused_nodes, reused_root, cached := check_foreign_parse_type(&state, shape.type_range, region.nodes, id, kind == .Proc_Sig)
			if testing.expect(t, cached, shape.name) {
				testing.expect_value(t, reused_root, root)
				testing.expect(t, len(reused_nodes) == len(region.nodes) && &reused_nodes[0] == &region.nodes[0])
				testing.expect_value(t, scratch_nodes[0].kind, syntax.Kind.Invalid)
			}
			state.nodes = scratch_nodes[:needed - 1]
			_, _, insufficient := check_foreign_parse_type(&state, shape.type_range, region.nodes, id, kind == .Proc_Sig)
			testing.expect(t, !insufficient, shape.name)
			state.nodes = scratch_nodes[:]
			state.workspace = nil
			_, _, missing_workspace := check_foreign_parse_type(&state, shape.type_range, region.nodes, id, kind == .Proc_Sig)
			testing.expect(t, !missing_workspace, shape.name)
			checked += 1
		}
	}
	testing.expect_value(t, checked, 10)
}

@(test)
foreign_variable_types_retain_standalone_tree_and_capacity :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nforeign { a: int; b: ^int; c: [2]int; d: struct{x:int}; e: proc(x:int)->int; f: matrix[2,2]int; g: map[int]int; h :: proc() --- }\nmain :: proc() {}\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	token_count := 0
	for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
	if !testing.expect(t, token_count > 0) {return}
	workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	view, view_error := source.view(fixture.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	state := Check_State{snapshot = fixture.snapshot, tokens = fixture.tokens[:token_count], text = view.text}
	checked := 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens)
		if !testing.expect(t, found && region.diagnostics == 0) {continue}
		copy_nodes: [1024]syntax.Node
		copy(copy_nodes[:], region.nodes)
		for node, i in region.nodes {
			if node.kind != .Foreign_Value_Declaration {continue}
			id := syntax.Node_ID(i + 1)
			shape, kind, shaped := check_classify_foreign_value(&state, region.nodes, id)
			if !shaped {continue}
			root, needed, reused := parsed_foreign_type(unit, region.nodes, id, shape.type_range, false)
			_, _, copied := parsed_foreign_type(unit, copy_nodes[:len(region.nodes)], id, shape.type_range, false)
			testing.expect(t, !copied)
			if kind == .Proc_Sig {testing.expect(t, !reused); continue}
			if kind != .Var || !testing.expect(t, reused) {continue}
			nodes: [1024]syntax.Node
			messages: [8]diagnostic.Message
			parsed, parse_error := parser.parse_type(fixture.snapshot, fixture.tokens[:token_count], shape.type_range, workspace, false, nodes[:], messages[:])
			if !testing.expect(t, parse_error == .None && !parsed.has_errors && parsed.diagnostic_count == 0 && parsed.type_node != 0) {continue}
			testing.expect_value(t, needed, parsed.node_count)
			testing.expect(t, parsed_subtrees_equal(region.nodes, root, nodes[:parsed.node_count], parsed.type_node, 0), shape.name)
			checked += 1
		}
	}
	testing.expect_value(t, checked, 7)
}

@(test)
foreign_signature_types_retain_standalone_tree_and_capacity :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nforeign { a :: proc() ---; b :: proc(x: int) -> int ---; c :: proc \"c\"(a: ^int, b: []u8) ---; d :: proc(x: [2]int, y: proc(int)) -> (int, bool) ---; e :: proc(#by_ptr p: int, n: int = 1) ---; f :: proc \"stdcall\"(int) --- }\nmain :: proc() {}\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	token_count := 0
	for token, i in fixture.tokens {if token.kind == .EOF {token_count = i + 1; break}}
	if !testing.expect(t, token_count > 0) {return}
	workspace, workspace_error := parser.create_expression_workspace(token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	view, view_error := source.view(fixture.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	state := Check_State{snapshot = fixture.snapshot, tokens = fixture.tokens[:token_count], text = view.text}
	checked := 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens)
		if !testing.expect(t, found && region.diagnostics == 0) {continue}
		copy_nodes: [1024]syntax.Node
		copy(copy_nodes[:], region.nodes)
		for node, i in region.nodes {
			if node.kind != .Foreign_Value_Declaration {continue}
			id := syntax.Node_ID(i + 1)
			shape, kind, shaped := check_classify_foreign_value(&state, region.nodes, id)
			if !shaped || kind != .Proc_Sig {continue}
			root, needed, reused := parsed_foreign_type(unit, region.nodes, id, shape.type_range, true)
			_, _, copied := parsed_foreign_type(unit, copy_nodes[:len(region.nodes)], id, shape.type_range, true)
			testing.expect(t, !copied)
			if !testing.expect(t, reused) {continue}
			nodes: [1024]syntax.Node
			messages: [8]diagnostic.Message
			parsed, parse_error := parser.parse_type(fixture.snapshot, fixture.tokens[:token_count], shape.type_range, workspace, false, nodes[:], messages[:])
			if !testing.expect(t, parse_error == .None && !parsed.has_errors && parsed.diagnostic_count == 0 && parsed.type_node != 0) {continue}
			testing.expect_value(t, needed, parsed.node_count)
			testing.expect(t, parsed_subtrees_equal(region.nodes, root, nodes[:parsed.node_count], parsed.type_node, 0), shape.name)
			scratch_nodes: [1024]syntax.Node
			state.parsed = unit
			state.workspace = workspace
			state.nodes = scratch_nodes[:]
			reused_nodes, reused_root, cached := check_foreign_parse_type(&state, shape.type_range, region.nodes, id)
			if testing.expect(t, cached) {
				testing.expect_value(t, reused_root, root)
				testing.expect(t, len(reused_nodes) == len(region.nodes) && &reused_nodes[0] == &region.nodes[0])
				testing.expect(t, parsed_subtrees_equal(reused_nodes, reused_root, nodes[:parsed.node_count], parsed.type_node, 0))
			}
			state.nodes = scratch_nodes[:1]
			_, _, insufficient := check_foreign_parse_type(&state, shape.type_range, region.nodes, id)
			testing.expect(t, !insufficient)
			state.nodes = scratch_nodes[:]
			state.workspace = nil
			_, _, missing_workspace := check_foreign_parse_type(&state, shape.type_range, region.nodes, id)
			testing.expect(t, !missing_workspace)
			checked += 1
		}
	}
	testing.expect_value(t, checked, 6)
}

@(test)
foreign_type_reuse_excludes_warning_bearing_bodies :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nforeign { x: struct #align 16 {value: u8}; f :: proc(x: int) --- }\nmain :: proc() {}\n"
	if !make_unit(t, text, &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	view, view_error := source.view(fixture.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	state := Check_State{snapshot = fixture.snapshot, text = view.text, tokens = fixture.tokens[:]}
	checked := 0
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Foreign_Body {continue}
		region, found := parsed_unit_region(unit, .Foreign_Body, outcome.tokens)
		if !testing.expect(t, found && region.diagnostics > 0) {continue}
		for node, i in region.nodes {
			if node.kind != .Foreign_Value_Declaration {continue}
			id := syntax.Node_ID(i + 1)
			shape, kind, shaped := check_classify_foreign_value(&state, region.nodes, id)
			if !shaped || (kind != .Var && kind != .Proc_Sig) {continue}
			_, _, reused := parsed_foreign_type(unit, region.nodes, id, shape.type_range, kind == .Proc_Sig)
			testing.expect(t, !reused)
			checked += 1
		}
	}
	testing.expect_value(t, checked, 2)
}

@(test)
parsed_unit_does_not_authorize_an_incomplete_discharge :: proc(t: ^testing.T) {
	parsed, created := create_parsed_unit(context.allocator)
	if !testing.expect(t, created) {return}
	defer destroy_parsed_unit(&parsed)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nif ready {}\n", &fixture, parsed = parsed) {return}
	testing.expect(t, !fixture.result.complete)
	count := 0
	for token, i in fixture.tokens {
		if token.kind == .EOF {count = i + 1; break}
	}
	if count > 0 {testing.expect(t, !parsed_unit_matches(parsed, fixture.snapshot, fixture.tokens[:count]))}
}

@(test)
parsed_unit_preserves_expression_warning_policy :: proc(t: ^testing.T) {
	unit, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return}
	defer destroy_parsed_unit(&unit)
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nS :: struct #align 16 {x: u8}\n", &fixture, parsed = unit) {return}
	if !testing.expect(t, fixture.result.complete && !fixture.result.has_errors) {return}
	found_warning := false
	for outcome in fixture.outcomes[:fixture.result.regions_discharged] {
		if outcome.entry != .Expression || outcome.diagnostic_count == 0 {continue}
		found_warning = true
		scratch: [512]syntax.Node
		state := Check_State{parsed = unit, nodes = scratch[:]}
		_, clean := check_clean_parse(&state, outcome.tokens)
		testing.expect(t, clean)
		_, selected := check_select_parse(&state, outcome.tokens)
		testing.expect(t, !selected)
	}
	testing.expect(t, found_warning)
}

@(test)
parsed_unit_releases_owned_regions :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	context.allocator = mem.tracking_allocator(&tracker)
	for text in ([?]string{
		"package main\nvalue :: 1 + 2\nmain :: proc() { _ = value }\n",
		"package main\nforeign { x: int; f :: proc() --- }\nmain :: proc() {}\n",
		"package main\nvalue :: 1\nbad :: ;\n",
	}) {
		parsed, created := create_parsed_unit(context.allocator)
		if !testing.expect(t, created) {return}
		fixture: Unit_Fixture
		ok := make_unit(t, text, &fixture, parsed = parsed)
		destroy_parsed_unit(&parsed)
		source.destroy_snapshot(&fixture.snapshot)
		if !testing.expect(t, ok) {return}
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}
