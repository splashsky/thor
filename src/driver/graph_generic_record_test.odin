package driver

import "../semantic"
import "../diagnostic"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_type_parameter.
@(test)
retained_generic_record_from_parsed_declaration :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\nBox :: struct(T: typeid) {value: T}\nx :: Box(i32)\na :: Box + true\nb :: (Box) + true\nAlias :: Box\nbad :: Box(^[268435456]u8)\nwrapped :: (Box)((^[268435456]u8))\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [3]syntax.Node_ID
	call_count := 0
	binaries: [2]syntax.Node_ID
	binary_count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && call_count < len(calls) {
			calls[call_count] = syntax.Node_ID(i + 1)
			call_count += 1
		}
		if node.kind == .Binary_Expression && binary_count < len(binaries) {
			binaries[binary_count] = syntax.Node_ID(i + 1)
			binary_count += 1
		}
	}
	if !testing.expect_value(t, call_count, len(calls)) {return}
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
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[4]), semantic.Error.None)
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = calls[0], snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:], number_reader = reader,
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
	again, again_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, value.type)
	for call in calls[1:] {
		input.node = call
		_, oversized_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, oversized_error, semantic.Error.Uncovered_Construct)
	}
	testing.expect_value(t, binary_count, 2)
	for binary in binaries {
		input.node = binary
		_, unsupported := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, unsupported, semantic.Error.Uncovered_Construct)
	}
	_, alias_error := semantic.retained_resolve_declaration(input, declarations[4].symbol, &report)
	testing.expect_value(t, alias_error, semantic.Error.Uncovered_Construct)
}

@(private="package")
retained_generic_recursive_record_test :: proc(t: ^testing.T, text: string, header_length: int, is_union: bool, expected_size: u64 = 16) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [2]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && node.span.start >= u64(header_length) && count < len(calls) {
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
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	input.node = calls[0]
	first, error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	input.node = calls[1]
	second, second_error := semantic.check_retained_expression(input, &report)
	if !testing.expect_value(t, second_error, semantic.Error.None) {return}
	testing.expect_value(t, first.mode, semantic.Addressing_Mode.Type)
	testing.expect_value(t, first.type, second.type)
	instance, _ := semantic.type_info(artifact, first.type)
	base, _ := semantic.type_info(artifact, instance.elem_a)
	if is_union {
		testing.expect_value(t, base.kind, semantic.Type_Kind.Union)
		_, _, size_error := semantic.type_extent(artifact, first.type, input.description)
		testing.expect_value(t, size_error, semantic.Error.None)
		return
	}
	field, field_error := semantic.lookup_name(artifact, base.members, "next")
	if !testing.expect_value(t, field_error, semantic.Error.None) {return}
	field_type, _ := semantic.symbol_type(artifact, field)
	pointer, _ := semantic.type_info(artifact, field_type)
	testing.expect_value(t, pointer.kind, semantic.Type_Kind.Pointer)
	testing.expect_value(t, pointer.elem_a, first.type)
	size, _, size_error := semantic.type_extent(artifact, first.type, input.description)
	testing.expect_value(t, size_error, semantic.Error.None)
	testing.expect_value(t, size, expected_size)
}

// Reference: m3generics_record_recursive.
@(test)
retained_generic_record_reuses_recursive_pointer_instance :: proc(t: ^testing.T) {
	header :: "package p\nNode :: struct(T: typeid) {value: T, next: ^Node(T)}\n"
	retained_generic_recursive_record_test(t, header + "a :: Node(int)\nb :: (Node)((int))\n", len(header), false)
}

// Reference: m3generics_record_composite_argument.
@(test)
retained_generic_record_reuses_composite_argument_instance :: proc(t: ^testing.T) {
	header :: "package p\nNode :: struct(T: typeid) {value: T, next: ^Node(T)}\n"
	retained_generic_recursive_record_test(t, header + "a :: Node([]int)\nb :: (Node)(([]int))\n", len(header), false, 24)
}

// Reference: m3generics_record_procedure_argument.
@(test)
retained_generic_record_reuses_procedure_argument_instance :: proc(t: ^testing.T) {
	header :: "package p\nNode :: struct(T: typeid) {value: T, next: ^Node(T)}\n"
	retained_generic_recursive_record_test(t, header + "a :: Node(proc(first: int))\nb :: (Node)((proc(second: int)))\n", len(header), false)
}

