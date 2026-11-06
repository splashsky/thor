package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_program_stage_wire_values :: proc(t: ^testing.T) {
	testing.expect_value(t, u8(Retained_Program_Stage.Collection), u8(0))
	testing.expect_value(t, u8(Retained_Program_Stage.When), u8(3))
	testing.expect_value(t, u8(Retained_Program_Stage.Resolution), u8(5))
	testing.expect_value(t, u8(Retained_Program_Stage.Completeness), u8(9))
}

@(test)
retained_program_obligations_preserve_sites_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, context.allocator)
	data.program_obligations_enabled = true
	first := source.Span{1, 4, 5}
	if !testing.expect_value(t, retained_program_record_obligation(checker, "Stack_Size", first, .Name), Error.None) {return}
	saved := retained_generic_checkpoint(checker)
	if !testing.expect_value(t, retained_program_record_obligation(checker, "Unsigned_Loop", {1, 8, 10}, .Binary_Expression), Error.None) {return}
	if !testing.expect_value(t, len(data.program_obligations), 2) {return}
	testing.expect_value(t, data.program_obligations[0].kind, "Stack_Size")
	testing.expect_value(t, data.program_obligations[0].span, first)
	testing.expect_value(t, data.program_obligations[0].node_kind, syntax.Kind.Name)
	testing.expect(t, data.program_obligations[0].origin.procedure != "")
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len(data.program_obligations), 1)
}

@(test)
retained_program_stack_obligation_uses_target_extent_and_storage :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, context.allocator)
	data.program_obligations_enabled = true
	universe, _ := artifact_scope(artifact, 0, .Universe)
	scope, _ := artifact_scope(artifact, universe, .Block)
	byte_type, _ := retained_typed_basic(artifact, .U8)
	threshold, _ := artifact_array(artifact, byte_type, 262144)
	large, _ := artifact_array(artifact, byte_type, 262145)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64()}
	for example in ([?]struct {name: string, span: source.Span, type: Type_ID, static: bool, want: int}{
		{"small", {1, 0, 5}, threshold, false, 0},
		{"static", {1, 6, 12}, large, true, 0},
		{"large", {1, 13, 18}, large, false, 1},
	}) {
		symbol, symbol_error := artifact_symbol(artifact, example.name, scope, .Variable, example.type, false, example.span)
		if !testing.expect_value(t, symbol_error, Error.None) {return}
		if !testing.expect_value(t, retained_stmt_record_local_storage(input, symbol, {is_static = example.static}), Error.None) {return}
		testing.expect_value(t, len(data.program_obligations), example.want)
	}
	if !testing.expect_value(t, len(data.program_obligations), 1) {return}
	testing.expect_value(t, data.program_obligations[0].kind, "Stack_Size")
	testing.expect_value(t, data.program_obligations[0].span, source.Span{1, 13, 18})
}

@(test)
retained_program_import_cycle_records_cycle_edge :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "x", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}}}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Import_Declaration, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	data.program_obligations = make([dynamic]Retained_Program_Obligation, 0, 0, context.allocator)
	data.program_obligations_enabled = true
	files := [?]Retained_Program_File{{package_index = 0, tree = tree}, {package_index = 1, tree = tree}, {package_index = 2, tree = tree}}
	imports := [?]Retained_Program_Import{
		{file_index = 0, declaration = 2, target_package = 1},
		{file_index = 1, declaration = 2, target_package = 2},
		{file_index = 2, declaration = 2, target_package = 1},
	}
	input := Retained_Program_Input{package_count = 3, files = files[:], imports = imports[:2], scratch = context.allocator}
	testing.expect_value(t, retained_program_import_cycle(input, checker), Error.None)
	testing.expect_value(t, len(data.program_obligations), 0)
	input.imports = imports[:]
	testing.expect_value(t, retained_program_import_cycle(input, checker), Error.None)
	if !testing.expect_value(t, len(data.program_obligations), 1) {return}
	testing.expect_value(t, data.program_obligations[0].kind, "Import_Cycle")
	testing.expect_value(t, data.program_obligations[0].span, source.Span{1, 0, 1})
}

@(private="package")
retained_program_test_file_read :: proc(user_data: rawptr, file: source.File_ID, path: string, mode: Retained_File_Read_Mode, contents, resolved_path: []u8) -> (Retained_File_Read_Result, Error) {
	called := (^bool)(user_data)
	if called == nil || file != 7 || path != "data.bin" || mode != .Exists || len(contents) != 0 || len(resolved_path) != 0 {
		return {}, .Invalid_Value
	}
	called^ = true
	return {status = .Found}, .None
}

