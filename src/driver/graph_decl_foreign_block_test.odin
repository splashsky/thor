package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_block_checks_empty_selected_members :: proc(t: ^testing.T) {
	text := "package p\nforeign missing {}\n@(default_calling_convention=\"bad\") foreign {}\nforeign { when false { inactive: int } }\nforeign { active: int }\n"
	bundle := check_text("foreign_block.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	blocks: [4]semantic.Retained_Pending_Foreign_Block
	members: [4]semantic.Retained_Pending_Foreign_Member
	whens: [2]semantic.Retained_Pending_Foreign_When
	pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:], whens = whens[:]}
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
	)
	if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && pending.block_count == 4 && pending.when_count == 1) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, declaration_files = files[:],
		text_reader = reader, diagnostics = &sink, description = default_check_description(),
		scratch = context.allocator, conditional_sources_complete = true,
	}
	report: semantic.Uncovered_Report
	input.node = blocks[0].block.id
	valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, error == .None && valid && sink.message_count == 0)
	input.node = blocks[1].block.id
	valid, error = semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, error == .None && !valid && sink.message_count == 1 &&
		messages[0].message == "Unknown procedure calling convention: 'bad'")
	input.node = blocks[2].block.id
	valid, error = semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, error == .Uncovered_Construct && !valid)
	input.node = whens[0].conditional.id
	added, statements, when_error := semantic.retained_collect_when_pending_foreign(input, declarations[collected.count:], nil, &pending, &report)
	testing.expect(t, when_error == .None && added == 0 && statements == 0 && whens[0].complete)
	input.node = blocks[2].block.id
	valid, error = semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, error == .None && valid)
	input.node = blocks[3].block.id
	valid, error = semantic.retained_check_foreign_block(input, &pending, &report)
	testing.expect(t, error == .Uncovered_Construct && !valid)
}

	@(test)
	retained_foreign_block_registers_checked_members :: proc(t: ^testing.T) {
		text := "package p\n@(default_calling_convention=\"contextless\", require_results, link_prefix=\"pre_\") foreign { f :: proc(x: int) -> int ---; @(link_name=\"shared\", thread_local=\"localexec\") x, y: int }\nprobe :: proc() { _ = f; _ = x; _ = y; _ = f(1) }\n"
		bundle := check_text("foreign_members.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [3]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 4) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [8]diagnostic.Message
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, number_reader = number_reader, diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		if !testing.expectf(t, error == .None && valid && sink.message_count == 0, "valid=%v error=%v findings=%v", valid, error, sink.message_count) {return}
		valid, error = semantic.retained_check_foreign_block(input, &pending, &report)
		if !testing.expect(t, error == .None && valid && sink.message_count == 0) {return}
		for declaration, index in declarations[:3] {
			type, type_error := semantic.symbol_type(artifact, declaration.symbol)
			if !testing.expect(t, type_error == .None && type != 0) {return}
			if index == 0 {testing.expect(t, semantic.proc_is_contextless(artifact, type))}
			facts, facts_error := semantic.retained_foreign_entity_attributes(checker, declaration.symbol)
			if !testing.expect_value(t, facts_error, semantic.Error.None) {return}
			testing.expect_value(t, facts.require_results, index == 0)
			testing.expect_value(t, facts.thread_local, semantic.Retained_Foreign_Thread_Local.None if index == 0 else .Local_Exec)
			formatted: [64]u8
			name, name_error := semantic.retained_exact_format(checker, facts.link_name, len(formatted), formatted[:], context.allocator)
			testing.expect(t, name_error == .None && name == ("\"pre_f\"" if index == 0 else "\"shared\""))
		}
		found: [3]bool
		for node, index in nodes {
			if node.kind == .Call_Expression {
				input.node = syntax.Node_ID(index + 1)
				call, call_error := semantic.check_retained_expression(input, &report)
				testing.expect_value(t, call_error, semantic.Error.None)
				testing.expect_value(t, call.mode, semantic.Addressing_Mode.Value)
			}
			if node.kind != .Identifier_Expression || node.span.end > u64(len(text)) {continue}
			name := text[int(node.span.start):int(node.span.end)]
			position := -1
			for expected, expected_index in ([?]string{"f", "x", "y"}) {
				if name == expected {position = expected_index; break}
			}
			if position < 0 {continue}
			input.node = syntax.Node_ID(index + 1)
			operand, operand_error := semantic.check_retained_expression(input, &report)
			testing.expect(t, operand_error == .None && operand.symbol == declarations[position].symbol &&
				operand.mode == (semantic.Addressing_Mode.Value if position == 0 else .Variable))
			found[position] = true
		}
		testing.expect(t, found == [3]bool{true, true, true})
	}

	@(test)
	retained_foreign_block_checks_members_independently :: proc(t: ^testing.T) {
		text := "package p\nforeign { @(require_results) f :: proc() ---; good: int }\n"
		bundle := check_text("foreign_member_error.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [2]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		if !testing.expect(t, collect_error == .None && collected.uncovered == 0 && collected.count == 2) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		testing.expect(t, error == .None && !valid && sink.message_count == 1)
		if sink.message_count == 1 {
			testing.expect_value(t, messages[0].message, "'require_results' is not needed on a procedure with no results")
			span := messages[0].primary
			testing.expect(t, text[int(span.start):int(span.end)] == "proc()")
		}
		_, invalid_error := semantic.retained_foreign_entity_attributes(checker, declarations[0].symbol)
		_, good_error := semantic.retained_foreign_entity_attributes(checker, declarations[1].symbol)
		testing.expect(t, invalid_error == .Unresolved && good_error == .None)
	}
