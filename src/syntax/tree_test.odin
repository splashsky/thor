package syntax

import "../source"
import "../lexer"
import "core:mem"
import "core:testing"

@(private="package")
tree_fixture :: proc() -> ([4]Token, [5]Node) {
	tokens := [4]Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Semicolon, span = {1, 3, 3}, origin = 3, synthetic = true},
		{kind = .EOF, span = {1, 3, 3}, origin = 3},
	}
	nodes := [5]Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 3}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 2, 3}, tokens = {1, 2}},
		{kind = .Region, parent = 1, span = {1, 3, 3}, tokens = {2, 3}},
	}
	return tokens, nodes
}

@(test)
trees_own_copies_and_publish_values_without_allocating :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a b", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	tokens, nodes := tree_fixture()
	tree, error := create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		source.destroy_snapshot(&snapshot)
		return
	}
	defer destroy_tree(&tree)
	source.destroy_snapshot(&snapshot)
	tokens[0].kind = .Invalid
	nodes[2].kind = .Invalid
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	value, node_error := node(tree, 3)
	lexeme, token_error := token(tree, 0)
	first, first_error := first_child(tree, 1)
	child, child_error := first_child(tree, 2)
	next, next_error := next_sibling(tree, 2)
	last, last_error := next_sibling(tree, 5)
	leaf, leaf_error := first_child(tree, 3)
	context.allocator = previous
	for query_error in ([?]Error{node_error, token_error, first_error, child_error, next_error, last_error, leaf_error}) {
		testing.expect_value(t, query_error, Error.None)
	}
	testing.expect_value(t, value.kind, Kind.Name)
	testing.expect_value(t, lexeme.kind, lexer.Kind.Identifier)
	testing.expect_value(t, first, Node_ID(2))
	testing.expect_value(t, child, Node_ID(3))
	testing.expect_value(t, next, Node_ID(5))
	testing.expect_value(t, last, Node_ID(0))
	testing.expect_value(t, leaf, Node_ID(0))
	value.kind = .Invalid
	again, _ := node(tree, 3)
	testing.expect_value(t, again.kind, Kind.Name)
	_, invalid_node := node(tree, 0)
	_, outside_node := node(tree, 6)
	_, outside_token := token(tree, 4)
	testing.expect_value(t, invalid_node, Error.Invalid_Node)
	testing.expect_value(t, outside_node, Error.Invalid_Node)
	testing.expect_value(t, outside_token, Error.Invalid_Token)
}

@(test)
invalid_tree_topology_and_source_ranges_are_rejected :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a b", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens, original := tree_fixture()
	for example in 0..<10 {
		nodes := original
		switch example {
		case 0: nodes[0].parent = 1
		case 1: nodes[0].tokens.end = 3
		case 2: nodes[2].parent = 3
		case 3: nodes[2].parent = 0
		case 4: nodes[3].tokens = {0, 1}; nodes[3].span = {1, 0, 1}
		case 5: nodes[4].parent = 3
		case 6: nodes[2].span.end = 2
		case 7: nodes[2].kind = .File
		case 8: nodes[2].tokens.end = max(Token_Index)
		case 9: nodes[2].kind = Kind(-1)
		}
		tree, error := create_tree(snapshot, tokens[:], nodes[:], mem.panic_allocator())
		testing.expect_value(t, error, Error.Invalid_Nodes)
		testing.expect(t, tree == nil)
	}
	_, no_nodes := create_tree(snapshot, tokens[:], nil, mem.panic_allocator())
	testing.expect_value(t, no_nodes, Error.Invalid_Nodes)
}

