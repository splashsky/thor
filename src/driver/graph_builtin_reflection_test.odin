package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_reflection_dynamic_typeid and m3builtin_reflection_dynamic_typeid_wrapped.
@(test)
retained_reflection_resolves_collected_runtime_helper :: proc(t: ^testing.T) {
	runtime_bundle := check_text("runtime.odin", "package r\nType_Info :: struct {}\n__type_info_of :: proc(t: typeid) -> ^Type_Info { return nil }\n", context.allocator,
	                             Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&runtime_bundle)
	client_bundle := check_text("client.odin", "package p\nf :: proc(t: typeid) { _ = type_info_of((t)) }\n", context.allocator,
	                            Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&client_bundle)
	if !testing.expect(t, runtime_bundle.front_parsed != nil && client_bundle.front_parsed != nil) {return}
	runtime_nodes := (^Parsed_Unit_Data)(runtime_bundle.front_parsed).file_nodes
	client_nodes := (^Parsed_Unit_Data)(client_bundle.front_parsed).file_nodes
	runtime_tree, runtime_tree_error := syntax.create_tree(runtime_bundle.snapshot, runtime_bundle.front_input[:runtime_bundle.front_input_count], runtime_nodes, context.allocator)
	if !testing.expect_value(t, runtime_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&runtime_tree)
	client_tree, client_tree_error := syntax.create_tree(client_bundle.snapshot, client_bundle.front_input[:client_bundle.front_input_count], client_nodes, context.allocator)
	if !testing.expect_value(t, client_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&client_tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	runtime, _ := semantic.artifact_scope(artifact, universe, .Package)
	runtime_file, _ := semantic.artifact_scope(artifact, runtime, .File)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	declarations: [2]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, runtime, runtime_file, runtime_bundle.snapshot, runtime_tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 2) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, runtime_file, declaration), semantic.Error.None) {return}
	}
	before, before_error := semantic.symbol_type(artifact, declarations[1].symbol)
	testing.expect_value(t, before_error, semantic.Error.None)
	testing.expect_value(t, before, semantic.Type_ID(0))
	typeid_symbol, _ := semantic.lookup_name(artifact, universe, "typeid")
	typeid_type, _ := semantic.symbol_type(artifact, typeid_symbol)
	variable, _ := semantic.artifact_symbol(artifact, "t", scope, .Variable, typeid_type, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, variable, .Variable), semantic.Error.None) {return}
	owner, _ := semantic.artifact_symbol(artifact, "owner", pkg, .Procedure, 0, false, {})
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = runtime_file, snapshot = runtime_bundle.snapshot, tree = runtime_tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = client_tree, scope = scope, snapshot = client_bundle.snapshot,
		runtime_scope = runtime, retention_owner = owner, declaration_files = files[:],
		description = description, scratch = context.allocator,
	}
	for node, i in client_nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		result, error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, error == .None, "reflection: %v at %v", error, report.first_kind) {return}
		testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
		info_type, _ := semantic.symbol_type(artifact, declarations[0].symbol)
		expected, _ := semantic.artifact_pointer(artifact, info_type)
		equal, equal_error := semantic.types_equal(artifact, result.type, expected)
		testing.expect_value(t, equal_error, semantic.Error.None)
		testing.expect(t, equal)
		helper_type, helper_error := semantic.symbol_type(artifact, declarations[1].symbol)
		testing.expect_value(t, helper_error, semantic.Error.None)
		testing.expect(t, helper_type != 0)
		count, count_error := semantic.retention_dependency_count(artifact)
		testing.expect_value(t, count_error, semantic.Error.None)
		has_helper := false
		for index in 0..<count {
			dependency, dependency_error := semantic.retention_dependency_at(artifact, index)
			testing.expect_value(t, dependency_error, semantic.Error.None)
			if dependency.symbol == declarations[1].symbol && dependency.reason == .Runtime_Support {has_helper = true}
		}
		testing.expect(t, has_helper)
		return
	}
	testing.expect(t, false)
}