@(test)
retained_program_context_forwards_file_reader :: proc(t: ^testing.T) {
	called := false
	files := [?]Retained_Program_File{{}}
	program := Retained_Program_Input{
		files = files[:], file_reader = {user_data = &called, read = retained_program_test_file_read},
	}
	check := retained_program_context(program, nil, 0, 0, 0, nil, nil)
	if !testing.expect(t, check.file_reader.read != nil) {return}
	result, error := check.file_reader.read(check.file_reader.user_data, 7, "data.bin", .Exists, nil, nil)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.status, Retained_File_Read_Status.Found)
	testing.expect(t, called)
}

@(test)
retained_program_forwards_package_inventory :: proc(t: ^testing.T) {
	names := [?]string{"p", "runtime"}
	files: [1]Retained_Program_File
	program := Retained_Program_Input{files = files[:], package_inventory = {selected_graph_complete = true, names = names[:]}, panic_policy = .Ignore, target_features_proven = true, dynamic_map_calls = true}
	check := retained_program_context(program, nil, 0, 0, 0, nil, nil)
	testing.expect(t, check.package_inventory.selected_graph_complete)
	testing.expect_value(t, len(check.package_inventory.names), 2)
	testing.expect_value(t, check.package_inventory.names[0], "p")
	testing.expect_value(t, check.package_inventory.names[1], "runtime")
	testing.expect_value(t, check.panic_policy, Retained_Panic_Policy.Ignore)
	testing.expect(t, check.target_features_proven)
	testing.expect(t, check.dynamic_map_calls)
}

@(test)
retained_program_collection_fails_closed :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Close_Brace, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Region, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Block_Statement, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = len(nodes)}}
	input := Retained_Program_Input{package_count = 1, files = files[:], description = target.windows_amd64(), scratch = context.allocator}
	result, error := retained_check_program(input)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Collection)
	testing.expect_value(t, result.first_kind, syntax.Kind.Region)
	testing.expect_value(t, result.first, source.Span{1, 0, 2})
	input.universe_metadata = {bedrock = true}
	_, invalid_metadata := retained_check_program(input)
	testing.expect_value(t, invalid_metadata, Error.Invalid_Value)
	input.universe_metadata = {bedrock_known = true, bedrock = true}
	_, known_metadata := retained_check_program(input)
	testing.expect_value(t, known_metadata, Error.Uncovered_Construct)
	input.files[0].package_index = 1
	_, invalid := retained_check_program(input)
	testing.expect_value(t, invalid, Error.Invalid_Value)
}

@(test)
retained_program_empty_collection_completes :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{{kind = .EOF, span = {1, 0, 0}}}
	nodes := [?]syntax.Node{{kind = .File, span = {1, 0, 0}, tokens = {0, 1}}}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = 1}}
	published: Retained_Diagnostic_Sink
	result, error := retained_check_program({package_count = 1, files = files[:], description = target.windows_amd64(), options = {no_entry_point = true}, scratch = context.allocator, published_findings = &published})
	testing.expect_value(t, error, Error.None)
	testing.expect(t, result.completed && !result.has_errors)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Completeness)
	testing.expect_value(t, result.first_kind, syntax.Kind.File)
}

// Reference: m3fmt_global_proc_body and m3fmt_global_proc_body_wrapped.
@(test)
retained_program_checks_global_procedure_literal_body :: proc(t: ^testing.T) {
	text := "x:=proc(){missing}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Assign, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 17}},
		{kind = .Close_Brace, span = {1, 17, 18}}, {kind = .EOF, span = {1, 18, 18}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 10}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 18}, tokens = {0, 9}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 18}, tokens = {3, 9}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 18}, tokens = {3, 9}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 18}, tokens = {3, 9}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 18}, tokens = {6, 9}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 18}, tokens = {6, 9}},
		{kind = .Expression_Statement, parent = 11, span = {1, 10, 17}, tokens = {7, 8}},
		{kind = .Expression_List, parent = 12, span = {1, 10, 17}, tokens = {7, 8}},
		{kind = .Identifier_Expression, parent = 13, span = {1, 10, 17}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{
		package_index = 0, snapshot = snapshot, tree = tree,
		declaration_capacity = len(nodes), statement_capacity = len(nodes),
	}}
	for observe in ([?]bool{false, true}) {
		records: [1]Retained_Body_Census_Record
		census := Retained_Body_Census{records = records[:]}
		census_ptr: ^Retained_Body_Census
		if observe {census_ptr = &census}
		result, error := retained_check_program({
			package_count = 1, files = files[:], description = target.windows_amd64(),
			options = {no_entry_point = true}, scratch = context.allocator, body_census = census_ptr,
		})
		testing.expect_value(t, error, Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, Retained_Program_Stage.Bodies)
		testing.expect_value(t, result.first, source.Span{1, 10, 17})
		testing.expect_value(t, result.first_kind, syntax.Kind.Procedure_Expression)
		if observe {
			testing.expect_value(t, census.count, 1)
			testing.expect(t, census.records[0].diagnostic)
			testing.expect_value(t, census.records[0].procedure, source.Span{1, 3, 18})
		}
	}
}

