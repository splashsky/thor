package driver

import "../syntax"
import "core:testing"

@(test)
whole_file_tree_supplies_expression_type_and_body_subtrees :: proc(t: ^testing.T) {
	text := "package main\nvalue: int = 2\nmain :: proc() { local := value; _ = local }\n"
	bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	data := (^Parsed_Unit_Data)(bundle.front_parsed)
	if !testing.expect(t, len(data.file_nodes) > 0) {return}
	expressions, types, bodies := 0, 0, 0
	for node in data.file_nodes {
		entry := Unit_Entry.None
		#partial switch node.kind {
		case .Value_Region: entry = .Expression
		case .Type_Region: entry = .Type
		case .Region: entry = .Body
		}

		@(test)
		whole_file_tree_preserves_import_inspection :: proc(t: ^testing.T) {
			text := "package main\nimport f \"./sub\"\nmain :: proc() {}\n"
			bundle := check_text("pkg/main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
			defer check_free(&bundle)
			if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
			testing.expect(t, len((^Parsed_Unit_Data)(bundle.front_parsed).file_nodes) > 0)
			if !testing.expect_value(t, len(bundle.imports), 1) {return}
			testing.expect_value(t, bundle.imports[0].alias, "f")
			testing.expect_value(t, bundle.imports[0].path, "./sub")
		}
		if entry == .None {continue}
		part, found := parsed_unit_region(bundle.front_parsed, entry, node.tokens)
		if !testing.expect(t, found && len(part.nodes) == len(data.file_nodes)) {continue}
		testing.expect(t, &part.nodes[0] == &data.file_nodes[0])
		#partial switch entry {
		case .Expression: expressions += 1
		case .Type: types += 1
		case .Body:
			bodies += 1
			testing.expect_value(t, part.nodes[int(part.root) - 1].kind, syntax.Kind.Block_Statement)
		}
	}
	testing.expect_value(t, expressions, 2)
	testing.expect_value(t, types, 1)
	testing.expect_value(t, bodies, 1)
	check_retained(&bundle, ".odin", Build_Config{"windows", "amd64"})
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.complete && !bundle.has_errors)
}