// Reference: m3generics_record_arity_few and m3generics_record_arity_many, including wrapped forms.
@(test)
retained_generic_record_reports_arity :: proc(t: ^testing.T) {
	for text, index in ([?]string{
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: Box(int)\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: (Box)((int))\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: Box(int, true, int)\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: (Box)((int), (true), (int))\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: Box()\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: (Box)()\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: Box(nope)\n",
		"package p\nBox :: struct(T: typeid, N: int) {value: T}\nx :: Box(T=int)\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		call := syntax.Node_ID(0)
		for node, i in nodes {if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			messages: [2]diagnostic.Message
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
			}
			report: semantic.Uncovered_Report
			value, error := semantic.check_retained_expression(input, &report)
			if index >= 6 {
				testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			} else if testing.expect_value(t, error, semantic.Error.None) &&
			          testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid) &&
			          testing.expect_value(t, sink.message_count, 1) {
				expected := "Too few polymorphic type arguments, expected 2, got 1" if index < 2 else "Too many polymorphic type arguments, expected 2, got 3"
				if index >= 4 {expected = "Too few polymorphic type arguments, expected 2, got 0"}
				testing.expect_value(t, messages[0].code, "SEM062")
				testing.expect_value(t, messages[0].message, expected)
				call_node, _ := syntax.node(tree, call)
				testing.expect_value(t, messages[0].primary, call_node.span)
				if index == 0 {
					output: [1024]u8
					size, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:])
					testing.expect_value(t, render_error, diagnostic.Render_Error.None)
					expected_text := "input.odin(3:6) Error: Too few polymorphic type arguments, expected 2, got 1 \n\tx :: Box(int) \n\t     ^~~~~~~^ \n"
					testing.expect_value(t, string(output[:size]), expected_text)
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}

// Reference: m3generics_union_recursive.
@(test)
retained_generic_union_reuses_recursive_pointer_instance :: proc(t: ^testing.T) {
	header :: "package p\nList :: union(T: typeid) {T, ^List(T)}\n"
	retained_generic_recursive_record_test(t, header + "x :: List(int)\ny :: (List)((int))\n", len(header), true)
}

// Reference: m3generics_cycle_bare, m3generics_cycle_wrapped, m3generics_cycle_zero_array and m3generics_cycle_union.
@(test)
retained_generic_record_reports_value_cycles :: proc(t: ^testing.T) {
	for text, index in ([?]string{
		"package p\nBad :: struct(T: typeid, N: i8) {value: Bad(T, N)}\na :: Bad(int, -1)\n",
		"package p\nBad :: struct(T: typeid, N: i8) {value: (Bad)((T), (N))}\na :: (Bad)((int), (-1))\n",
		"package p\nBad :: struct(T: typeid) {value: [0]Bad(T)}\na :: Bad(int)\n",
		"package p\nBad :: union(T: typeid) {T, Bad(T)}\na :: Bad(int)\n",
		"package p\nBad :: union(T: typeid) {T, (Bad)((T))}\na :: (Bad)((int))\n",
		"package p\nBad :: struct(T: typeid) {value: Bad(T)}\na :: Bad([]int)\n",
		"package p\nBad :: struct(T: typeid) {value: (Bad)((T))}\na :: (Bad)(([]int))\n",
		"package p\nBad :: struct(T: typeid) {value: Bad(T), huge: [268435456]u8}\na :: Bad(int)\n",
		"package p\nBad :: struct(T: typeid) {value: Bad(T), huge: ^[268435456]u8}\na :: Bad(int)\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		call := syntax.Node_ID(0)
		for node, i in nodes {if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
			reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:], number_reader = reader,
			}
			report: semantic.Uncovered_Report
			_, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			messages: [1]diagnostic.Message
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &sink
			value, diagnosed := semantic.check_retained_expression(input, &report)
			if index >= 7 {
				testing.expect_value(t, diagnosed, semantic.Error.Uncovered_Construct)
				testing.expect_value(t, sink.message_count, 0)
			} else if testing.expect_value(t, diagnosed, semantic.Error.None) &&
			          testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid) &&
			          testing.expect_value(t, sink.message_count, 1) {
				expected := "Illegal type declaration cycle of `Bad($T=int, $N=-1)`" if index < 2 else "Illegal type declaration cycle of `Bad($T=int)`"
				if index >= 5 {expected = "Illegal type declaration cycle of `Bad($T=[]int)`"}
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary.start, u64(17))
				testing.expect_value(t, messages[0].primary.end, u64(17))
				if index == 0 {
					output: [1024]u8
					size, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:])
					testing.expect_value(t, render_error, diagnostic.Render_Error.None)
					expected_text := "input.odin(2:8) Error: Illegal type declaration cycle of `Bad($T=int, $N=-1)` \n\tBad :: struct(T: typeid, N: i8) {value: Bad(T, N)} \n\t       ^ \n"
					testing.expect_value(t, string(output[:size]), expected_text)
					records := [?]diagnostic.Reference_Record{{messages[0], bundle.snapshot, false}}
					size, render_error = diagnostic.render_reference_json(records[:], output[:])
					testing.expect_value(t, render_error, diagnostic.Render_Error.None)
					expected_json := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"input.odin\",\n\t\t\t\t\"offset\": 17,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 8,\n\t\t\t\t\"end_column\": 8\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Illegal type declaration cycle of `Bad($T=int, $N=-1)`\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
					testing.expect_value(t, string(output[:size]), expected_json)
				}
				_, repeated := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, repeated, semantic.Error.Uncovered_Construct)
				messages[0].primary = {1, 0, 0}
				_, other_cycle := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, other_cycle, semantic.Error.Uncovered_Construct)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}

