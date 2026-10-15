package syntax

import "../source"
import "../lexer"
import "core:mem"

@(private="package")
Links :: struct {
	first, last, next: Node_ID,
}

@(private="package")
Tree_Data :: struct {
	allocator: mem.Allocator,
	tokens: []Token,
	nodes: []Node,
	links: []Links,
}

@(require_results)
validate_tokens :: proc "contextless" (snapshot: source.Snapshot, tokens: []Token) -> Error {
	view, source_error := source.view(snapshot)
	if source_error != .None {
		return .Invalid_Source
	}
	if len(tokens) == 0 || u64(len(tokens)) > u64(max(u32)) {
		return .Invalid_Tokens
	}
	end: u64
	origin: lexer.Token_Index
	for token, i in tokens {
		if token.kind > .Backslash || source.validate_span(snapshot, token.span) != .None || token.span.start < end || (i > 0 && token.origin < origin) {
			return .Invalid_Tokens
		}
		if token.kind == .EOF {
			if i != len(tokens) - 1 || token.span.start != u64(len(view.text)) || token.span.end != token.span.start || token.synthetic {
				return .Invalid_Tokens
			}
		} else if i == len(tokens) - 1 || (lexer.is_trivia(token.kind) && token.kind != .File_Tag) || token.kind == .Backslash {
			return .Invalid_Tokens
		}
		if token.synthetic {
			if token.kind != .Semicolon || token.span.start != token.span.end {
				return .Invalid_Tokens
			}
		} else if token.kind != .EOF && token.span.start == token.span.end {
			return .Invalid_Tokens
		}
		end = token.span.end
		origin = token.origin
	}
	return .None
}

@(private="package", require_results)
validate_nodes :: proc "contextless" (snapshot: source.Snapshot, tokens: []Token, nodes: []Node) -> Error {
	if len(nodes) == 0 {
		return .Invalid_Nodes
	}
	if u64(len(nodes)) > u64(max(u32)) || len(nodes) > max(int) / size_of(Node) || len(nodes) > max(int) / size_of(Links) || len(tokens) > max(int) / size_of(Token) {
		return .Too_Large
	}
	view, _ := source.view(snapshot)
	for node, i in nodes {
		if node.kind < .File || node.kind > .Invalid || source.validate_span(snapshot, node.span) != .None || node.tokens.start > node.tokens.end || u64(node.tokens.end) > u64(len(tokens)) {
			return .Invalid_Nodes
		}
		if i == 0 {
			if node.kind != .File || node.parent != 0 || node.span != (source.Span{view.file, 0, u64(len(view.text))}) || node.tokens != (Token_Range{0, Token_Index(len(tokens))}) {
				return .Invalid_Nodes
			}
			continue
		}
		if node.kind == .File || node.parent == 0 || u64(node.parent) > u64(i) || u64(node.tokens.end) >= u64(len(tokens)) {
			return .Invalid_Nodes
		}
		parent := nodes[int(node.parent) - 1]
		if node.tokens.start < parent.tokens.start || node.tokens.end > parent.tokens.end || node.span.start < parent.span.start || node.span.end > parent.span.end {
			return .Invalid_Nodes
		}
		span := tokens[int(node.tokens.start)].span
		span.end = span.start
		if node.tokens.start < node.tokens.end {
			span.end = tokens[int(node.tokens.end) - 1].span.end
		}
		if node.span != span {
			return .Invalid_Nodes
		}
		previous := Node_ID(i)
		for previous != node.parent {
			closed := nodes[int(previous) - 1]
			if closed.tokens.end > node.tokens.start || closed.span.end > node.span.start {
				return .Invalid_Nodes
			}
			previous = closed.parent
			if previous == 0 {
				return .Invalid_Nodes
			}
		}
	}
	return .None
}

@(require_results)
create_tree :: proc(snapshot: source.Snapshot, tokens: []Token, nodes: []Node, allocator: mem.Allocator) -> (Tree, Error) {
	if error := validate_tokens(snapshot, tokens); error != .None {
		return nil, error
	}
	if error := validate_nodes(snapshot, tokens, nodes); error != .None {
		return nil, error
	}
	if allocator.procedure == nil {
		return nil, .Invalid_Allocator
	}
	data, data_error := new(Tree_Data, allocator)
	if data_error != nil || data == nil {
		return nil, .Allocation_Failed
	}
	data.allocator = allocator
	tree := Tree(data)
	succeeded := false
	defer if !succeeded {
		destroy_tree(&tree)
	}
	owned_tokens, token_error := make([]Token, len(tokens), allocator)
	if token_error != nil || len(owned_tokens) != len(tokens) {
		return nil, .Allocation_Failed
	}
	data.tokens = owned_tokens
	owned_nodes, node_error := make([]Node, len(nodes), allocator)
	if node_error != nil || len(owned_nodes) != len(nodes) {
		return nil, .Allocation_Failed
	}
	data.nodes = owned_nodes
	links, link_error := make([]Links, len(nodes), allocator)
	if link_error != nil || len(links) != len(nodes) {
		return nil, .Allocation_Failed
	}
	data.links = links
	copy(owned_tokens, tokens)
	copy(owned_nodes, nodes)
	for node, i in nodes[1:] {
		id := Node_ID(i + 2)
		parent := &links[int(node.parent) - 1]
		if parent.first == 0 {
			parent.first = id
		} else {
			links[int(parent.last) - 1].next = id
		}
		parent.last = id
	}
	succeeded = true
	return tree, .None
}

destroy_tree :: proc(tree: ^Tree) {
	if tree == nil || tree^ == nil {
		return
	}
	data := (^Tree_Data)(tree^)
	allocator := data.allocator
	delete(data.tokens, allocator)
	delete(data.nodes, allocator)
	delete(data.links, allocator)
	free(data, allocator)
	tree^ = nil
}

@(require_results)
node :: proc "contextless" (tree: Tree, id: Node_ID) -> (Node, Error) {
	if tree == nil {
		return {}, .Invalid_Tree
	}
	data := (^Tree_Data)(tree)
	if id == 0 || u64(id) > u64(len(data.nodes)) {
		return {}, .Invalid_Node
	}
	return data.nodes[int(id) - 1], .None
}

@(require_results)
token :: proc "contextless" (tree: Tree, index: Token_Index) -> (Token, Error) {
	if tree == nil {
		return {}, .Invalid_Tree
	}
	data := (^Tree_Data)(tree)
	if u64(index) >= u64(len(data.tokens)) {
		return {}, .Invalid_Token
	}
	return data.tokens[int(index)], .None
}

@(require_results)
first_child :: proc "contextless" (tree: Tree, id: Node_ID) -> (Node_ID, Error) {
	if _, error := node(tree, id); error != .None {
		return 0, error
	}
	return (^Tree_Data)(tree).links[int(id) - 1].first, .None
}

@(require_results)
next_sibling :: proc "contextless" (tree: Tree, id: Node_ID) -> (Node_ID, Error) {
	if _, error := node(tree, id); error != .None {
		return 0, error
	}
	return (^Tree_Data)(tree).links[int(id) - 1].next, .None
}