@(test)
retained_program_requires_resolved_import :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "import \"x\"", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Import, span = {1, 0, 6}},
		{kind = .String, span = {1, 7, 10}},
		{kind = .EOF, span = {1, 10, 10}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 3}},
		{kind = .Import_Declaration, parent = 1, span = {1, 0, 10}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 7, 10}, tokens = {1, 2}},
		{kind = .Literal_Expression, parent = 4, span = {1, 7, 10}, tokens = {1, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = len(nodes)}}
	input := Retained_Program_Input{package_count = 2, files = files[:], description = target.windows_amd64(), options = {no_entry_point = true}, scratch = context.allocator}
	result, error := retained_check_program(input)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Imports)
	testing.expect_value(t, result.first_kind, syntax.Kind.Import_Declaration)
	imports := [?]Retained_Program_Import{{
		file_index = 0, declaration = 2, target_package = 1, name = "x", name_span = {1, 7, 10},
	}}
	input.imports = imports[:]
	result, error = retained_check_program(input)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Completeness)
}

@(test)
retained_program_forwards_intrinsics_metadata :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "import \"base:intrinsics\"", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Import, span = {1, 0, 6}},
		{kind = .String, span = {1, 7, 24}},
		{kind = .EOF, span = {1, 24, 24}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 24}, tokens = {0, 3}},
		{kind = .Import_Declaration, parent = 1, span = {1, 0, 24}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 7, 24}, tokens = {1, 2}},
		{kind = .Literal_Expression, parent = 4, span = {1, 7, 24}, tokens = {1, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	files := [?]Retained_Program_File{{package_index = 0, snapshot = snapshot, tree = tree, declaration_capacity = len(nodes)}}
	imports := [?]Retained_Program_Import{{
		file_index = 0, declaration = 2, name = "intrinsics", name_span = {1, 7, 24}, intrinsics = true,
	}}
	input := Retained_Program_Input{
		package_count = 1, files = files[:], imports = imports[:], description = target.windows_amd64(),
		options = {no_entry_point = true}, scratch = context.allocator,
	}
	input.intrinsics_metadata = {atomic_memory_order_known = true}
	_, invalid_metadata := retained_check_program(input)
	testing.expect_value(t, invalid_metadata, Error.Invalid_Value)
	input.intrinsics_metadata = {
		target_known = true, description = target.windows_amd64(), atomic_memory_order_known = true,
	}
	result, error := retained_check_program(input)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Completeness)
}

@(test)
retained_uncovered_report_preserves_first_event :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Close_Brace, span = {1, 1, 2}},
		{kind = .EOF, span = {1, 2, 2}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 2}, tokens = {0, 3}},
		{kind = .Region, parent = 1, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Block_Statement, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, scope_error := artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	input := Retained_Check_Input{checker = checker, tree = tree, snapshot = snapshot, scope = scope, node = 2, scratch = context.allocator}
	report: Uncovered_Report
	testing.expect_value(t, retained_uncovered_node(input, &report), Error.Uncovered_Construct)
	input.node = 3
	testing.expect_value(t, retained_uncovered_node(input, &report), Error.Uncovered_Construct)
	testing.expect_value(t, report.first_kind, syntax.Kind.Region)
	testing.expect_value(t, report.first, source.Span{1, 0, 2})
	testing.expect_value(t, report.first_origin, Retained_Uncovered_Origin{})
	builtins: [1]Builtin_Uncovered
	captured := Uncovered_Report{builtins = builtins[:], capture_origin = true}
	first_site := #location()
	builtin_error := retained_uncovered_builtin(input, Builtin_ID(1), &captured)
	testing.expect_value(t, builtin_error, Error.Uncovered_Construct)
	testing.expect_value(t, captured.first_origin.procedure, first_site.procedure)
	testing.expect_value(t, captured.first_origin.file, first_site.file_path)
	testing.expect_value(t, captured.first_origin.line, first_site.line + 1)
	first_origin := captured.first_origin
	testing.expect_value(t, retained_uncovered_node(input, &captured), Error.Uncovered_Construct)
	testing.expect_value(t, captured.first_origin, first_origin)
	expression_report := Uncovered_Report{capture_origin = true}
	expression_site := #location()
	_, expression_error := retained_expr_uncovered(input, &expression_report)
	testing.expect_value(t, expression_error, Error.Uncovered_Construct)
	testing.expect_value(t, expression_report.first_origin.procedure, expression_site.procedure)
	testing.expect_value(t, expression_report.first_origin.file, expression_site.file_path)
	testing.expect_value(t, expression_report.first_origin.line, expression_site.line + 1)
}
