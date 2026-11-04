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
