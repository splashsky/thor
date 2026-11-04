package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_type_parameter.
@(test)
retained_generic_record_from_parsed_declaration :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nBox :: struct(T: typeid) {value: T}\nx :: Box(i32)\na :: Box + true\nb :: (Box) + true\nAlias :: Box\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	call := syntax.Node_ID(0)
	binaries: [2]syntax.Node_ID
	binary_count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}
		if node.kind == .Binary_Expression && binary_count < len(binaries) {
			binaries[binary_count] = syntax.Node_ID(i + 1)
			binary_count += 1
		}
	}
	if !testing.expect(t, call != 0) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [5]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[4]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
	again, again_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, value.type)
	testing.expect_value(t, binary_count, 2)
	for binary in binaries {
		input.node = binary
		_, unsupported := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, unsupported, semantic.Error.Uncovered_Construct)
	}
	_, alias_error := semantic.retained_resolve_declaration(input, declarations[4].symbol, &report)
	testing.expect_value(t, alias_error, semantic.Error.Uncovered_Construct)
}

// Reference: m3generics_record_constant_parameter and m3generics_record_where.
@(test)
retained_generic_record_binds_constant_parameters :: proc(t: ^testing.T) {
	text := "package p\nBuffer :: struct(T: typeid, N: int) where N > 0, (N < 5) {data: [N]T}\nx :: Buffer(i32, 3)\ny :: (Buffer)(i32, (1 + 2))\nz :: Buffer(i32, 4)\nzero :: Buffer(i32, 0)\nexcess :: Buffer(i32, 5)\nbad :: Buffer(i32, true)\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [6]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && count < len(calls) {
			calls[count] = syntax.Node_ID(i + 1)
			count += 1
		}
	}
	if !testing.expect_value(t, count, 6) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [7]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 7) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, number_reader = reader,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		retention_owner = declarations[1].symbol,
	}
	report: semantic.Uncovered_Report
	values: [3]semantic.Retained_Operand
	for i in 0..<3 {
		input.node = calls[i]
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		values[i] = value
	}
	testing.expect(t, values[0].type != 0 && values[0].type == values[1].type)
	testing.expect(t, values[0].type != values[2].type)
	instance, _ := semantic.type_info(artifact, values[0].type)
	base, _ := semantic.type_info(artifact, instance.elem_a)
	field, field_error := semantic.lookup_name(artifact, base.members, "data")
	if !testing.expect_value(t, field_error, semantic.Error.None) {return}
	field_type, _ := semantic.symbol_type(artifact, field)
	array, _ := semantic.type_info(artifact, field_type)
	testing.expect_value(t, array.kind, semantic.Type_Kind.Array)
	testing.expect_value(t, array.count, u64(3))
	dependency_count, dependency_error := semantic.retention_dependency_count(artifact)
	testing.expect_value(t, dependency_error, semantic.Error.None)
	testing.expect(t, dependency_count > 0)
	for i in 0..<dependency_count {
		dependency, _ := semantic.retention_dependency_at(artifact, i)
		testing.expect_value(t, dependency.symbol, declarations[0].symbol)
	}
	for i in 3..<6 {
		input.node = calls[i]
		_, unsupported := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, unsupported, semantic.Error.Uncovered_Construct)
	}
}

