package driver

import "../literal"
import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "../target"

@(private="package", require_results)
graph_import_span :: proc(unit: ^Check_Bundle, index: int) -> (source.Span, bool) {
	if unit == nil || index < 0 || index >= len(unit.imports) || index >= len(unit.import_starts) {
		return {}, false
	}
	imp := unit.imports[index]
	if !imp.has_alias {return imp.path_span, true}
	if unit.front_parsed == nil {return {}, false}
	nodes := (^Parsed_Unit_Data)(unit.front_parsed).file_nodes
	for node, i in nodes {
		if node.kind != .Import_Declaration || node.span.file != unit.import_starts[index].file ||
		   node.span.start != unit.import_starts[index].start {continue}
		for child in nodes {
			if child.parent == syntax.Node_ID(i + 1) && child.kind == .Name {return child.span, true}
		}
	}
	return {}, false
}

@(private="package", require_results)
graph_import_implicit_name_supported :: proc(name: string) -> bool {
	if name == "" || name == "_" {return false}
	for c, i in name {
		if !((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' ||
		     (i != 0 && c >= '0' && c <= '9')) {return false}
	}
	return true
}

@(private="package", require_results)
graph_collect_imports :: proc(graph: ^Package_Graph, checker: semantic.Retained_Checker, packages, files: []semantic.Scope_ID) -> (int, semantic.Error) {
	if graph == nil || len(packages) != graph.package_count || len(files) != graph.file_count {
		return 0, .Invalid_Value
	}
	count := 0
	for link in graph.links[:graph.link_count] {
		if link.package_index < 0 || link.package_index >= len(packages) ||
		   link.file_index < 0 || link.file_index >= len(files) {
			return count, .Invalid_Value
		}
		unit := &graph.files[link.file_index].unit
		if link.import_index < 0 || link.import_index >= len(unit.imports) {return count, .Invalid_Value}
		imp := unit.imports[link.import_index]
		name := imp.alias if imp.has_alias else search_last_segment(graph.packages[link.package_index].path)
		if !imp.has_alias && !graph_import_implicit_name_supported(name) {return count, .Uncovered_Construct}
		span, span_ok := graph_import_span(unit, link.import_index)
		if !span_ok {return count, .Invalid_Value}
		_, error := semantic.collect_retained_import(checker, files[link.file_index], packages[link.package_index], name, span)
		if error != .None {return count, error}
		count += 1
	}
	return count, .None
}

@(private="package", require_results)
graph_foreign_literal :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (syntax.Token, bool, semantic.Error) {
	child, child_error := syntax.first_child(tree, declaration)
	if child_error != .None {return {}, false, .Invalid_Value}
	list := syntax.Node_ID(0)
	for child != 0 {
		node, node_error := syntax.node(tree, child)
		if node_error != .None {return {}, false, .Invalid_Value}
		if node.kind == .Name {return {}, false, .None}
		if node.kind == .Foreign_Path_List {
			if list != 0 {return {}, false, .Invalid_Value}
			list = child
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return {}, false, .Invalid_Value}
	}
	if list == 0 {return {}, false, .Invalid_Value}
	list_node, list_error := syntax.node(tree, list)
	if list_error != .None {return {}, false, .Invalid_Value}
	token, token_error := syntax.token(tree, list_node.tokens.start)
	if token_error != .None {return {}, false, .Invalid_Value}
	if token.kind == .Open_Brace {return {}, false, .None}
	expression, expression_error := syntax.first_child(tree, list)
	if expression_error != .None || expression == 0 {return {}, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, expression)
	node, node_error := syntax.node(tree, expression)
	if next_error != .None || node_error != .None {return {}, false, .Invalid_Value}
	if next != 0 || node.kind != .Literal_Expression || node.tokens.end != node.tokens.start + 1 {
		return {}, false, .None
	}
	token, token_error = syntax.token(tree, node.tokens.start)
	if token_error != .None {return {}, false, .Invalid_Value}
	return token, token.kind == .String || token.kind == .Raw_String, .None
}

@(private="package", require_results)
graph_foreign_canonical_path :: proc(graph: ^Package_Graph, path: string) -> (string, bool, semantic.Error) {
	if graph.fs.canonicalize == nil {return "", false, .None}
	capacity := max(256, len(path))
	for {
		buffer := make([]u8, capacity, graph.allocator)
		if len(buffer) != capacity {return "", false, .Allocation_Failed}
		size, error := graph.fs.canonicalize(path, buffer)
		if error == .None {
			if size <= 0 || size > len(buffer) {delete(buffer, graph.allocator); return "", false, .Invalid_Value}
			result := graph_text(graph, []string{string(buffer[:size])})
			delete(buffer, graph.allocator)
			if graph.tool_failure {return "", false, .Allocation_Failed}
			return result, true, .None
		}
		delete(buffer, graph.allocator)
		if error != .Too_Large {return "", false, .None}
		if capacity > max(int) / 2 {return "", false, .Too_Large}
		capacity *= 2
	}
}

@(private="package", require_results)
graph_foreign_resolved_path :: proc(graph: ^Package_Graph, file_index: int, decoded: string) -> (string, bool, semantic.Error) {
	if decoded == "" || decoded[0] == ' ' || decoded[len(decoded)-1] == ' ' || search_is_absolute(decoded) {
		return "", false, .None
	}
	for c in decoded {
		if c == 0 || c > 127 {return "", false, .None}
	}
	head, rest, has_collection := search_split_collection(decoded)
	if !has_collection {rest = decoded}
	if has_collection && head == "system" {
		if !search_rest_valid(rest) {return "", false, .None}
		path := graph_text(graph, []string{rest})
		if graph.tool_failure {return "", false, .Allocation_Failed}
		return path, true, .None
	}
	if has_collection && head == "core" {
		for prefix in ([?]string{"runtime", "intrinsics", "builtin"}) {
			if len(rest) >= len(prefix) && rest[:len(prefix)] == prefix {
				head = "base"
				break
			}
		}
	}
	if rest == "builtin" || rest == "intrinsics" {
		if !has_collection || head != "base" {return "", false, .None}
		path := graph_text(graph, []string{rest})
		if graph.tool_failure {return "", false, .Allocation_Failed}
		return path, true, .None
	}
	lookup := decoded
	if has_collection && head == "base" && decoded[:len("core:")] == "core:" {
		lookup = graph_text(graph, []string{"base:", rest})
		if graph.tool_failure {return "", false, .Allocation_Failed}
	}
	pkg := graph.files[file_index].package_index
	if pkg < 0 || pkg >= graph.package_count {return "", false, .Invalid_Value}
	base := graph.packages[pkg].path
	max_base := len(base)
	for collection in graph.collections[:graph.collection_count] {max_base = max(max_base, len(collection.dir))}
	if len(lookup) >= max(int) - max_base {return "", false, .Too_Large}
	pool := make([]u8, max_base + len(lookup) + 1, graph.allocator)
	if len(pool) != max_base + len(lookup) + 1 {return "", false, .Allocation_Failed}
	defer delete(pool, graph.allocator)
	imports := [?]Package_Import{{path = lookup}}
	resolutions: [1]Search_Resolution
	messages: [1]diagnostic.Message
	summary := resolve_imports(imports[:], 1, base, graph.collections[:graph.collection_count], resolutions[:], messages[:], pool)
	if summary.capacity_exceeded {return "", false, .Invalid_Value}
	if summary.unresolved != 0 || summary.resolved != 1 {return "", false, .None}
	return graph_foreign_canonical_path(graph, resolutions[0].identity)
}

@(private="package", require_results)
graph_resolve_foreign_paths :: proc(graph: ^Package_Graph, file_index: int, tree: syntax.Tree, description: target.Description, output: []semantic.Retained_Foreign_Import_Path) -> (int, semantic.Error) {
	if graph == nil || file_index < 0 || file_index >= graph.file_count ||
	   graph.file_count > len(graph.files) || graph.package_count > len(graph.packages) ||
	   graph.collection_count > len(graph.collections) {return 0, .Invalid_Value}
	if !target.valid_description(description) {return 0, .None}
	unit := &graph.files[file_index].unit
	if unit.front_parsed == nil {return 0, .Invalid_Value}
	view, view_error := source.view(unit.snapshot)
	root, root_error := syntax.node(tree, 1)
	if view_error != .None || root_error != .None || root.kind != .File ||
	   root.span != (source.Span{view.file, 0, u64(len(view.text))}) {return 0, .Invalid_Value}
	nodes := (^Parsed_Unit_Data)(unit.front_parsed).file_nodes
	count := 0
	for node, i in nodes {
		if node.kind != .Foreign_Import_Declaration {continue}
		declaration := syntax.Node_ID(i + 1)
		token, supported, token_error := graph_foreign_literal(tree, declaration)
		if token_error != .None {return count, token_error}
		if !supported {continue}
		if token.span.end < token.span.start || token.span.end > u64(len(view.text)) {return count, .Invalid_Value}
		size := int(token.span.end - token.span.start)
		buffer := make([]u8, size, graph.allocator)
		if len(buffer) != size {return count, .Allocation_Failed}
		decoded, is_text, decode_error := graph_decode_text_literal(unit, token, buffer)
		if decode_error != .None {delete(buffer, graph.allocator); return count, decode_error}
		if !is_text || decoded.byte_count < 0 || decoded.byte_count > len(buffer) {
			delete(buffer, graph.allocator)
			return count, .Invalid_Value
		}
		path, resolved, path_error := graph_foreign_resolved_path(graph, file_index, string(buffer[:decoded.byte_count]))
		delete(buffer, graph.allocator)
		if path_error != .None {return count, path_error}
		if !resolved {continue}
		if count == len(output) {return count, .Exhausted}
		output[count] = {view.file, declaration, path}
		count += 1
	}
	return count, .None
}

@(private="package")
graph_decode_text_literal :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, semantic.Error) {
	bundle := (^Check_Bundle)(user_data)
	if bundle == nil || token.synthetic || int(token.origin) >= bundle.front_raw_count {
		return {}, false, .Invalid_Value
	}
	raw := bundle.front_raw[int(token.origin)]
	if raw.kind != token.kind || raw.span != token.span {
		return {}, false, .Invalid_Value
	}
	#partial switch raw.kind {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String, .Rune:
	case:
		return {}, false, .None
	}
	decoded, error := literal.decode_text(bundle.snapshot, raw, output)
	if error == .Insufficient_Buffer {return {}, true, .Too_Small}
	if error != .None || decoded.has_errors {return {}, false, .Invalid_Value}
	return decoded, true, .None
}

@(private="package")
graph_decode_number_literal :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, semantic.Error) {
	bundle := (^Check_Bundle)(user_data)
	if bundle == nil || token.synthetic || int(token.origin) >= bundle.front_raw_count {
		return {}, false, .Invalid_Value
	}
	raw := bundle.front_raw[int(token.origin)]
	if raw.kind != token.kind || raw.span != token.span {
		return {}, false, .Invalid_Value
	}
	#partial switch raw.kind {
	case .Integer, .Float, .Imaginary:
	case:
		return {}, false, .None
	}
	decoded, error := literal.decode_number(bundle.snapshot, raw, output)
	if error == .Insufficient_Buffer {return {}, true, .Too_Small}
	if error != .None || decoded.has_errors {return {}, false, .Invalid_Value}
	return decoded.number, true, .None
}
