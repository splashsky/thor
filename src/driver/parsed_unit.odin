package driver

import "core:mem"

import "../source"
import "../syntax"
import "../parser"

// An owned set of parsed regions for one source snapshot.
Parsed_Unit :: distinct rawptr

@(private="package")
Parsed_Region :: struct {
	entry: Unit_Entry,
	range: syntax.Token_Range,
	root:  syntax.Node_ID,
	diagnostics: int,
	nodes: []syntax.Node,
	foreign_scope: parser.Foreign_Body_Scope,
}

@(private="package")
Parsed_Unit_Data :: struct {
	allocator: mem.Allocator,
	snapshot: source.Snapshot,
	tokens: ^syntax.Token,
	token_count: int,
	regions: [dynamic]Parsed_Region,
	file_nodes: []syntax.Node,
	started: bool,
	ready: bool,
}

@(require_results)
create_parsed_unit :: proc(allocator: mem.Allocator) -> (Parsed_Unit, bool) {
	if allocator.procedure == nil {return nil, false}
	data, error := new(Parsed_Unit_Data, allocator)
	if error != nil || data == nil {return nil, false}
	data.allocator = allocator
	regions, regions_error := make([dynamic]Parsed_Region, 0, 8, allocator)
	if regions_error != nil {
		delete(regions)
		free(data, allocator)
		return nil, false
	}
	data.regions = regions
	return Parsed_Unit(data), true
}

destroy_parsed_unit :: proc(unit: ^Parsed_Unit) {
	if unit == nil || unit^ == nil {return}
	data := (^Parsed_Unit_Data)(unit^)
	for region in data.regions {delete(region.nodes, data.allocator)}
	if data.file_nodes != nil {delete(data.file_nodes, data.allocator)}
	delete(data.regions)
	free(data, data.allocator)
	unit^ = nil
}

@(private="package", require_results)
parsed_unit_begin :: proc(unit: Parsed_Unit, snapshot: source.Snapshot, tokens: []syntax.Token) -> bool {
	if unit == nil || snapshot == nil || len(tokens) == 0 {return false}
	data := (^Parsed_Unit_Data)(unit)
	if data.started {return false}
	data.started = true
	data.snapshot = snapshot
	data.tokens = &tokens[0]
	data.token_count = len(tokens)
	return true
}

@(private="package", require_results)
parsed_unit_add :: proc(unit: Parsed_Unit, entry: Unit_Entry, range: syntax.Token_Range, root: syntax.Node_ID, diagnostics: int, nodes: []syntax.Node, foreign_scope := parser.Foreign_Body_Scope.File) -> bool {
	if unit == nil {return true}
	if root == 0 || int(root) > len(nodes) {return false}
	data := (^Parsed_Unit_Data)(unit)
	if reserve(&data.regions, len(data.regions) + 1) != nil {return false}
	owned := make([]syntax.Node, len(nodes), data.allocator)
	if owned == nil {return false}
	copy(owned, nodes)
	append(&data.regions, Parsed_Region{entry, range, root, diagnostics, owned, foreign_scope})
	return true
}

@(private="package", require_results)
parsed_unit_matches :: proc(unit: Parsed_Unit, snapshot: source.Snapshot, tokens: []syntax.Token) -> bool {
	if unit == nil || len(tokens) == 0 {return false}
	data := (^Parsed_Unit_Data)(unit)
	return data.ready && data.snapshot == snapshot && data.token_count == len(tokens) && data.tokens == &tokens[0]
}

@(private="package", require_results)
parsed_unit_file :: proc(unit: Parsed_Unit, snapshot: source.Snapshot, tokens: []syntax.Token, nodes: []syntax.Node) -> bool {
	if unit == nil || len(nodes) == 0 || nodes[0].kind != .File {return false}
	data := (^Parsed_Unit_Data)(unit)
	if data.started {return false}
	owned := make([]syntax.Node, len(nodes), data.allocator)
	if owned == nil {return false}
	if !parsed_unit_begin(unit, snapshot, tokens) {
		delete(owned, data.allocator)
		return false
	}
	copy(owned, nodes)
	data.file_nodes = owned
	return true
}

