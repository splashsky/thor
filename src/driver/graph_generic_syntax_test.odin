package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_syntax_array_count and its wrapped form.
@(test)
retained_generic_syntax_binds_array_count_and_element :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc(a: [$N]$T) {}\n",
		"package p\nf :: (proc(a: [($N)]($T)) {})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		pattern := syntax.Node_ID(0)
		for node, index in nodes {if node.kind == .Array_Type {pattern = syntax.Node_ID(index + 1)}}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {syntax.destroy_tree(&tree); check_free(&bundle); return}
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {semantic.destroy_artifact(&artifact); syntax.destroy_tree(&tree); check_free(&bundle); return}
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		scope, _ := semantic.artifact_scope(artifact, universe, .Package)
		integer_symbol, _ := semantic.lookup_name(artifact, scope, "i32")
		integer, _ := semantic.symbol_type(artifact, integer_symbol)
		actual, _ := semantic.artifact_array(artifact, integer, 3)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		bindings: [2]semantic.Retained_Polymorphic_Syntax_Binding
		count := 0
		matched, error := semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:1], &count, &report)
		testing.expect_value(t, error, semantic.Error.Too_Small)
		testing.expect_value(t, matched, false)
		testing.expect_value(t, count, 0)
		testing.expect_value(t, bindings[0].kind, semantic.Retained_Polymorphic_Syntax_Kind.Invalid)
		matched, error = semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:], &count, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, matched, true)
		testing.expect_value(t, count, 2)
		testing.expect_value(t, bindings[0].name, "N")
		testing.expect_value(t, bindings[0].kind, semantic.Retained_Polymorphic_Syntax_Kind.Count)
		testing.expect_value(t, bindings[0].count, u64(3))
		testing.expect_value(t, bindings[1].name, "T")
		testing.expect_value(t, bindings[1].kind, semantic.Retained_Polymorphic_Syntax_Kind.Type)
		equal, equal_error := semantic.types_equal(artifact, bindings[1].type, integer)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