// Reference: m3generics_record_nested_fields.
@(test)
retained_generic_record_resolves_field_types_and_dependencies :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nBox :: struct(T: typeid) {value: ^T, extra: Named}\nx :: Box(i32)\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	call := syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, call != 0) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [2]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	named_type, _ := semantic.artifact_integer(artifact, false, 8)
	named, _ := semantic.artifact_symbol(artifact, "Named", pkg, .Type_Name, named_type, false, {})
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		retention_owner = declarations[1].symbol,
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	instance, _ := semantic.type_info(artifact, value.type)
	base, _ := semantic.type_info(artifact, instance.elem_a)
	value_field, field_error := semantic.lookup_name(artifact, base.members, "value")
	testing.expect_value(t, field_error, semantic.Error.None)
	field_type, _ := semantic.symbol_type(artifact, value_field)
	pointer, _ := semantic.type_info(artifact, field_type)
	testing.expect_value(t, pointer.kind, semantic.Type_Kind.Pointer)
	int_symbol, _ := semantic.lookup_name(artifact, file, "i32")
	integer, _ := semantic.symbol_type(artifact, int_symbol)
	equal, equal_error := semantic.types_equal(artifact, pointer.elem_a, integer)
	testing.expect_value(t, equal_error, semantic.Error.None)
	testing.expect(t, equal)
	count, count_error := semantic.retention_dependency_count(artifact)
	testing.expect_value(t, count_error, semantic.Error.None)
	if testing.expect_value(t, count, 2) {
		call_dependency, _ := semantic.retention_dependency_at(artifact, 0)
		field_dependency, _ := semantic.retention_dependency_at(artifact, 1)
		testing.expect_value(t, field_dependency.owner, declarations[0].symbol)
		testing.expect_value(t, field_dependency.symbol, named)
		testing.expect_value(t, call_dependency.owner, declarations[1].symbol)
		testing.expect_value(t, call_dependency.symbol, declarations[0].symbol)
	}
}

// Reference: m3generics_record_union.
@(test)
retained_generic_union_checks_instantiated_variants :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nChoice :: union(T: typeid) {T, string}\nx :: Choice(i32)\nbad :: Choice(string)\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [2]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && count < len(calls) {
			calls[count] = syntax.Node_ID(i + 1)
			count += 1
		}
	}
	if !testing.expect_value(t, count, 2) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [3]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 3) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = calls[0], snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	instance, _ := semantic.type_info(artifact, value.type)
	base, _ := semantic.type_info(artifact, instance.elem_a)
	testing.expect_value(t, base.kind, semantic.Type_Kind.Union)
	again, again_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, value.type)
	input.node = calls[1]
	_, duplicate_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, duplicate_error, semantic.Error.Uncovered_Construct)
}

// Reference: m3generics_record_multiple_types.
@(test)
retained_generic_record_orders_type_parameters :: proc(t: ^testing.T) {
	for style in ([?]int{0, 1, 2, 3}) {
		text := "package p\nPair :: struct(T, U: typeid) {first: T, second: U}\nx :: Pair(i32, u64)\ny :: (Pair when true else Pair)((i32), (u64))\nz :: Pair(u64, i32)\nbad :: Pair(i32)\n"
		if style == 1 {
			text = "package p\nPair :: struct(T: typeid, U: typeid) {first: T, second: U}\nx :: Pair(i32, u64)\ny :: (auto_cast Pair)((i32), (u64))\nz :: Pair(u64, i32)\nbad :: Pair(i32)\n"
		} else if style == 2 {
			text = "package p\nPair :: (struct($T: typeid, $U: typeid) {first: T, second: U})\nx :: Pair(i32, u64)\ny :: (Pair)((i32), (u64))\nz :: Pair(u64, i32)\nbad :: Pair(i32)\n"
		} else if style == 3 {
			text = "package p\nPair :: struct(T, U: (typeid)) {first: T, second: U}\nx :: Pair(i32, u64)\ny :: (Pair)((i32), (u64))\nz :: Pair(u64, i32)\nbad :: Pair(i32)\n"
		}
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		calls: [4]syntax.Node_ID
		count := 0
		for node, i in nodes {
			if node.kind == .Call_Expression && count < len(calls) {
				calls[count] = syntax.Node_ID(i + 1)
				count += 1
			}
		}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [5]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if testing.expect_value(t, count, 4) &&
		   testing.expect_value(t, collection_error, semantic.Error.None) &&
		   testing.expect_value(t, collected.count, 5) {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			}
			report: semantic.Uncovered_Report
			if style == 3 {
				for call in calls {
					input.node = call
					_, unsupported := semantic.check_retained_expression(input, &report)
					testing.expect_value(t, unsupported, semantic.Error.Uncovered_Construct)
				}
			} else {
				results: [3]semantic.Retained_Operand
				for i in 0..<3 {
					input.node = calls[i]
					value, error := semantic.check_retained_expression(input, &report)
					testing.expect_value(t, error, semantic.Error.None)
					results[i] = value
				}
				testing.expect(t, results[0].type != 0 && results[0].type == results[1].type)
				testing.expect(t, results[0].type != results[2].type)
				input.node = calls[3]
				_, missing_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
