package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_recursive_named_procedure_types :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: int, result, covered: bool}{
		{"package p\nP :: proc(p: P) -> P\n", 1, true, true},
		{"package p\nP :: (proc(p: (P)) -> (P))\n", 1, true, true},
		{"package p\nP :: proc(p: Q)\nQ :: proc(q: P)\n", 2, false, true},
		{"package p\nP :: (proc(p: (Q)))\nQ :: (proc(q: (P)))\n", 2, false, true},
		{"package p\nP :: proc(p: Q, bad: Missing)\nQ :: proc(q: P)\n", 2, false, false},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, example.count) {return}
		for declaration in declarations[:example.count] {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		values: [2]semantic.Retained_Operand
		for declaration, i in declarations[:example.count] {
			operand, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
			if example.covered {
				testing.expect_value(t, error, semantic.Error.None)
				testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Type)
				values[i] = operand
			} else {
				testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			}
		}
		if example.covered && values[0].type != 0 && (example.count == 1 || values[1].type != 0) {
			for value, i in values[:example.count] {
				named, _ := semantic.type_info(artifact, value.type)
				testing.expect_value(t, named.kind, semantic.Type_Kind.Distinct)
				signature, _ := semantic.type_info(artifact, named.elem_a)
				testing.expect_value(t, signature.kind, semantic.Type_Kind.Proc)
				params: [1]semantic.Type_ID
				count, param_error := semantic.proc_param_types(artifact, named.elem_a, params[:])
				testing.expect_value(t, param_error, semantic.Error.None)
				testing.expect_value(t, count, 1)
				target := values[1 - i].type if example.count == 2 else value.type
				testing.expect_value(t, params[0], target)
				if example.result {
					results: [1]semantic.Type_ID
					result_count, result_error := semantic.proc_result_types(artifact, named.elem_a, results[:])
					testing.expect_value(t, result_error, semantic.Error.None)
					testing.expect_value(t, result_count, 1)
					testing.expect_value(t, results[0], value.type)
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
