package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3cross_group_alias and m3cross_import_group_chain, with wrapped forms.
@(test)
retained_program_imported_group_aliases :: proc(t: ^testing.T) {
	for scenario in 0..<4 {
		wrapped, chain := scenario >= 2, scenario % 2 == 1
		app_text := "package app\nimport dep \"dep\"\nuse :: dep.again\nnext :: use\nrun :: proc() {local :: dep.group; dep.group(1); dep.again(1.0); next(1); local(1.0)}\n"
		dep_text := "package dep\nContext :: struct {}\nfirst :: proc \"c\"(x: int) {}\nsecond :: proc \"c\"(x: f64) {}\ngroup :: proc{first, second}\nagain :: group\n"
		if wrapped {
			app_text = "package app\nimport dep \"dep\"\nuse :: (dep.again)\nnext :: (use)\nrun :: proc() {local :: (dep.group); (dep.group)((1)); (dep.again)((1.0)); (next)((1)); (local)((1.0))}\n"
			dep_text = "package dep\nContext :: struct {}\nfirst :: (proc \"c\"(x: int) {})\nsecond :: (proc \"c\"(x: f64) {})\ngroup :: (proc{first, second})\nagain :: (group)\n"
		}
		if chain {
			app_text = "package app\nimport dep \"dep\"\npackage_alias :: dep\npackage_chain :: package_alias\nuse :: package_chain.again\nnext :: use\nrun :: proc() {local :: package_alias.group; package_chain.group(1); next(1.0); local(1)}\n"
			if wrapped {
				app_text = "package app\nimport dep \"dep\"\npackage_alias :: (dep)\npackage_chain :: (package_alias)\nuse :: (package_chain.again)\nnext :: (use)\nrun :: proc() {local :: (package_alias.group); (package_chain.group)((1)); (next)((1.0)); (local)((1))}\n"
			}
		}
		app := check_text("app.odin", app_text, context.allocator, Build_Config{"windows", "amd64"},
		                  inspect_package = true, file_id = 1, keep_parsed = true)
		dep := check_text("dep.odin", dep_text, context.allocator, Build_Config{"windows", "amd64"},
		                  inspect_package = true, file_id = 2, keep_parsed = true)
		defer check_free(&app)
		defer check_free(&dep)
		if !testing.expect(t, app.front_parsed != nil && !app.has_errors && dep.front_parsed != nil && !dep.has_errors) {return}
		app_nodes := (^Parsed_Unit_Data)(app.front_parsed).file_nodes
		dep_nodes := (^Parsed_Unit_Data)(dep.front_parsed).file_nodes
		app_tree, app_error := syntax.create_tree(app.snapshot, app.front_input[:app.front_input_count], app_nodes, context.allocator)
		if !testing.expect_value(t, app_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&app_tree)
		dep_tree, dep_error := syntax.create_tree(dep.snapshot, dep.front_input[:dep.front_input_count], dep_nodes, context.allocator)
		if !testing.expect_value(t, dep_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&dep_tree)
		files := [?]semantic.Retained_Program_File{
			{package_index = 0, snapshot = app.snapshot, tree = app_tree,
			 declaration_capacity = len(app_nodes), statement_capacity = len(app_nodes),
			 number_reader = {user_data = &app, decode = graph_decode_number_literal},
			 text_reader = {user_data = &app, decode = graph_decode_text_literal}},
			{package_index = 1, snapshot = dep.snapshot, tree = dep_tree,
			 declaration_capacity = len(dep_nodes), statement_capacity = len(dep_nodes),
			 number_reader = {user_data = &dep, decode = graph_decode_number_literal},
			 text_reader = {user_data = &dep, decode = graph_decode_text_literal}},
		}
		imp: semantic.Retained_Program_Import
		for node, i in app_nodes {
			if node.kind != .Import_Declaration {continue}
			name, _ := syntax.first_child(app_tree, syntax.Node_ID(i + 1))
			name_node, _ := syntax.node(app_tree, name)
			imp = {file_index = 0, declaration = syntax.Node_ID(i + 1), target_package = 1,
			       name = "dep", name_span = name_node.span}
			break
		}
		result, error := semantic.retained_check_program({
			package_count = 2, initial_package = 0, runtime_package = 1, files = files[:], imports = []semantic.Retained_Program_Import{imp},
			description = default_check_description(), options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness,
		                "wrapped=%v chain=%v: got %v at %v %v", wrapped, chain, result.stage, result.first_kind, result.first)
	}
}
