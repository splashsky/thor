package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3directive_partial_composite and m3directive_partial_composite_wrapped.
@(test)
retained_partial_composites_preserve_ordinary_value_semantics :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(x: int) {\n" +
		" _ = #partial [2]int{x, 2}\n" +
		" _ = #partial ([2]int{(x), (2)})\n" +
		" _ = #partial []int{x, 2}\n" +
		" _ = #partial (struct {a, b: int}{a = (x)})\n" +
		" _ = #partial [2]int{1, 2}\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	integer_symbol, _ := semantic.lookup_name(artifact, scope, "int")
	integer, _ := semantic.symbol_type(artifact, integer_symbol)
	x, _ := semantic.artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Value), semantic.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Partial_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		if found == 4 {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, semantic.Error.None) {
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Value)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
			testing.expect_value(t, report.node_total, u64(0))
		}
		found += 1
	}
	testing.expect_value(t, found, 5)
}

// Reference: array_constant_runtime_literal and m3expr_array_runtime.
@(test)
retained_runtime_array_composite_from_parsed_source :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nf :: proc(x: int) {\n _ = [2]int{1,x}\n value: [2]int = {1,x}\n _ = value\n _ = [2]int{1,2}\n _ = [2]int{x}\n}\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	scope, _ := semantic.artifact_scope(artifact, file, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	integer_symbol, lookup_error := semantic.lookup_name(artifact, scope, "int")
	if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
	integer, integer_error := semantic.symbol_type(artifact, integer_symbol)
	if !testing.expect_value(t, integer_error, semantic.Error.None) {return}
	array, array_error := semantic.artifact_array(artifact, integer, 2)
	if !testing.expect_value(t, array_error, semantic.Error.None) {return}
	x, symbol_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Value), semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Composite_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		input.expected_type = 0
		if spelling == "{1,x}" {input.expected_type = array}
		report: semantic.Uncovered_Report
		result, error := semantic.check_retained_expression(input, &report)
		switch spelling {
		case "[2]int{1,x}", "{1,x}":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			equal, equal_error := semantic.types_equal(artifact, result.type, array)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{input.node, node.span})
			testing.expect_value(t, report.node_total, u64(0))
			if spelling == "[2]int{1,x}" {
				input.retention_owner = x
				retained, retention_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, retention_error, semantic.Error.None)
				testing.expect_value(t, retained.mode, semantic.Addressing_Mode.Value)
				count, count_error := semantic.retention_dependency_count(artifact)
				if testing.expect_value(t, count_error, semantic.Error.None) && testing.expect_value(t, count, 1) {
					dependency, dependency_error := semantic.retention_dependency_at(artifact, 0)
					testing.expect_value(t, dependency_error, semantic.Error.None)
					testing.expect_value(t, dependency.owner, x)
					testing.expect_value(t, dependency.symbol, x)
				}
				input.retention_owner = 0
			}
		case "[2]int{1,2}":
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Constant)
		case "[2]int{x}":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		case: continue
		}
		found += 1
	}
	testing.expect_value(t, found, 4)
}

// Reference: m3expr_slice_runtime and m3expr_nested_array_runtime.
@(test)
retained_runtime_slice_composite_from_parsed_source :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(x: int) {\n _ = []int{1,x}\n value: []int = {(x),1}\n _ = value\n _ = []int{1,2}\n _ = []int{}\n _ = []int{x,true}\n _ = [2][2]int{{x,1},{2,(x)}}\n nested: [2][2]int = {{(x),1},{2,x}}\n _ = nested\n _ = [2][2]int{{x,1},{2,3}}\n _ = struct {a:[2]int,b:int}{a={x,1}}\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	int_symbol, _ := semantic.lookup_name(artifact, scope, "int")
	integer, _ := semantic.symbol_type(artifact, int_symbol)
	slice, _ := semantic.artifact_slice(artifact, integer)
	row, _ := semantic.artifact_array(artifact, integer, 2)
	nested_array, _ := semantic.artifact_array(artifact, row, 2)
	x, _ := semantic.artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, x, .Value), semantic.Error.None) {return}
	view, _ := source.view(bundle.snapshot)
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Composite_Expression {continue}
		parent, parent_error := syntax.node(tree, node.parent)
		if !testing.expect_value(t, parent_error, syntax.Error.None) {return}
		if parent.kind == .Element_List || parent.kind == .Element_Value {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		input.node, input.expected_type = syntax.Node_ID(i + 1), 0
		if spelling == "{(x),1}" {input.expected_type = slice}
		if spelling == "{{(x),1},{2,x}}" {input.expected_type = nested_array}
		report: semantic.Uncovered_Report
		result, error := semantic.check_retained_expression(input, &report)
		switch spelling {
		case "[]int{1,x}", "{(x),1}":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			equal, equal_error := semantic.types_equal(artifact, result.type, slice)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{input.node, node.span})
		case "[]int{1,2}", "[]int{}":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Constant)
			equal, equal_error := semantic.types_equal(artifact, result.type, slice)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
		case "[]int{x,true}":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		case "[2][2]int{{x,1},{2,(x)}}", "{{(x),1},{2,x}}", "[2][2]int{{x,1},{2,3}}":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			equal, equal_error := semantic.types_equal(artifact, result.type, nested_array)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
		case "struct {a:[2]int,b:int}{a={x,1}}":
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
		case: continue
		}
		found += 1
	}
	testing.expect_value(t, found, 9)
}