@(test)
normalized_token_validation_rejects_forged_boundaries :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a b", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	original, _ := tree_fixture()
	for example in 0..<10 {
		tokens := original
		switch example {
		case 0: tokens[0].span.file = 2
		case 1: tokens[1].span.start = 0
		case 2: tokens[1].kind = .Whitespace
		case 3: tokens[1].kind = .Backslash
		case 4: tokens[1].synthetic = true
		case 5: tokens[2].span.end = 4
		case 6: tokens[3].synthetic = true
		case 7: tokens[3].span.start = 2
		case 8: tokens[0].kind = .EOF
		case 9: tokens[2].origin = 1
		}
		testing.expect_value(t, validate_tokens(snapshot, tokens[:]), Error.Invalid_Tokens)
	}
	testing.expect_value(t, validate_tokens(snapshot, original[:3]), Error.Invalid_Tokens)
	testing.expect_value(t, validate_tokens(snapshot, nil), Error.Invalid_Tokens)
	testing.expect_value(t, validate_tokens(nil, original[:]), Error.Invalid_Source)
}

@(private="package")
Tree_Allocation_Probe :: struct {
	backing: mem.Allocator,
	calls, fail_at, outstanding: int,
	silent: bool,
}

@(private="package")
tree_probe_allocate :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, location := #caller_location) -> ([]u8, mem.Allocator_Error) {
	probe := (^Tree_Allocation_Probe)(data)
	allocating := mode == .Alloc || mode == .Alloc_Non_Zeroed
	if allocating {
		probe.calls += 1
		if probe.calls == probe.fail_at {
			return nil, nil if probe.silent else mem.Allocator_Error.Out_Of_Memory
		}
	}
	result, error := probe.backing.procedure(probe.backing.data, mode, size, alignment, old_memory, old_size, location)
	if allocating && raw_data(result) != nil {
		probe.outstanding += 1
	} else if mode == .Free && old_memory != nil && error == nil {
		probe.outstanding -= 1
	}
	return result, error
}

@(test)
tree_allocation_failures_unwind_every_owned_buffer :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "a b", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens, nodes := tree_fixture()
	for silent in ([?]bool{false, true}) {
		for fail_at in 1..=4 {
			probe := Tree_Allocation_Probe{backing = context.allocator, fail_at = fail_at, silent = silent}
			allocator := mem.Allocator{procedure = tree_probe_allocate, data = &probe}
			tree, error := create_tree(snapshot, tokens[:], nodes[:], allocator)
			testing.expect_value(t, error, Error.Allocation_Failed)
			testing.expect(t, tree == nil)
			testing.expect_value(t, probe.outstanding, 0)
		}
	}
	probe := Tree_Allocation_Probe{backing = context.allocator}
	allocator := mem.Allocator{procedure = tree_probe_allocate, data = &probe}
	tree, error := create_tree(snapshot, tokens[:], nodes[:], allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, probe.outstanding, 4)
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	destroy_tree(&tree)
	context.allocator = previous
	testing.expect_value(t, probe.outstanding, 0)
	testing.expect(t, tree == nil)
	destroy_tree(&tree)
	destroy_tree(nil)
	_, no_allocator := create_tree(snapshot, tokens[:], nodes[:], {})
	testing.expect_value(t, no_allocator, Error.Invalid_Allocator)
}

@(test)
empty_source_and_invalid_queries_have_explicit_results :: proc(t: ^testing.T) {
	snapshot, creation_error := source.create_snapshot(1, "input", "", context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]Token{{kind = .EOF, span = {1, 0, 0}}}
	nodes := [?]Node{{kind = .File, span = {1, 0, 0}, tokens = {0, 1}}}
	tree, error := create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	defer destroy_tree(&tree)
	child, child_error := first_child(tree, 1)
	testing.expect_value(t, child_error, Error.None)
	testing.expect_value(t, child, Node_ID(0))
	_, nil_node := node(nil, 1)
	_, nil_token := token(nil, 0)
	_, nil_child := first_child(nil, 1)
	_, nil_sibling := next_sibling(nil, 1)
	for query_error in ([?]Error{nil_node, nil_token, nil_child, nil_sibling}) {
		testing.expect_value(t, query_error, Error.Invalid_Tree)
	}
}
