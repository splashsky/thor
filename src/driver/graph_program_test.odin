package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_program_checks_graph_link_names :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, first: syntax.Kind}{
		{"package p\n@(link_name=\"api\") f :: proc() {}\n", .File},
		{"package p\nName :: \"api\"\n@(private=\"file\", link_name=(Name)) f :: (proc() {})\n", .File},
		{"package p\n@(export) publish :: proc() {}\n", .File},
		{"package p\n@(link_name=\"main\") runtime_entry :: proc() {}\n", .File},
		{"package p\nwhen false { @(link_name=\"api\") a :: proc() {} }\n@(link_name=\"api\") b :: proc() {}\n", .File},
		{"package p\nforeign { @(link_name=\"api\") a :: proc() ---; @(link_name=\"api\") b :: proc() --- }\n", .File},
		{"package p\nforeign { @(link_name=\"api\") a :: proc(x: i32) ---; @(link_name=\"api\") b :: proc(x: u32) --- }\n", .File},
		{"package p\nforeign { @(link_name=\"api\") a :: proc(x: ^i32) ---; @(link_name=\"api\") b :: proc(x: [^]u8) --- }\n", .File},
		{"package p\nforeign { @(link_name=\"api\") a :: proc(x: i32) ---; @(link_name=\"api\") b :: proc(x: u16) --- }\n", .Foreign_Value_Declaration},
		{"package p\nforeign { @(link_name=\"api\") a :: proc() ---; @(link_name=\"api\") b :: proc(x: int) --- }\n", .Foreign_Value_Declaration},
		{"package p\nforeign { @(link_name=\"main\") a :: proc() --- }\n", .Foreign_Value_Declaration},
		{"package p\nforeign { @(link_name=\"api\") a :: proc() --- }\n@(link_name=\"api\") b :: proc() {}\n", .Value_Declaration},
		{"package p\n@(link_name=\"api\") a :: proc \"c\" () {}\nforeign { @(link_name=\"api\") b :: proc() --- }\n", .Value_Declaration},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			statement_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness && result.first_kind == example.first,
		                "%q: got %v at %v", example.text, result.stage, result.first_kind)
	}
}

