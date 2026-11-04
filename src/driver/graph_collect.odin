package driver

import "../literal"
import "../semantic"
import "../source"
import "../syntax"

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
