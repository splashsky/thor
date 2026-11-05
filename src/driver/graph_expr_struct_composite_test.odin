package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3expr_struct_runtime.
@(test)
retained_struct_composite_from_parsed_source :: proc(t: ^testing.T) {
	retained_struct_composite_source_case(t, "package p\nf :: proc(n: int, ok: bool) {\n _ = struct #all_or_none {a: int, b: bool}{n,ok}\n value: struct #all_or_none {a: int, b: bool} = {n,ok}\n _ = value\n}\n", true)
	retained_struct_composite_source_case(t, "package p\nf :: proc(n: int, ok: bool) {\n _ = struct #simple {a: int, b: bool}{n,ok}\n value: struct #simple {a: int, b: bool} = {n,ok}\n _ = value\n}\n", false)
	retained_struct_composite_source_case(t, "package p\nf :: proc(n: int, ok: bool) {\n _ = struct #all_or_none {a: int, b: bool}{n,ok}\n value: struct #all_or_none {a: int, b: bool} = {b=ok,a=n}\n _ = value\n}\n", true, true)
}

// Reference: m3expr_struct_keyed, m3expr_struct_keyed_duplicate and m3expr_struct_partial_keyed.
@(test)
retained_struct_keyed_composite_checks_fields_in_source_order :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(n: int, ok: bool) {\n _ = struct {a: int, b: bool}{b=ok,a=n}\n _ = struct {a: int, b: bool}{a=n,a=n}\n _ = struct {a: int, b: bool}{a=n}\n _ = struct {a: int, b: bool}{a=n,c=ok}\n _ = struct {a: int, b: bool}{n,b=ok}\n _ = struct {a: int, b: bool}{a=1,b=true}\n}\n"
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
	bool_symbol, _ := semantic.lookup_name(artifact, scope, "bool")
	integer, _ := semantic.symbol_type(artifact, int_symbol)
	boolean, _ := semantic.symbol_type(artifact, bool_symbol)
	n, _ := semantic.artifact_symbol(artifact, "n", scope, .Variable, integer, false, {})
	ok, _ := semantic.artifact_symbol(artifact, "ok", scope, .Variable, boolean, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, ok, .Variable), semantic.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Composite_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		if found == 0 || found == 2 || found == 5 {
			if testing.expect_value(t, error, semantic.Error.None) {
				testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant if found == 5 else semantic.Addressing_Mode.Value)
				testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
			}
		} else {
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		}
		found += 1
	}
	testing.expect_value(t, found, 6)
}

@(private="package")
retained_struct_composite_source_case :: proc(t: ^testing.T, text: string, all_or_none: bool, keyed := false) {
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
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	scope, _ := semantic.artifact_scope(artifact, file, .Block)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	integer_symbol, _ := semantic.lookup_name(artifact, scope, "int")
	boolean_symbol, _ := semantic.lookup_name(artifact, scope, "bool")
	integer, _ := semantic.symbol_type(artifact, integer_symbol)
	boolean, _ := semantic.symbol_type(artifact, boolean_symbol)
	n, n_error := semantic.artifact_symbol(artifact, "n", scope, .Variable, integer, false, {})
	ok, ok_error := semantic.artifact_symbol(artifact, "ok", scope, .Variable, boolean, false, {})
	owner, owner_error := semantic.artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {})
	if !testing.expect_value(t, n_error, semantic.Error.None) ||
	   !testing.expect_value(t, ok_error, semantic.Error.None) ||
	   !testing.expect_value(t, owner_error, semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) ||
	   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, ok, .Variable), semantic.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, retention_owner = owner,
	}
	report: semantic.Uncovered_Report
	explicit, composite := syntax.Node_ID(0), syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind != .Composite_Expression {continue}
		if explicit == 0 {explicit = syntax.Node_ID(i + 1)} else {composite = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, explicit != 0 && composite != 0) {return}
	input.node, input.retention_owner = explicit, 0
	typed, type_error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, type_error, semantic.Error.None) {return}
	record := typed.type
	info, info_error := semantic.type_info(artifact, record)
	if !testing.expect_value(t, info_error, semantic.Error.None) {return}
	testing.expect_value(t, info.retained_struct_all_or_none, all_or_none)
	testing.expect_value(t, info.retained_struct_simple, !all_or_none)
	input.node, input.expected_type, input.retention_owner = composite, record, owner
	value, error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Value)
	testing.expect_value(t, value.type, record)
	count, count_error := semantic.retention_dependency_count(artifact)
	if !testing.expect_value(t, count_error, semantic.Error.None) ||
	   !testing.expect_value(t, count, 2) {return}
	expected := [2]semantic.Symbol_ID{n, ok}
	if keyed {expected = {ok, n}}
	for symbol, index in expected {
		dependency, dependency_error := semantic.retention_dependency_at(artifact, index)
		testing.expect_value(t, dependency_error, semantic.Error.None)
		testing.expect_value(t, dependency.owner, owner)
		testing.expect_value(t, dependency.symbol, symbol)
		testing.expect_value(t, dependency.reason, semantic.Retention_Dependency_Reason.Reference)
	}
}
