package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
file_parse_retains_declarations_and_nested_procedure_bodies :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	if !make_expression(t, "package sample\nx: int = 2\nmain :: proc() { local := x; nested := proc() { return }; return }\n", &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	measured, measure_error := measure_file(fixture.snapshot, fixture.tokens, workspace, false)
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, measure_error, Expression_Error.None)
	testing.expect_value(t, parse_error, Expression_Error.None)
	testing.expect_value(t, result, measured)
	testing.expect(t, result.complete && !result.has_errors)
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	clauses, declarations, procedures, blocks := 0, 0, 0, 0
	for node in nodes[:result.node_count] {
		#partial switch node.kind {
		case .Package_Clause: clauses += 1
		case .Value_Declaration: declarations += 1
		case .Procedure_Expression: procedures += 1
		case .Block_Statement: blocks += 1
		}
	}
	testing.expect_value(t, clauses, 1)
	testing.expect_value(t, declarations, 2)
	testing.expect_value(t, procedures, 2)
	testing.expect_value(t, blocks, 2)
	short: [1]syntax.Node
	short[0].kind = .Invalid
	needed, short_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, short[:], messages[:])
	testing.expect_value(t, short_error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, needed, measured)
	testing.expect_value(t, short[0].kind, syntax.Kind.Invalid)
}

@(test)
file_parse_retains_file_attributes :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	text := "package sample\nwhen true { @(private = \"file\") x :: 3 }\nwhen false do @(private = \"file\") unused :: 4\n@(private = \"file\") @require_results f :: proc() -> int { return x }\n"
	if !make_expression(t, text, &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [256]syntax.Node
	messages: [16]diagnostic.Message
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	wrappers, entries, regions := 0, 0, 0
	for node, index in nodes[:result.node_count] {
		if node.kind == .Attributed_Declaration {wrappers += 1}
		if node.kind == .Attribute_Entry {entries += 1}
		if node.kind == .Value_Region && node.parent != 0 && nodes[int(node.parent) - 1].kind == .Attribute_Entry {
			regions += 1
			child, child_error := syntax.first_child(tree, syntax.Node_ID(index + 1))
			testing.expect_value(t, child_error, syntax.Error.None)
			testing.expect(t, child != 0)
		}
	}
	testing.expect_value(t, wrappers, 3)
	testing.expect_value(t, entries, 3)
	testing.expect_value(t, regions, 3)
}

@(test)
file_parse_retains_foreign_import :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	text := "package sample\nforeign import c \"system:c\"\n@() foreign import lib {\"system:a\", \"system:b\",}\nmain :: proc() {}\n"
	if !make_expression(t, text, &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [256]syntax.Node
	messages: [16]diagnostic.Message
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	imports := 0
	for node in nodes[:result.node_count] {
		if node.kind == .Foreign_Import_Declaration {imports += 1}
	}
	testing.expect_value(t, imports, 2)
}

@(test)
file_parse_retains_foreign_block_body :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	text := "package sample\nforeign c { value: int; f :: proc(x: int) -> int ---; when true { other: int } }\nwhen true { @() foreign c { extra: int } }\nwhen false do foreign c { unused: int }\n"
	if !make_expression(t, text, &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [256]syntax.Node
	messages: [16]diagnostic.Message
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	blocks, declarations := 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .Foreign_Declaration_Block {blocks += 1}
		if node.kind == .Foreign_Value_Declaration {declarations += 1}
	}
	testing.expect_value(t, blocks, 3)
	testing.expect_value(t, declarations, 5)
}

@(test)
file_parse_does_not_publish_partial_artifacts :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	if !make_expression(t, "package sample\n#assert(true)\n", &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [64]syntax.Node
	messages: [16]diagnostic.Message
	nodes[0].kind = .Invalid
	messages[0].code = "sentinel"
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	testing.expect(t, !result.complete)
	testing.expect_value(t, result.node_count, 0)
	testing.expect_value(t, result.diagnostic_count, 0)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
file_parse_retains_when_do_declarations :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	if !make_expression(t, "package sample\nwhen true do x :: 1\nelse do x :: 2\n", &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [64]syntax.Node
	messages: [16]diagnostic.Message
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	bodies, declarations := 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .Do_Body {bodies += 1}
		if node.kind == .Value_Declaration {declarations += 1}
	}
	testing.expect_value(t, bodies, 2)
	testing.expect_value(t, declarations, 2)
}

@(test)
file_parse_retains_when_branches_and_conditions :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	if !make_expression(t, "package sample\nwhen true { x :: 1; when false { y :: 2 } } else when false { x :: 3 } else { x :: 4 }\n", &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	measured, measure_error := measure_file(fixture.snapshot, fixture.tokens, workspace, false)
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, measure_error, Expression_Error.None)
	testing.expect_value(t, parse_error, Expression_Error.None)
	testing.expect_value(t, result, measured)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	conditions, branches, declarations := 0, 0, 0
	for node in nodes[:result.node_count] {
		#partial switch node.kind {
		case .Condition: conditions += 1
		case .Block_Statement: branches += 1
		case .Value_Declaration: declarations += 1
		}
	}
	testing.expect_value(t, conditions, 3)
	testing.expect_value(t, branches, 4)
	testing.expect_value(t, declarations, 4)
}

@(test)
file_parse_retains_import_names_and_paths :: proc(t: ^testing.T) {
	fixture: Expression_Fixture
	defer destroy_expression_fixture(&fixture)
	if !make_expression(t, "package sample\nimport f \"core:fmt\"\nimport \"core:os\"\nmain :: proc() {}\n", &fixture) {return}
	workspace, error := create_expression_workspace(len(fixture.tokens), context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, parse_error := parse_file(fixture.snapshot, fixture.tokens, workspace, false, nodes[:], messages[:])
	testing.expect_value(t, parse_error, Expression_Error.None)
	if !testing.expect(t, result.complete && !result.has_errors) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, fixture.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	imports, paths := 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .Import_Declaration {imports += 1}
		if node.kind == .Literal_Expression {paths += 1}
	}
	testing.expect_value(t, imports, 2)
	testing.expect_value(t, paths, 2)
}