@(private="package", require_results)
parsed_file_child :: proc(nodes: []syntax.Node, parent: syntax.Node_ID) -> (syntax.Node_ID, bool) {
	child: syntax.Node_ID
	for node, i in nodes {
		if node.parent != parent {continue}
		if child != 0 {return 0, false}
		child = syntax.Node_ID(i + 1)
	}
	return child, child != 0
}

@(private="package", require_results)
parsed_unit_region :: proc(unit: Parsed_Unit, entry: Unit_Entry, range: syntax.Token_Range, foreign_scope := parser.Foreign_Body_Scope.File) -> (region: Parsed_Region, found: bool) {
	if unit == nil {return {}, false}
	data := (^Parsed_Unit_Data)(unit)
	for node, i in data.file_nodes {
		if node.tokens != range {continue}
		id := syntax.Node_ID(i + 1)
		if entry == .Expression && node.kind == .Value_Region {
			list, ok := parsed_file_child(data.file_nodes, id)
			if !ok {continue}
			if data.file_nodes[int(list) - 1].kind == .Expression_List {
				root, single := parsed_file_child(data.file_nodes, list)
				if single {return {entry, range, root, 0, data.file_nodes, foreign_scope}, true}
			} else {
				return {entry, range, list, 0, data.file_nodes, foreign_scope}, true
			}
		} else if entry == .Type && node.kind == .Type_Region {
			root, ok := parsed_file_child(data.file_nodes, id)
			if ok {return {entry, range, root, 0, data.file_nodes, foreign_scope}, true}
		} else if entry == .Body && node.kind == .Region && node.parent != 0 && data.file_nodes[int(node.parent) - 1].kind == .Procedure_Expression {
			root, ok := parsed_file_child(data.file_nodes, id)
			if ok && data.file_nodes[int(root) - 1].kind == .Block_Statement {
				return {entry, range, root, 0, data.file_nodes, foreign_scope}, true
			}
		} else if entry == .Foreign_Body && foreign_scope == .File && node.kind == .Foreign_Body_Region {
			root, ok := parsed_file_child(data.file_nodes, id)
			if ok && data.file_nodes[int(root) - 1].kind == .Foreign_Declaration_Block {
				return {entry, range, root, 0, data.file_nodes, foreign_scope}, true
			}
		}
	}
	for item in data.regions {
		if item.entry == entry && item.range == range && (entry != .Foreign_Body || item.foreign_scope == foreign_scope) {return item, true}
	}
	return {}, false
}

@(private="package", require_results)
parsed_foreign_type :: proc(unit: Parsed_Unit, nodes: []syntax.Node, declaration: syntax.Node_ID, range: syntax.Token_Range, signature: bool) -> (root: syntax.Node_ID, needed: int, found: bool) {
	if unit == nil || len(nodes) == 0 {return 0, 0, false}
	data := (^Parsed_Unit_Data)(unit)
	owned := len(data.file_nodes) == len(nodes) && &data.file_nodes[0] == &nodes[0]
	if !owned {
		for body in data.regions {
			if body.entry == .Foreign_Body && body.diagnostics == 0 && len(body.nodes) == len(nodes) && &body.nodes[0] == &nodes[0] {owned = true; break}
		}
	}
	if !owned || declaration == 0 || int(declaration) > len(nodes) || nodes[int(declaration) - 1].kind != .Foreign_Value_Declaration {return 0, 0, false}
	for node, i in nodes {
		if node.tokens != range {continue}
		if signature {
			if node.kind != .Procedure_Type || node.parent == 0 || int(node.parent) > len(nodes) {continue}
			expression := nodes[int(node.parent) - 1]
			if expression.kind != .Procedure_Expression || expression.parent == 0 || int(expression.parent) > len(nodes) {continue}
			list := nodes[int(expression.parent) - 1]
			if list.kind != .Expression_List || list.parent != declaration {continue}
		} else {
			if node.parent != declaration || node.kind == .Operator || node.kind == .Name_List || node.kind == .Expression_List || node.kind == .Region || node.kind == .Invalid {continue}
		}
		root = syntax.Node_ID(i + 1)
		end := i + 1
		for end < len(nodes) && nodes[end].parent >= root {end += 1}
		return root, end - i + 2, true
	}
	return 0, 0, false
}
