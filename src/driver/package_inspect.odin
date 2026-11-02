package driver

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
inspect_file :: proc(bundle: ^Check_Bundle, file: Package_File, config: Build_Config, messages: []diagnostic.Message) -> (int, bool) {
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
	files := [1]Package_File{file}
	selections: [1]File_Selection
	tag_capacity := 0
	for node in file.nodes {
		if node.kind == .File_Tag {tag_capacity += int(node.span.end - node.span.start) + 128}
	}
	if tag_capacity > 0 {
		bundle.tag_pool = make([]u8, tag_capacity, bundle.allocator)
		if bundle.tag_pool == nil {return 0, false}
	}
	selection := select_package_files(files[:], config, selections[:], messages, bundle.tag_pool)
	if selection.capacity_exceeded {return 0, false}
	if !selections[0].selected {
		bundle.excluded = true
		return selection.diagnostics, true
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
	result := inspect_package_file(file, bundle.imports, messages[selection.diagnostics:], bundle.import_pool)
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
	return selection.diagnostics + result.diagnostics, true
}