@(test)
retained_program_checks_foreign_import_after_bodies :: proc(t: ^testing.T) {
	for example in ([?]struct {text, path: string, first: syntax.Kind}{
		{"package p\nforeign import lib \"system:Kernel32.lib\"\nf :: proc() {}\n", "Kernel32.lib", .File},
		{"package p\n@(tag=(\"ok\")) foreign import lib \"system:Kernel32.lib\"\nf :: (proc() {})\n", "Kernel32.lib", .File},
		{"package p\nforeign import lib \"system:Kernel32.lib\"\n@(link_name=\"api\") f :: proc() {}\n", "Kernel32.lib", .File},
		{"package p\nforeign import lib \"system:Kernel32.lib\"\n@(link_name=\"api\") f :: proc() {}\n@(link_name=\"api\") g :: proc() {}\n", "Kernel32.lib", .Value_Declaration},
		{"package p\nforeign import lib \"system:source.c\"\nf :: proc() {}\n", "source.c", .Foreign_Import_Declaration},
		{"package p\nforeign import lib \"system:source.CPP\"\nf :: proc() {}\n", "source.CPP", .Foreign_Import_Declaration},
		{"package p\nforeign import lib {\"system:Kernel32.lib\"}\nf :: proc() {}\n", "", .Foreign_Import_Declaration},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		declaration := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Foreign_Import_Declaration {declaration = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, declaration != 0) {return}
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		paths: [1]semantic.Retained_Foreign_Import_Path
		path_count := 0
		if example.path != "" {
			paths[0] = {file = 1, declaration = declaration, path = example.path}
			path_count = 1
		}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, scratch = context.allocator, foreign_import_paths = paths[:path_count],
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expectf(t, result.stage == .Completeness && result.first_kind == example.first,
		                "%q: got %v at %v", example.text, result.stage, result.first_kind)
	}
}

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
retained_program_inventories_foreign_imports_in_selected_branches :: proc(t: ^testing.T) {
	text := "package p\nforeign import a \"system:a\"\nwhen 1 == 1 { foreign import b \"system:b\" } else { foreign import c \"system:c\" }\nforeign { external :: proc() --- }\n"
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
	paths: [3]semantic.Retained_Foreign_Import_Path
	count := 0
	for node, i in nodes {
		if node.kind != .Foreign_Import_Declaration {continue}
		if !testing.expect(t, count < len(paths)) {return}
		paths[count] = {file = 1, declaration = syntax.Node_ID(i + 1), path = "system"}
		count += 1
	}
	if !testing.expect_value(t, count, 3) {return}
	result, error := semantic.retained_check_program({
		package_count = 1, files = files[:], description = default_check_description(),
		options = {no_entry_point = true}, scratch = context.allocator, foreign_import_paths = paths[:],
	})
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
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
	for text, index in texts {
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
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Completeness if index == 2 else .Directives
		testing.expect_value(t, result.stage, expected)
	}
}

// Reference: m3decl_runtime_builtin_visibility.
@(test)
retained_program_collects_runtime_builtin_declarations :: proc(t: ^testing.T) {
	app_text :: "package app\nwhen api_value == 1 { duplicate :: 1; duplicate :: 2 }\n"
	shadow_text :: "package app\napi_value :: 2\nwhen api_value == 2 { duplicate :: 1; duplicate :: 2 }\n"
	cases := [?]struct{runtime, app: string, names: bool}{
		{"package rt\n@builtin api_value :: 1\n", app_text, true},
		{"package rt\n@(builtin) api_value :: 1\n", app_text, true},
		{"package rt\nwhen 1 == 1 { @builtin api_value :: 1 }\n", app_text, true},
		{"package rt\nwhen 1 == 0 { @builtin api_value :: 1 }\n", app_text, false},
		{"package rt\napi_value :: 1\n", app_text, false},
		{"package rt\n@builtin api_value :: 1\n", shadow_text, true},
	}
	for example in cases {
		app := check_text("app.odin", example.app,
			context.allocator, Build_Config{"windows", "amd64"},
			inspect_package = true, file_id = 1, keep_parsed = true)
		runtime := check_text("runtime.odin", example.runtime,
			context.allocator, Build_Config{"windows", "amd64"},
			inspect_package = true, file_id = 2, keep_parsed = true)
		defer check_free(&app)
		defer check_free(&runtime)
		if !testing.expectf(t, app.front_parsed != nil && !app.has_errors &&
		                       runtime.front_parsed != nil && !runtime.has_errors,
		                       "%q: app error %v, runtime error %v", example.runtime, app.has_errors, runtime.has_errors) {return}
		app_nodes := (^Parsed_Unit_Data)(app.front_parsed).file_nodes
		runtime_nodes := (^Parsed_Unit_Data)(runtime.front_parsed).file_nodes
		app_tree, app_error := syntax.create_tree(app.snapshot, app.front_input[:app.front_input_count], app_nodes, context.allocator)
		if !testing.expect_value(t, app_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&app_tree)
		runtime_tree, runtime_error := syntax.create_tree(runtime.snapshot, runtime.front_input[:runtime.front_input_count], runtime_nodes, context.allocator)
		if !testing.expect_value(t, runtime_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&runtime_tree)
		files := [?]semantic.Retained_Program_File{
			{
				package_index = 0, snapshot = app.snapshot, tree = app_tree,
				declaration_capacity = len(app_nodes), statement_capacity = len(app_nodes),
				number_reader = {user_data = &app, decode = graph_decode_number_literal},
				text_reader = {user_data = &app, decode = graph_decode_text_literal},
			},
			{
				package_index = 1, snapshot = runtime.snapshot, tree = runtime_tree,
				declaration_capacity = len(runtime_nodes), statement_capacity = len(runtime_nodes),
				number_reader = {user_data = &runtime, decode = graph_decode_number_literal},
				text_reader = {user_data = &runtime, decode = graph_decode_text_literal},
			},
		}
		result, error := semantic.retained_check_program({
			package_count = 2, initial_package = 0, runtime_package = 1, files = files[:],
			description = default_check_description(), options = {no_entry_point = true},
			scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.Names if example.names else .When
		testing.expectf(t, result.stage == expected, "%q: got %v at %v", example.runtime, result.stage, result.first_kind)
	}
}

// Reference: m3decl_when_forward_condition.
@(test)
retained_program_defers_forward_when_conditions :: proc(t: ^testing.T) {
	cases := [?]struct{text: string, deferred: bool}{
		{"package p\nwhen enabled { selected :: true }\nwhen true { enabled :: true }\n", false},
		{"package p\nwhen a { selected :: true }\nwhen b { a :: true }\nwhen true { b :: true }\n", false},
		{"package p\nwhen enabled { selected :: true }\nwhen true { when true { enabled :: true } }\n", false},
		{"package p\nwhen enabled { selected :: true }\nwhen false { enabled :: true }\n", true},
		{"package p\nwhen a { b :: true }\nwhen b { a :: true }\n", true},
	}
	for example in cases {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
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
			options = {no_entry_point = true}, scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		expected := semantic.Retained_Program_Stage.When if example.deferred else .Completeness
		testing.expectf(t, result.stage == expected, "%q: got %v at %v", example.text, result.stage, result.first_kind)
	}
}

// Reference: m3decl_when_forward_condition.
@(test)
retained_program_defers_when_across_package_files :: proc(t: ^testing.T) {
	texts := [?]string{
		"package p\nwhen enabled { selected :: true }\n",
		"package p\nwhen true { enabled :: true }\n",
	}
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
			package_index = 0, snapshot = bundle.snapshot, tree = tree,
			declaration_capacity = len(nodes), statement_capacity = len(nodes),
			number_reader = {user_data = bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = bundle, decode = graph_decode_text_literal},
		}
	}
	result, error := semantic.retained_check_program({
		package_count = 1, files = files[:], description = default_check_description(),
		options = {no_entry_point = true}, scratch = context.allocator,
	})
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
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
		options = {no_entry_point = true}, scratch = context.allocator,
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
	testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Completeness)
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
