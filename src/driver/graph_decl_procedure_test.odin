package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_package_procedures.
@(test)
retained_package_procedure_registration :: proc(t: ^testing.T) {
	text := "package p\nworker :: proc() {}\nfirst, second :: (proc() {}), 3\nmain :: #force_inline proc() {}\nwhen 1 == 1 { active :: proc() {} } else { inactive :: proc() {} }\n"
	bundle := check_text("procedures.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [4]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) ||
	   !testing.expect_value(t, collected.count, 4) ||
	   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
	for expected, i in ([4]semantic.Symbol_Kind{.Procedure, .Procedure, .Constant, .Procedure}) {
		kind, error := semantic.symbol_kind(artifact, declarations[i].symbol)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, kind, expected)
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None) {return}
	}

	// Reference: m3runtime_lifecycle and m3runtime_lifecycle_parameter.
	@(test)
	retained_lifecycle_procedures_record_roots :: proc(t: ^testing.T) {
		text := "package p\n@(init, private) start :: proc \"contextless\" () {}\n@(fini, private) stop :: proc \"contextless\" () {}\n@(fini, private) bad :: proc \"contextless\" (value: int) {}\n"
		bundle := check_text("lifecycle.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.count, 3) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}

		// Reference: m3runtime_deferred_procedure_call and its wrapped form.
		@(test)
		retained_deferred_procedure_retains_target :: proc(t: ^testing.T) {
			text := "package p\nfinish :: proc() {}\n@(deferred_none=finish) start :: proc() {}\n"
			bundle := check_text("deferred.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
			collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect_value(t, collect_error, semantic.Error.None) ||
			   !testing.expect_value(t, collected.count, 2) {return}
			for declaration in declarations {
				if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
			}

			// Reference: m3runtime_record_pattern_few, many, and argument mismatches.
			@(test)
			retained_record_pattern_reports_header_errors :: proc(t: ^testing.T) {
				for example in ([?]struct {path, message, span: string, count: int}{
					{"/retained-record-pattern-few/a.odin", "Too few polymorphic type arguments, expected 2, got 1", "Box($T)", 1},
					{"/retained-record-pattern-few-wrapped/a.odin", "Too few polymorphic type arguments, expected 2, got 1", "Box(($T))", 1},
					{"/retained-record-pattern-many/a.odin", "Too many polymorphic type arguments, expected 1, got 2", "Box($T, int)", 1},
					{"/retained-record-pattern-many-wrapped/a.odin", "Too many polymorphic type arguments, expected 1, got 2", "Box(($T), (int))", 1},
					{"/retained-record-pattern-value-for-type/a.odin", "Expected a type for the argument 'V', got 4", "4", 1},
					{"/retained-record-pattern-value-for-type-wrapped/a.odin", "Expected a type for the argument 'V', got (4)", "(4)", 1},
					{"/retained-record-pattern-type-for-value/a.odin", "Cannot assign 'int', a type, to a polymorphic type argument", "int", 2},
					{"/retained-record-pattern-type-for-value-wrapped/a.odin", "Cannot assign 'int', a type, to a polymorphic type argument", "(int)", 2},
				}) {
					storage: [1024]u8
					size, read_error := graph_retained_test_read(example.path, storage[:])
					if !testing.expect_value(t, read_error, platform.File_Error.None) {return}
					text := string(storage[:size])
					bundle := check_text("pattern.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
					if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
					nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
					tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
					if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
					artifact, artifact_error := semantic.create_artifact(context.allocator)
					if !testing.expect_value(t, artifact_error, semantic.Error.None) {syntax.destroy_tree(&tree); check_free(&bundle); return}
					checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
					if !testing.expect_value(t, checker_error, semantic.Error.None) {
						semantic.destroy_artifact(&artifact); syntax.destroy_tree(&tree); check_free(&bundle); return
					}

					// Reference: m3runtime_procedure_link and m3runtime_procedure_require_false.
					@(test)
					retained_procedure_require_and_export_record_roots :: proc(t: ^testing.T) {
						text := "package p\n@(require) keep :: #force_inline proc() {}\n@(require=false) skip :: proc() {}\n@(export) publish :: proc() {}\n"
						bundle := check_text("links.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
						declarations: [3]semantic.Collected_Declaration
						collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
						if !testing.expect_value(t, collect_error, semantic.Error.None) ||
						   !testing.expect_value(t, collected.count, 3) {return}
						for declaration in declarations {
							if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
						}

						// Reference: m3runtime_procedure_optimization_inline and its wrapped form.
						@(test)
						retained_procedure_optimization_reports_inline_conflict :: proc(t: ^testing.T) {
							for path in ([?]string{"/retained-procedure-optimization-inline/a.odin", "/retained-procedure-optimization-inline-wrapped/a.odin"}) {
								storage: [1024]u8
								size, read_error := graph_retained_test_read(path, storage[:])
								if !testing.expect_value(t, read_error, platform.File_Error.None) {return}
								text := string(storage[:size])
								bundle := check_text("optimization.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
								if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
								nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
								tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
								if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
								artifact, artifact_error := semantic.create_artifact(context.allocator)
								if !testing.expect_value(t, artifact_error, semantic.Error.None) {syntax.destroy_tree(&tree); check_free(&bundle); return}
								checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
								if !testing.expect_value(t, checker_error, semantic.Error.None) {
									semantic.destroy_artifact(&artifact); syntax.destroy_tree(&tree); check_free(&bundle); return
								}
								universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
								testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
								pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
								file, _ := semantic.artifact_scope(artifact, pkg, .File)
								declarations: [2]semantic.Collected_Declaration
								collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
								if testing.expect_value(t, collect_error, semantic.Error.None) && testing.expect(t, collected.count > 0) {
									for declaration in declarations[:collected.count] {
										testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
									}
									files := [?]semantic.Retained_Declaration_File{{
										file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
										number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
										text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
									}}
									messages: [2]diagnostic.Message
									output: [512]u8
									sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = output[:]}
									owner := declarations[collected.count - 1]
									input := semantic.Retained_Check_Input{
										checker = checker, tree = tree, scope = file, node = owner.declaration, snapshot = bundle.snapshot,
										description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
										number_reader = files[0].number_reader, text_reader = files[0].text_reader, diagnostics = &sink,
									}
									report: semantic.Uncovered_Report
									value, error := semantic.retained_resolve_declaration(input, owner.symbol, &report)
									testing.expect_value(t, error, semantic.Error.None)
									testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
									if testing.expect_value(t, sink.message_count, 1) {
										testing.expect_value(t, messages[0].message, "#force_inline cannot be used in conjunction with the attribute 'optimization_mode' with neither \"none\" nor \"minimal\"")
										span := messages[0].primary
										testing.expect(t, span.start == span.end && int(span.start) < len(text) && text[int(span.start)] == 'f')
									}
									input.diagnostics = nil
									_, error = semantic.retained_resolve_declaration(input, owner.symbol, &report)
									testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
								}
								semantic.destroy_retained_checker(&checker)
								semantic.destroy_artifact(&artifact)
								syntax.destroy_tree(&tree)
								check_free(&bundle)
							}
						}
						files := [?]semantic.Retained_Declaration_File{{
							file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
							number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
							text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
						}}
						input := semantic.Retained_Check_Input{
							checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
							description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
							number_reader = files[0].number_reader, text_reader = files[0].text_reader,
						}
						report: semantic.Uncovered_Report
						for declaration in declarations {
							operand, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
							if !testing.expect_value(t, error, semantic.Error.None) {return}
							testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
						}
						count, count_error := semantic.retention_root_count(artifact)
						testing.expect_value(t, count_error, semantic.Error.None)
						if !testing.expect_value(t, count, 2) {return}
						for example, i in ([?]struct {symbol: semantic.Symbol_ID, reason: semantic.Retention_Root_Reason}{
							{declarations[0].symbol, .Required}, {declarations[2].symbol, .Export},
						}) {
							root, root_error := semantic.retention_root_at(artifact, i)
							span, span_error := semantic.symbol_span(artifact, example.symbol)
							testing.expect_value(t, root_error, semantic.Error.None)
							testing.expect_value(t, span_error, semantic.Error.None)
							testing.expect_value(t, root, semantic.Retention_Root{symbol = example.symbol, reason = example.reason, span = span})
						}
					}
					universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
					testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
					pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
					file, _ := semantic.artifact_scope(artifact, pkg, .File)
					declarations: [2]semantic.Collected_Declaration
					collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
					if testing.expect_value(t, collect_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
						for declaration in declarations {
							testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
						}
						files := [?]semantic.Retained_Declaration_File{{
							file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
							number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
							text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
						}}
						input := semantic.Retained_Check_Input{
							checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
							description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
							number_reader = files[0].number_reader, text_reader = files[0].text_reader,
						}
						report: semantic.Uncovered_Report
						_, record_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
						if testing.expect_value(t, record_error, semantic.Error.None) {
							messages: [8]diagnostic.Message
							labels: [8]diagnostic.Label
							notes: [8]string
							output: [1024]u8
							sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = output[:]}
							input.node, input.diagnostics = declarations[1].declaration, &sink
							reported, error := semantic.retained_check_generic_header(input, declarations[1].symbol, &report)
							testing.expect_value(t, error, semantic.Error.None)
							testing.expect(t, reported)
							if testing.expect_value(t, sink.message_count, example.count) {
								testing.expect_value(t, messages[0].message, example.message)
								span := messages[0].primary
								testing.expect_value(t, text[int(span.start):int(span.end)], example.span)
							}
							input.diagnostics = nil
							reported, error = semantic.retained_check_generic_header(input, declarations[1].symbol, &report)
							testing.expect_value(t, error, semantic.Error.None)
							testing.expect(t, !reported)
						}
					}
					semantic.destroy_retained_checker(&checker)
					semantic.destroy_artifact(&artifact)
					syntax.destroy_tree(&tree)
					check_free(&bundle)
				}
			}
			files := [?]semantic.Retained_Declaration_File{{
				file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
				text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			}}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = declarations[1].declaration, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
				number_reader = files[0].number_reader, text_reader = files[0].text_reader,
			}
			report: semantic.Uncovered_Report
			operand, error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
			count, count_error := semantic.retention_dependency_count(artifact)
			testing.expect_value(t, count_error, semantic.Error.None)
			if !testing.expect_value(t, count, 1) {return}
			dependency, dependency_error := semantic.retention_dependency_at(artifact, 0)
			testing.expect_value(t, dependency_error, semantic.Error.None)
			testing.expect_value(t, dependency.owner, declarations[1].symbol)
			testing.expect_value(t, dependency.symbol, declarations[0].symbol)
			testing.expect_value(t, dependency.reason, semantic.Retention_Dependency_Reason.Reference)
		}
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = files[0].number_reader, text_reader = files[0].text_reader,
		}
		report: semantic.Uncovered_Report
		for declaration, i in declarations[:2] {
			operand, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
			root, root_error := semantic.retention_root_at(artifact, i)
			span, span_error := semantic.symbol_span(artifact, declaration.symbol)
			testing.expect_value(t, root_error, semantic.Error.None)
			testing.expect_value(t, span_error, semantic.Error.None)
			reason := semantic.Retention_Root_Reason.Initialization if i == 0 else .Finalization
			testing.expect_value(t, root, semantic.Retention_Root{symbol = declaration.symbol, reason = reason, span = span})
		}
		_, bad_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
		testing.expect_value(t, bad_error, semantic.Error.Uncovered_Construct)
		count, count_error := semantic.retention_root_count(artifact)
		testing.expect_value(t, count_error, semantic.Error.None)
		testing.expect_value(t, count, 2)
	}
	reserved, reserved_error := semantic.retained_check_reserved_entry(checker, pkg, declarations[3].symbol, nil)
	testing.expect_value(t, reserved_error, semantic.Error.None)
	testing.expect(t, !reserved)
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = collected.first.id, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = files[0].number_reader, text_reader = files[0].text_reader,
	}
	report: semantic.Uncovered_Report
	active: [1]semantic.Collected_Declaration
	count, when_error := semantic.retained_collect_when(input, active[:], &report)
	if !testing.expect_value(t, when_error, semantic.Error.None) || !testing.expect_value(t, count, 1) {return}
	kind, kind_error := semantic.symbol_kind(artifact, active[0].symbol)
	testing.expect_value(t, kind_error, semantic.Error.None)
	testing.expect_value(t, kind, semantic.Symbol_Kind.Procedure)
	_, inactive_error := semantic.lookup_name(artifact, file, "inactive")
	testing.expect_value(t, inactive_error, semantic.Error.Unresolved)
	worker, worker_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, worker_error, semantic.Error.None)
	testing.expect_value(t, worker.mode, semantic.Addressing_Mode.Value)
	_, multiple_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
	testing.expect_value(t, multiple_error, semantic.Error.Uncovered_Construct)
	selected, selected_error := semantic.retained_resolve_declaration(input, active[0].symbol, &report)
	testing.expect_value(t, selected_error, semantic.Error.None)
	testing.expect_value(t, selected.mode, semantic.Addressing_Mode.Value)
	main, main_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, main_error, semantic.Error.None)
	testing.expect_value(t, main.mode, semantic.Addressing_Mode.Value)
	testing.expect_value(t, report.node_total, u64(1))
	value, value_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	testing.expect_value(t, value_error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
}
