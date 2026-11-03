package driver

import "core:mem"

import "../diagnostic"
import "../lexer"
import "../parser"
import "../source"
import "../syntax"

@(private="package")
Tag_Context :: struct {
	allocator: mem.Allocator,
	config: Build_Config,
	selection: File_Selection,
	messages: []diagnostic.Message,
	pool: []u8,
}

@(private="package")
free_tag_context :: proc(ctx: ^Tag_Context) {
	if ctx.messages != nil {delete(ctx.messages, ctx.allocator)}
	if ctx.pool != nil {delete(ctx.pool, ctx.allocator)}
	ctx.messages = nil
	ctx.pool = nil
}

@(private="package", require_results)
inspect_tags :: proc(ptr: rawptr, snapshot: source.Snapshot, raw: []lexer.Token, tokens: []parser.Input_Token, end: int) -> ([]diagnostic.Message, bool, bool) {
	ctx := (^Tag_Context)(ptr)
	free_tag_context(ctx)
	ctx.selection = File_Selection{selected = true}
	count, capacity := 0, 0
	for token in tokens[:end] {
		if token.kind != .File_Tag {continue}
		size := int(token.span.end - token.span.start)
		if size > max(int) - 128 || capacity > max(int) - size - 128 {return nil, false, false}
		capacity += size + 128
		count += 1
	}
	if count == 0 {return nil, true, true}
	nodes := make([]syntax.Node, count, ctx.allocator)
	if nodes == nil {return nil, false, false}
	defer delete(nodes, ctx.allocator)
	ctx.messages = make([]diagnostic.Message, count, ctx.allocator)
	ctx.pool = make([]u8, capacity, ctx.allocator)
	if ctx.messages == nil || ctx.pool == nil {return nil, false, false}
	at := 0
	for token, i in tokens[:end] {
		if token.kind != .File_Tag {continue}
		nodes[at] = syntax.Node{kind = .File_Tag, span = token.span, tokens = {syntax.Token_Index(i), syntax.Token_Index(i + 1)}}
		at += 1
	}
	file := Package_File{snapshot = snapshot, raw = raw, tokens = tokens, nodes = nodes, outline = {node_count = count}}
	files := [1]Package_File{file}
	selections: [1]File_Selection
	result := select_package_files(files[:], ctx.config, selections[:], ctx.messages, ctx.pool)
	if result.capacity_exceeded {return nil, false, false}
	ctx.selection = selections[0]
	return ctx.messages[:result.diagnostics], ctx.selection.selected, true
}

@(private="package", require_results)
inspect_file :: proc(bundle: ^Check_Bundle, file: Package_File, selection: File_Selection, messages: []diagnostic.Message) -> (int, bool) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return 0, false}
	for node, i in file.nodes {
		if node.kind != .Package_Clause {continue}
		bundle.package_span = source.Span{node.span.file, node.span.start, node.span.start}
		for child in file.nodes {
			if child.parent == syntax.Node_ID(i + 1) && child.kind == .Name {
				bundle.package_name_span = source.Span{child.span.file, child.span.start, child.span.start}
				bundle.package_name = view.text[child.span.start:child.span.end]
				break
			}
		}
	}
	if !selection.selected {
		bundle.excluded = true
		return 0, true
	}
	import_count := 0
	for node in file.nodes {
		if node.kind == .Import_Declaration {import_count += 1}
	}
	if import_count > 0 {
		bundle.imports = make([]Package_Import, import_count, bundle.allocator)
		bundle.import_starts = make([]source.Span, import_count, bundle.allocator)
		bundle.import_pool = make([]u8, len(view.text), bundle.allocator)
		if bundle.imports == nil || bundle.import_starts == nil || bundle.import_pool == nil {
			return 0, false
		}
	}
	result := inspect_package_file(file, bundle.imports, messages, bundle.import_pool)
	if result.capacity_exceeded {return 0, false}
	bundle.package_name = result.name
	bundle.imports = bundle.imports[:result.imports]
	bundle.import_starts = bundle.import_starts[:result.imports]
	for imp, i in bundle.imports {
		start := source.Span{imp.path_span.file, imp.path_span.start, imp.path_span.start}
		for token in file.tokens {
			if token.span.start >= imp.path_span.start {break}
			if token.kind == .Kw_Import {
				start = source.Span{token.span.file, token.span.start, token.span.start}
			}
		}
		bundle.import_starts[i] = start
	}
	return result.diagnostics, true
}
