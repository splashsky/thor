package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_when_active.
@(test)
retained_when_collects_only_active_declarations :: proc(t: ^testing.T) {
	text := "package p\nwhen 1 == 1 {\n  a :: later\n  when 2 == 2 { c :: 42 } else { c :: 3 }\n  @(marker) later :: 4\n  CHECK :: true\n} else { a :: 2 }\nwhen 1 == 0 { b :: 1 } else when 3 > 2 { b :: 5 } else { b :: 3 }\nwhen 1 { bad :: 7 }\nFLAG :: true\n"
	bundle := check_text("when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	initial: [1]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 1) ||
	   !testing.expect_value(t, collected.uncovered, 3) ||
	   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, initial[0]), semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		 number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		 text_reader = {user_data = &bundle, decode = graph_decode_text_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = files[0].number_reader, text_reader = files[0].text_reader,
	}
	custom := [?]string{"marker"}
	input.options.custom_attributes = custom[:]
	declarations: [4]semantic.Collected_Declaration
	report: semantic.Uncovered_Report
	count, error := semantic.retained_collect_when(input, declarations[:], &report)
	if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, count, 4) {return}
	testing.expect_value(t, report.node_total, u64(0))
	second := collected.first.id
	for {
		error: syntax.Error
		second, error = syntax.next_sibling(tree, second)
		if !testing.expect_value(t, error, syntax.Error.None) || !testing.expect(t, second != 0) {return}
		node, _ := syntax.node(tree, second)
		if node.kind == .When_Statement {break}
	}
	input.node = second
	variant: [1]semantic.Collected_Declaration
	count, error = semantic.retained_collect_when(input, variant[:], &report)
	if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, count, 1) {return}
	invalid := second
	for {
		error: syntax.Error
		invalid, error = syntax.next_sibling(tree, invalid)
		if !testing.expect_value(t, error, syntax.Error.None) || !testing.expect(t, invalid != 0) {return}
		node, _ := syntax.node(tree, invalid)
		if node.kind == .When_Statement {break}
	}
	input.node = invalid
	count, error = semantic.retained_collect_when(input, variant[:], &report)
	testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, count, 0)
	_, bad_error := semantic.lookup_name(artifact, file, "bad")
	testing.expect_value(t, bad_error, semantic.Error.Unresolved)
	for example in ([?]struct {name, expected: string}{{"a", "4"}, {"b", "5"}, {"c", "42"}}) {
		symbol, lookup_error := semantic.lookup_name(artifact, file, example.name)
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		operand, resolution_error := semantic.retained_resolve_declaration(input, symbol, &report)
		if !testing.expect_value(t, resolution_error, semantic.Error.None) ||
		   !testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant) {return}
		output: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, operand.exact, 32, output[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, example.expected)
	}
}

// Reference: m3decl_when_shadow_cycle.
@(test)
retained_when_defers_scope_dependent_conditions :: proc(t: ^testing.T) {
	for text, index in ([?]string{
		"package p\nwhen true { true :: false }\n",
		"package p\nFLAG :: true\nwhen FLAG { selected :: 1 } else { selected :: 2 }\n",
	}) {
		bundle := check_text("when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = collected.first.id,
			snapshot = bundle.snapshot, description = default_check_description(), scratch = context.allocator,
		}

		// Reference: m3decl_when_pending_statements.
		retained_when_returns_active_pending_statements :: proc(t: ^testing.T) {
			text := "package p\nwhen ODIN_OS == .Windows {\n#assert(true)\nchosen :: 1\nwhen (ODIN_OS) == (.Windows) { #assert(true)\ninner :: 2 }\n#assert(true)\n} else { #assert(false)\ninactive :: 3 }\n"
			bundle := check_text("when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
			defer check_free(&bundle)
			if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
			nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
			tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&tree)
			artifact, artifact_error := semantic.create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
			defer semantic.destroy_artifact(&artifact)
			checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
			defer semantic.destroy_retained_checker(&checker)
			universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			declarations: [2]semantic.Collected_Declaration
			initial, initial_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect(t, initial_error == .None && initial.first_kind == .When_Statement) {return}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = initial.first.id, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				conditional_sources_complete = true,
			}
			report: semantic.Uncovered_Report
			count, pending_count, error := semantic.retained_collect_when_pending(input, declarations[:], nil, &report)
			testing.expect(t, error == .Exhausted && count == 0 && pending_count == 0)
			statements: [3]syntax.Node_ID
			count, pending_count, error = semantic.retained_collect_when_pending(input, declarations[:], statements[:], &report)
			if !testing.expect(t, error == .None && count == 2 && pending_count == 3) {return}
			for statement in statements {
				node, node_error := syntax.node(tree, statement)
				testing.expect(t, node_error == .None && node.kind == .Expression_Statement)
			}
			testing.expect(t, statements[0] < statements[1] && statements[1] < statements[2])
			_, inactive_error := semantic.lookup_name(artifact, file, "inactive")
			testing.expect_value(t, inactive_error, semantic.Error.Unresolved)
			input.node = 1
			complete, proof_error := semantic.retained_package_bindings_enumerated(input)
			testing.expect(t, proof_error == .None && complete)
			input.node = initial.first.id
			_, legacy_error := semantic.retained_collect_when(input, declarations[:], &report)
			testing.expect_value(t, legacy_error, semantic.Error.Uncovered_Construct)
		}
		if index == 0 {retained_when_returns_active_pending_statements(t)}
		report: semantic.Uncovered_Report
		count, error := semantic.retained_collect_when(input, declarations[:], &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, count, 0)
		testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(1))
		_, selected_error := semantic.lookup_name(artifact, file, "selected")
		testing.expect_value(t, selected_error, semantic.Error.Unresolved)
	}
}