@(private="package")
retained_generic_mutual_record_test :: proc(t: ^testing.T, text: string, header_length: int, expected: semantic.Error) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [2]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && node.span.start >= u64(header_length) && count < len(calls) {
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
	declarations: [4]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 4) {return}
	for i in 0..<2 {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None)
	}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	values: [2]semantic.Retained_Operand
	for call in calls {
		input.node = call
		value, error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, error, expected)
		if error != .None {continue}
		if call == calls[0] {values[0] = value} else {values[1] = value}
	}
	if expected != .None {return}
	for value, i in values {
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
		instance, info_error := semantic.type_info(artifact, value.type)
		if !testing.expect_value(t, info_error, semantic.Error.None) {return}
		base, base_error := semantic.type_info(artifact, instance.elem_a)
		if !testing.expect_value(t, base_error, semantic.Error.None) {return}
		field, field_error := semantic.lookup_name(artifact, base.members, "peer")
		if !testing.expect_value(t, field_error, semantic.Error.None) {return}
		field_type, _ := semantic.symbol_type(artifact, field)
		pointer, _ := semantic.type_info(artifact, field_type)
		testing.expect_value(t, pointer.kind, semantic.Type_Kind.Pointer)
		testing.expect_value(t, pointer.elem_a, values[1 - i].type)
	}
}

// Reference: m3generics_record_mutual_recursive.
@(test)
retained_generic_record_reuses_mutually_recursive_instances :: proc(t: ^testing.T) {
	header :: "package p\nLeft :: struct(T: typeid) {peer: ^Right(T)}\nRight :: struct(T: typeid) {peer: ^Left(T)}\n"
	retained_generic_mutual_record_test(t, header + "x :: Left(int)\ny :: (Right)((int))\n", len(header), .None)
}

@(test)
retained_generic_record_does_not_reuse_unproven_recursive_dependents :: proc(t: ^testing.T) {
	header :: "package p\nA :: struct(T: typeid) {peer: ^B(T), bad: Missing}\nB :: struct(T: typeid) {peer: ^A(T)}\n"
	retained_generic_mutual_record_test(t, header + "x :: A(int)\ny :: B(int)\n", len(header), .Uncovered_Construct)
}

