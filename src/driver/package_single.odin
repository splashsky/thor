package driver

import "../source"
import "../syntax"

// Establishes only the written entry and file-selection facts; parsing and
// semantic checking remain separate obligations.
@(require_results)
single_file_package_proven :: proc(file: Package_File, suffix: string) -> bool {
	if suffix == "" || len(file.path) <= len(suffix) || file.path[len(file.path) - len(suffix):] != suffix {
		return false
	}
	base := 0
	for i in 0..<len(file.path) {
		if file.path[i] == '/' || file.path[i] == '\\' {base = i + 1}
	}
	if base >= len(file.path) - len(suffix) || file.path[base] == '.' {return false}
	for i in base..<len(file.path) - len(suffix) {
		if file.path[i] == '_' {return false}
	}
	if file.upstream_has_errors || file.outline.has_errors || file.outline.node_count <= 0 || file.outline.node_count > len(file.nodes) {
		return false
	}
	if syntax.validate_tokens(file.snapshot, file.tokens) != .None {return false}
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false}
	for token in file.tokens {
		#partial switch token.kind {
		case .File_Tag, .Hash, .Dollar, .Kw_Bit_Set, .Kw_Using, .Kw_Import, .Kw_Foreign:
			return false
		}
	}
	nodes := file.nodes[:file.outline.node_count]
	if nodes[0].kind != .File {return false}
	for node, i in nodes {
		if node.kind != .Value_Declaration || node.parent != 1 {continue}
		name, value: syntax.Node
		names, values := 0, 0
		for child in nodes {
			if child.parent != syntax.Node_ID(i + 1) {continue}
			#partial switch child.kind {
			case .Name:
				name = child
				names += 1
			case .Value_Region:
				value = child
				values += 1
			}
		}
		if names != 1 || values != 1 || name.span.end > u64(len(view.text)) || name.span.start > name.span.end {continue}
		if view.text[name.span.start:name.span.end] != "main" {continue}
		at, start, end := int(name.tokens.end), int(value.tokens.start), int(value.tokens.end)
		if at + 2 != start || start + 4 > end || end > len(file.tokens) {continue}
		if file.tokens[at].kind != .Colon || file.tokens[at + 1].kind != .Colon {continue}
		if file.tokens[start].kind == .Kw_Proc && file.tokens[start + 1].kind == .Open_Paren && file.tokens[start + 2].kind == .Close_Paren && file.tokens[start + 3].kind == .Open_Brace {
			return true
		}
	}
	return false
}