// Reference: m3builtin_reflection_runtime_binding and m3builtin_reflection_runtime_binding_wrapped.
@(test)
retained_reflection_resolves_checked_runtime_declaration :: proc(t: ^testing.T) {
	runtime_bundle := check_text("runtime.odin", "package r\nType_Info :: struct {}\n", context.allocator,
	                             Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&runtime_bundle)
	client_bundle := check_text("client.odin", "package p\nf :: proc() {_ = type_info_of(int); _ = typeid_of(int)}\n", context.allocator,
	                            Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&client_bundle)
	if !testing.expect(t, runtime_bundle.front_parsed != nil && client_bundle.front_parsed != nil &&
	                      !runtime_bundle.has_errors && !client_bundle.has_errors) {return}
	runtime_nodes := (^Parsed_Unit_Data)(runtime_bundle.front_parsed).file_nodes
	client_nodes := (^Parsed_Unit_Data)(client_bundle.front_parsed).file_nodes
	runtime_tree, runtime_tree_error := syntax.create_tree(runtime_bundle.snapshot, runtime_bundle.front_input[:runtime_bundle.front_input_count], runtime_nodes, context.allocator)
	if !testing.expect_value(t, runtime_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&runtime_tree)
	client_tree, client_tree_error := syntax.create_tree(client_bundle.snapshot, client_bundle.front_input[:client_bundle.front_input_count], client_nodes, context.allocator)
	if !testing.expect_value(t, client_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&client_tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	runtime, _ := semantic.artifact_scope(artifact, universe, .Package)
	runtime_file, _ := semantic.artifact_scope(artifact, runtime, .File)
	runtime_procedure, _ := semantic.artifact_scope(artifact, runtime_file, .Procedure)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	declarations: [1]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, runtime, runtime_file, runtime_bundle.snapshot, runtime_tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 1) {return}
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, runtime_file, declarations[0]), semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = runtime_file, snapshot = runtime_bundle.snapshot, tree = runtime_tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = client_tree, scope = scope, snapshot = client_bundle.snapshot,
		runtime_scope = runtime, declaration_files = files[:], description = description, scratch = context.allocator,
	}
	found := 0
	for node, i in client_nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		uncovered: [4]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = uncovered[:]}
		result, error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, error == .None, "call %d: %v at %v", found, error, report.first_kind) {return}
		testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
		input.scope = runtime_procedure
		runtime_result, runtime_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, runtime_error, semantic.Error.None)
		testing.expect_value(t, runtime_result.mode, semantic.Addressing_Mode.Value)
		same_result, same_error := semantic.types_equal(artifact, runtime_result.type, result.type)
		testing.expect_value(t, same_error, semantic.Error.None)
		testing.expect(t, same_result)
		input.scope = scope
		if found == 0 {
			info_type, info_error := semantic.symbol_type(artifact, declarations[0].symbol)
			if !testing.expect_value(t, info_error, semantic.Error.None) {return}
			expected, _ := semantic.artifact_pointer(artifact, info_type)
			equal, equal_error := semantic.types_equal(artifact, result.type, expected)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
		} else {
			typeid_symbol, _ := semantic.lookup_name(artifact, universe, "typeid")
			expected, _ := semantic.symbol_type(artifact, typeid_symbol)
			equal, equal_error := semantic.types_equal(artifact, result.type, expected)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
		}
		found += 1
	}
	testing.expect_value(t, found, 2)
}