// Reference: m3generics_record_where_false.
@(test)
retained_generic_record_reports_false_constraints :: proc(t: ^testing.T) {
	text := "package p\nBare :: struct(T: typeid, N: i8) where N>0 {value: T}\nWrapped :: struct(T: typeid, N: i8) where (N > 0) {value: T}\na :: Bare(i32, -1)\nb :: (Wrapped)(i32, (-1))\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [4]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 4) {return}
	for i in 0..<2 {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None)
	}
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	messages: [2]diagnostic.Message
	notes: [16]string
	storage: [4096]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, number_reader = reader,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		diagnostics = &sink,
	}
	report: semantic.Uncovered_Report
	input.node = calls[0]
	sink.notes = notes[:0]
	_, exhausted := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, exhausted, semantic.Error.Exhausted)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, sink.note_count, 0)
	testing.expect_value(t, sink.text_count, 0)
	sink.notes = notes[:]
	for call in calls {
		input.node = call
		value, error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	}
	if !testing.expect_value(t, sink.message_count, 2) {return}
	testing.expect_value(t, messages[0].message, "'where' clause evaluated to false:\n\tN > 0")
	testing.expect_value(t, messages[1].message, "'where' clause evaluated to false:\n\t(N > 0)")
	for message, i in messages {
		if !testing.expect_value(t, len(message.notes), 5) {return}
		testing.expect_value(t, message.notes[0], " ")
		testing.expect_value(t, message.notes[1], "\tWith the following definitions:")
		testing.expect_value(t, message.notes[2], "\t\tN : i8 : -1;")
		testing.expect_value(t, message.notes[3], "\t\tT :: i32;")
		expected_location := "input.odin(2:9) at caller location" if i == 0 else "input.odin(3:12) at caller location"
		testing.expect_value(t, message.notes[4], expected_location)
	}
	output: [4096]u8
	size, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:])
	testing.expect_value(t, render_error, diagnostic.Render_Error.None)
	expected := "input.odin(2:40) Error: 'where' clause evaluated to false: \n\tN > 0 \n\tBare :: struct(T: typeid, N: i8) where N>0 {value: T} \n\t                                       ^~^ \n \n\tWith the following definitions: \n\t\tN : i8 : -1; \n\t\tT :: i32; \ninput.odin(2:9) at caller location \n"
	testing.expect_value(t, string(output[:size]), expected)
	records := [?]diagnostic.Reference_Record{{messages[0], bundle.snapshot, false}}
	size, render_error = diagnostic.render_reference_json(records[:], output[:])
	testing.expect_value(t, render_error, diagnostic.Render_Error.None)
	expected_json := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"input.odin\",\n\t\t\t\t\"offset\": 49,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 40,\n\t\t\t\t\"end_column\": 43\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"'where' clause evaluated to false:\",\n\t\t\t\t\"\\tN > 0\",\n\t\t\t\t\"\",\n\t\t\t\t\"\\tWith the following definitions:\",\n\t\t\t\t\"\\t\\tN : i8 : -1;\",\n\t\t\t\t\"\\t\\tT :: i32;\",\n\t\t\t\t\"input.odin(2:9) at caller location\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(output[:size]), expected_json)
	input.node = calls[0]
	_, repeated_error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, repeated_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 2)
}

// Reference: m3generics_record_where_order.
@(test)
retained_generic_record_orders_false_constraint_definitions :: proc(t: ^testing.T) {
	text := "package p\nBox :: struct(Z, A, T, N, Aa, B, Q, I, J, K, L, M, O, P, R: int) where false {value: int}\nx :: Box(1,2,3,4,5,6,7,8,9,10,11,12,13,14,15)\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	call := syntax.Node_ID(0)
	for node, i in nodes {if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}}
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
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	messages: [1]diagnostic.Message
	notes: [20]string
	storage: [4096]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot, number_reader = reader,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		diagnostics = &sink,
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, 1) || !testing.expect_value(t, len(messages[0].notes), 18) {return}
	expected := [?]string{
		"\t\tT : int : 3;", "\t\tI : int : 8;", "\t\tB : int : 6;", "\t\tK : int : 10;",
		"\t\tL : int : 11;", "\t\tA : int : 2;", "\t\tZ : int : 1;", "\t\tP : int : 14;",
		"\t\tN : int : 4;", "\t\tR : int : 15;", "\t\tAa : int : 5;", "\t\tM : int : 12;",
		"\t\tQ : int : 7;", "\t\tJ : int : 9;", "\t\tO : int : 13;",
	}
	for note, i in expected {testing.expect_value(t, messages[0].notes[i + 2], note)}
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

		// Reference: m3_generic_bool_parameters.
		@(test)
		retained_generic_aggregate_boolean_parameters :: proc(t: ^testing.T) {
			text := "package p\nS :: struct(B: bool, T: typeid) {x: T}\nU :: union(B: bool, T: typeid) {T}\na :: S(true, int)\nb :: S(!false, int)\nc :: S(false, int)\nd :: U(true, int)\ne :: U(!false, int)\nf :: U(false, int)\n"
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
			declarations: [8]semantic.Collected_Declaration
			collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect(t, collection_error == .None && collected.count == 8) {return}
			for i in 0..<2 {
				testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None)
			}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			}
			report: semantic.Uncovered_Report
			values: [6]semantic.Retained_Operand
			for call, i in calls {
				input.node = call
				value, error := semantic.check_retained_expression(input, &report)
				if !testing.expectf(t, error == .None, "call %d: %v at %v", i, error, report.first_kind) {return}
				testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
				values[i] = value
			}
			for offset in ([?]int{0, 3}) {
				testing.expect(t, values[offset].type == values[offset + 1].type)
				testing.expect(t, values[offset].type != values[offset + 2].type)
			}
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
