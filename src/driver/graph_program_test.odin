package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_program_defers_diagnostics_until_foreign_paths_are_proven :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nx :: 1\nx :: 2\nforeign import lib \"system:a\"\n",
		"package p\nx :: 1\nx :: 2\nwhen 1 == 0 { foreign import lib \"system:a\" }\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Imports)
		testing.expect_value(t, result.first_kind, syntax.Kind.Foreign_Import_Declaration)
		declaration := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Foreign_Import_Declaration {declaration = syntax.Node_ID(i + 1)}
		}
		paths := [?]semantic.Retained_Foreign_Import_Path{{file = 1, declaration = declaration, path = "a"}}
		proven, proven_error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator, foreign_import_paths = paths[:],
		})
		testing.expect_value(t, proven_error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, proven.stage, semantic.Retained_Program_Stage.Names)
		duplicates := [?]semantic.Retained_Foreign_Import_Path{paths[0], paths[0]}
		_, duplicate_error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator, foreign_import_paths = duplicates[:],
		})
		testing.expect_value(t, duplicate_error, semantic.Error.Invalid_Value)
	}
}

@(test)
retained_program_checks_anonymous_foreign_member_before_completeness :: proc(t: ^testing.T) {
	text := "package p\nforeign { external :: proc() --- }\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]semantic.Retained_Program_File{{
		package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	result, error := semantic.retained_check_program({
		package_count = 1, files = files[:], description = default_check_description(),
		options = {no_entry_point = true}, scratch = context.allocator,
	})
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
	testing.expect_value(t, result.first_kind, syntax.Kind.File)
}

@(test)
retained_program_inventories_empty_foreign_blocks_without_declaration_capacity :: proc(t: ^testing.T) {
	texts := [?]string{
		"package p\nforeign {}\n",
		"package p\nforeign { when 1 == 1 {} }\nforeign {}\n",
		"package p\nwhen 1 == 1 { foreign {} }\n",
	}
	for text in texts {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = 0,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%q: got %v at %v", text, result.stage, result.first_kind)
	}
}

@(test)
retained_program_checks_selected_when_with_transparent_wrappers :: proc(t: ^testing.T) {
	for text in ([?]string{"package p\nwhen 1 == 1 {}\n", "package p\nwhen (1 == 1) {}\n"}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(), options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness, "%q: got %v at %v", text, result.stage, result.first_kind)
	}
}

@(test)
retained_program_guards_when_package_lookups :: proc(t: ^testing.T) {
	texts := [?]string{
		"package p\nwhen ODIN_OS == .Windows {\n#assert(false)\n} else {\n#assert(true)\n}\n",
		"package p\nwhen (ODIN_OS) == (.Windows) {\n#assert(false)\n} else {\n#assert(true)\n}\n",
		"package p\nwhen ODIN_OS == .Windows {\n#assert(true)\n} else {\n#assert(false)\n}\n",
	}
	for text in texts {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree,
			declaration_capacity = len(nodes), statement_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, conditional_sources_complete = true, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Directives)
	}
}

@(test)
retained_program_selected_statements_require_capacity :: proc(t: ^testing.T) {
	text := "package p\nwhen 1 == 1 { #assert(false) }\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]semantic.Retained_Program_File{{
		package_index = 0, snapshot = bundle.snapshot, tree = tree,
		declaration_capacity = len(nodes), statement_capacity = 0,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	input := semantic.Retained_Program_Input{
		package_count = 1, files = files[:], description = default_check_description(),
		options = {no_entry_point = true}, conditional_sources_complete = true, scratch = context.allocator,
	}
	_, error := semantic.retained_check_program(input)
	testing.expect_value(t, error, semantic.Error.Exhausted)
}

@(test)
retained_program_library_scope_requires_complete_universe :: proc(t: ^testing.T) {
	texts := [?]string{"package lib\nvalue: int = 1\nf :: proc() {_ = 1}\n", "package main\nmain :: proc() {}\n"}
	bundles: [2]Check_Bundle
	trees: [2]syntax.Tree
	files: [2]semantic.Retained_Program_File
	defer {
		for &tree in trees {if tree != nil {syntax.destroy_tree(&tree)}}
		for &bundle in bundles {check_free(&bundle)}
	}
	for text, index in texts {
		bundle := &bundles[index]
		bundle^ = check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = source.File_ID(index + 1), keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		trees[index] = tree
		files[index] = {
			package_index = 1 - index, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = bundle, decode = graph_decode_text_literal},
		}
	}
	result, error := semantic.retained_check_program({
		package_count = 2, initial_package = 0, runtime_package = 1, files = files[:],
		description = default_check_description(), options = {no_entry_point = true}, scratch = context.allocator,
	})
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
	testing.expect_value(t, result.first.file, source.File_ID(1))
}

@(test)
retained_program_applies_held_limit_before_position_order :: proc(t: ^testing.T) {
	texts := [?]string{"package p\nx :: 1\n\ny :: 1\ny :: 2\n", "package p\nx :: 2\n"}
	bundles: [2]Check_Bundle
	trees: [2]syntax.Tree
	files: [2]semantic.Retained_Program_File
	defer {
		for &tree in trees {if tree != nil {syntax.destroy_tree(&tree)}}
		for &bundle in bundles {check_free(&bundle)}
	}
	for text, index in texts {
		bundle := &bundles[index]
		bundle^ = check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = source.File_ID(index + 1), keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		trees[index] = tree
		files[index] = {
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = bundle, decode = graph_decode_text_literal},
		}
	}
	for limit in 1..=2 {
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, error_limit = limit, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Names)
		testing.expect_value(t, result.first.file, source.File_ID(limit))
	}
}