// Reference: m3builtin_reflection_typing and m3builtin_reflection_typing_wrapped.
@(test)
retained_reflection_uses_selected_runtime_type_and_checks_arguments :: proc(t: ^testing.T) {
	Example :: struct {
		expression: string,
		pointer, invalid: bool,
		message: string,
		column, end_column: u64,
	}
	for example in ([?]Example{
		{"type_info_of(int)", true, false, "", 0, 0},
		{"type_info_of((int))", true, false, "", 0, 0},
		{"typeid_of(int)", false, false, "", 0, 0},
		{"typeid_of(([3]int))", false, false, "", 0, 0},
		{"type_info_of(typeid_of(int))", true, false, "", 0, 0},
		{"type_info_of(n)", false, true, "Expected a type or typeid for 'type_info_of'", 38, 39},
		{"type_info_of((n))", false, true, "Expected a type or typeid for 'type_info_of'", 38, 41},
		{"typeid_of(1)", false, true, "Expected a type for 'typeid_of'", 35, 36},
		{"typeid_of((1))", false, true, "Expected a type for 'typeid_of'", 35, 38},
		{"typeid_of(t)", false, true, "Expected a type for 'typeid_of'", 35, 36},
		{"typeid_of((t))", false, true, "Expected a type for 'typeid_of'", 35, 38},
	}) {
		buffer: [256]u8
		at := copy(buffer[:], "package p\nf :: proc(n: int) { _ = ")
		at += copy(buffer[at:], example.expression)
		at += copy(buffer[at:], " }\n")
		text := string(buffer[:at])
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		call: syntax.Node_ID
		for node, i in nodes {
			if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, call != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		runtime, _ := semantic.artifact_scope(artifact, universe, .Package)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
		members, _ := semantic.artifact_scope(artifact, runtime, .Block)
		info_type, _ := semantic.artifact_struct(artifact, members)
		_, _ = semantic.artifact_symbol(artifact, "Type_Info", runtime, .Type_Name, info_type, false, {})
		description := default_check_description()
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
		int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
		int_type, _ := semantic.symbol_type(artifact, int_symbol)
		n, _ := semantic.artifact_symbol(artifact, "n", scope, .Variable, int_type, false, {})
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, n, .Variable), semantic.Error.None) {return}
		value_typeid_symbol, _ := semantic.lookup_name(artifact, universe, "typeid")
		value_typeid_type, _ := semantic.symbol_type(artifact, value_typeid_symbol)
		typeid_value, _ := semantic.artifact_symbol(artifact, "t", scope, .Variable, value_typeid_type, false, {})
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, typeid_value, .Variable), semantic.Error.None) {return}
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = call, snapshot = bundle.snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		uncovered: [4]semantic.Builtin_Uncovered
		report := semantic.Uncovered_Report{builtins = uncovered[:]}
		_, missing := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, missing, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		input.runtime_scope = runtime
		result, error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, error == .None, "%s: %v", example.expression, error) {return}
		if example.invalid {
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Invalid)
			if !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].message, example.message)
			start, _ := source.locate(bundle.snapshot, messages[0].primary.start)
			end, _ := source.locate(bundle.snapshot, messages[0].primary.end)
			testing.expect_value(t, start.column, example.column)
			testing.expect_value(t, end.column, example.end_column)
			input.diagnostics = nil
			_, without_sink := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value)
			testing.expect_value(t, sink.message_count, 0)
			expected: semantic.Type_ID
			if example.pointer {
				expected, _ = semantic.artifact_pointer(artifact, info_type)
			} else {
				typeid_symbol, _ := semantic.lookup_name(artifact, universe, "typeid")
				expected, _ = semantic.symbol_type(artifact, typeid_symbol)
			}
			equal, equal_error := semantic.types_equal(artifact, result.type, expected)
			testing.expect_value(t, equal_error, semantic.Error.None)
			testing.expect(t, equal)
			if example.expression == "type_info_of(int)" ||
			   example.expression == "typeid_of(int)" ||
			   example.expression == "type_info_of(typeid_of(int))" {
				owner, _ := semantic.artifact_symbol(artifact, "owner", pkg, .Procedure, 0, false, {})
				input.retention_owner = owner
				if example.expression == "type_info_of(typeid_of(int))" {
					_, absent_helper := semantic.check_retained_expression(input, &report)
					testing.expect_value(t, absent_helper, semantic.Error.Uncovered_Construct)
					params, _ := semantic.artifact_scope(artifact, runtime, .Block)
					results, _ := semantic.artifact_scope(artifact, runtime, .Block)
					procedure, _ := semantic.artifact_proc(artifact, params, results, "")
					_, _ = semantic.artifact_symbol(artifact, "__type_info_of", runtime, .Procedure, procedure, false, {})
				}
				_, retained_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, retained_error, semantic.Error.None)
				if example.expression == "type_info_of(typeid_of(int))" {
					runtime_procedure, _ := semantic.artifact_scope(artifact, runtime, .Procedure)
					input.scope = runtime_procedure
					nested_result, nested_error := semantic.check_retained_expression(input, &report)
					testing.expect_value(t, nested_error, semantic.Error.None)
					testing.expect_value(t, nested_result.mode, semantic.Addressing_Mode.Value)
					input.scope = scope
				}
				count, count_error := semantic.retention_dependency_count(artifact)
				testing.expect_value(t, count_error, semantic.Error.None)
				want := 2 if example.expression == "type_info_of(int)" else 1
				if example.expression == "type_info_of(typeid_of(int))" {want = 4}
				testing.expect(t, count >= want)
				has_helper := false
				type_info_count := 0
				for index in 0..<count {
					dependency, dependency_error := semantic.retention_dependency_at(artifact, index)
					testing.expect_value(t, dependency_error, semantic.Error.None)
					testing.expect_value(t, dependency.owner, owner)
					if dependency.reason == .Runtime_Support {has_helper = true}
					if dependency.reason == .Type_Info {type_info_count += 1}
				}
				testing.expect_value(t, has_helper, want == 4)
				testing.expect(t, type_info_count >= want - (1 if want == 4 else 0))
			}
		}
	}
}
