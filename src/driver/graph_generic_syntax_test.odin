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

		// Reference: m3generics_syntax_array_reuse and m3generics_syntax_array_reuse_conflict.
		@(test)
		retained_generic_syntax_reuses_array_bindings :: proc(t: ^testing.T) {
			for text in ([?]string{
				"package p\nf :: proc(a: [$N]$T, b: [N]T) {}\n",
				"package p\nf :: (proc(a: [($N)]($T), b: [(N)](T)) {})\n",
			}) {
				bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
				if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
				nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
				tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
				patterns: [2]syntax.Node_ID
				count_patterns := 0
				for node, index in nodes {
					if node.kind == .Array_Type && count_patterns < len(patterns) {
						patterns[count_patterns] = syntax.Node_ID(index + 1)
						count_patterns += 1
					}
				}
				artifact, _ := semantic.create_artifact(context.allocator)
				checker, _ := semantic.create_retained_checker(artifact, context.allocator)
				universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
				testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
				scope, _ := semantic.artifact_scope(artifact, universe, .Package)
				symbol, _ := semantic.lookup_name(artifact, scope, "i32")
				integer, _ := semantic.symbol_type(artifact, symbol)
				actual, _ := semantic.artifact_array(artifact, integer, 2)
				wrong, _ := semantic.artifact_array(artifact, integer, 3)
				input := semantic.Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
					description = default_check_description(), scratch = context.allocator,
				}
				report: semantic.Uncovered_Report
				bindings: [2]semantic.Retained_Polymorphic_Syntax_Binding
				count := 0
				matched, error := semantic.retained_deduce_polymorphic_syntax(input, patterns[0], actual, bindings[:], &count, &report)
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect(t, matched)
				matched, error = semantic.retained_deduce_polymorphic_syntax(input, patterns[1], wrong, bindings[:], &count, &report)
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect_value(t, matched, false)
				testing.expect_value(t, count, 2)
				testing.expect_value(t, bindings[0].count, u64(2))
				matched, error = semantic.retained_deduce_polymorphic_syntax(input, patterns[1], actual, bindings[:], &count, &report)
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect(t, matched)
				testing.expect_value(t, count, 2)
				semantic.destroy_retained_checker(&checker)
				semantic.destroy_artifact(&artifact)
				syntax.destroy_tree(&tree)
				check_free(&bundle)
			}
		}

		// Reference: m3generics_syntax_array_concrete and its wrapped form.
		@(test)
		retained_generic_syntax_matches_concrete_array_element :: proc(t: ^testing.T) {
			for text in ([?]string{
				"package p\nf :: proc(a: [$N]int) {}\n",
				"package p\nf :: (proc(a: [($N)](int)) {})\n",
			}) {
				bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
				if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
				nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
				tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
				pattern := syntax.Node_ID(0)
				for node, index in nodes {if node.kind == .Array_Type {pattern = syntax.Node_ID(index + 1)}}
				artifact, _ := semantic.create_artifact(context.allocator)
				checker, _ := semantic.create_retained_checker(artifact, context.allocator)
				universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
				testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
				scope, _ := semantic.artifact_scope(artifact, universe, .Package)
				int_symbol, _ := semantic.lookup_name(artifact, scope, "int")
				int_type, _ := semantic.symbol_type(artifact, int_symbol)
				short_symbol, _ := semantic.lookup_name(artifact, scope, "i32")
				short_type, _ := semantic.symbol_type(artifact, short_symbol)
				actual, _ := semantic.artifact_array(artifact, int_type, 3)
				wrong, _ := semantic.artifact_array(artifact, short_type, 3)
				input := semantic.Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
					description = default_check_description(), scratch = context.allocator,
				}
				report: semantic.Uncovered_Report
				bindings: [1]semantic.Retained_Polymorphic_Syntax_Binding
				count := 0
				matched, error := semantic.retained_deduce_polymorphic_syntax(input, pattern, wrong, bindings[:], &count, &report)
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect_value(t, matched, false)
				testing.expect_value(t, count, 0)
				matched, error = semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:], &count, &report)
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect(t, matched)
				testing.expect_value(t, count, 1)
				testing.expect_value(t, bindings[0].count, u64(3))
				semantic.destroy_retained_checker(&checker)
				semantic.destroy_artifact(&artifact)
				syntax.destroy_tree(&tree)
				check_free(&bundle)
			}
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
