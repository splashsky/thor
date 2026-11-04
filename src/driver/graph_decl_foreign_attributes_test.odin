package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_block_default_calling_convention :: proc(t: ^testing.T) {
	for example in ([?]struct {
		attributes, convention, message: string,
		valid, require_results: bool,
		error: semantic.Error,
	}{
		{"", "", "", true, false, .None},
		{"@(default_calling_convention=\"c\")", "cdecl", "", true, false, .None},
		{"@(default_calling_convention=(\"context\" + \"less\"))", "contextless", "", true, false, .None},
		{"@(default_calling_convention=\"odin\")", "odin", "", true, false, .None},
		{"@(default_calling_convention)", "", "Expected a string value for 'default_calling_convention'", false, false, .None},
		{"@(default_calling_convention=123)", "", "Expected a string value for 'default_calling_convention'", false, false, .None},
		{"@(default_calling_convention=\"bad\")", "", "Unknown procedure calling convention: 'bad'", false, false, .None},
		{"@(default_calling_convention=\"\")", "", "Unknown procedure calling convention: ''", false, false, .None},
		{"@(default_calling_convention=\"c\", default_calling_convention=\"system\")", "cdecl", "Previous declaration of 'default_calling_convention'", false, false, .None},
		{"@(default_calling_convention=123, unknown=\"x\")", "", "", false, false, .Uncovered_Construct},
		{"@(require_results)", "", "", true, true, .None},
		{"@(default_calling_convention=\"system\", require_results)", "stdcall", "", true, true, .None},
		{"@(require_results=1)", "", "Expected no value for 'require_results'", false, true, .None},
		{"@(require_results, require_results)", "", "Previous declaration of 'require_results'", false, true, .None},
		{"@(require_results=missing)", "", "", false, false, .Uncovered_Construct},
		{"@(default_calling_convention=123, default_calling_convention=\"c\")", "", "Expected a string value for 'default_calling_convention'", false, false, .Diagnostic_Limit},
		{"@(private)", "", "", true, false, .None},
		{"@(private=\"package\")", "", "", true, false, .None},
		{"@(private=(\"fi\" + \"le\"), default_calling_convention=\"system\")", "stdcall", "", true, false, .None},
		{"@(private=1)", "", "'private'  expects no parameter, or a string literal containing \"file\" or \"package\"", false, false, .None},
		{"@(private, private)", "", "Previous declaration of 'private'", false, false, .None},
		{"@(private=missing)", "", "", false, false, .Uncovered_Construct},
		{"@(link_prefix=\"  pre_ \", link_suffix=(\"_\" + \"end \"))", "", "", true, false, .None},
		{"@(link_prefix=123)", "", "Expected a string value for 'link_prefix'", false, false, .None},
		{"@(link_prefix=\"1wrong\")", "", "Invalid link prefix: '1wrong'", false, false, .None},
		{"@(link_suffix=\"1wrong\")", "", "Invalid link suffix: '1wrong'", false, false, .None},
		{"@(link_prefix=\"x\", link_prefix=\"y\")", "", "Previous declaration of 'link_prefix'", false, false, .None},
		{"@(link_prefix=\"雪\")", "", "", false, false, .Uncovered_Construct},
		{"@(tag=(\"a\" + \"b\"))", "", "", true, false, .None},
		{"@(tag)", "", "Expected a string value for 'tag'", false, false, .None},
		{"@(tag=1)", "", "Expected a string value for 'tag'", false, false, .None},
		{"@(tag=\"x\", tag=\"y\")", "", "Previous declaration of 'tag'", false, false, .None},
		{"@(default_calling_convention=123, tag=missing)", "", "", false, false, .Uncovered_Construct},
	}) {
		buffer := make([]u8, len("package p\n") + len(example.attributes) + len(" foreign {}\n"), context.allocator)
		defer delete(buffer, context.allocator)
		at := copy(buffer, "package p\n")
		at += copy(buffer[at:], example.attributes)
		copy(buffer[at:], " foreign {}\n")
		text := string(buffer)
		bundle := check_text("foreign_attributes.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 10}
		if example.error == .Diagnostic_Limit {sink.error_limit = 1}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			declaration_files = files[:], diagnostics = &sink,
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			description = default_check_description(), scratch = context.allocator,
		}
		for node, index in nodes {
			if node.kind == .Foreign_Block_Declaration {input.node = syntax.Node_ID(index + 1)}
		}
		if !testing.expect(t, input.node != 0) {return}
		report: semantic.Uncovered_Report
		result, valid, error := semantic.retained_check_foreign_block_attributes(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, valid, example.valid)
		testing.expect_value(t, result.default_convention, example.convention)
		testing.expect_value(t, result.require_results, example.require_results)
		is_private := example.attributes == "@(private)" || example.attributes == "@(private=\"package\")" ||
			example.attributes == "@(private=(\"fi\" + \"le\"), default_calling_convention=\"system\")" ||
			example.attributes == "@(private=1)" || example.attributes == "@(private, private)"
		testing.expect_value(t, result.private, is_private)
		testing.expect_value(t, result.file_private, example.attributes == "@(private=(\"fi\" + \"le\"), default_calling_convention=\"system\")")
		if example.attributes == "@(link_prefix=\"  pre_ \", link_suffix=(\"_\" + \"end \"))" {
			buffer: [64]u8
			prefix, prefix_error := semantic.retained_exact_format(checker, result.link_prefix, 64, buffer[:], context.allocator)
			testing.expect(t, prefix_error == .None && prefix == "\"pre_\"")
			suffix, suffix_error := semantic.retained_exact_format(checker, result.link_suffix, 64, buffer[:], context.allocator)
			testing.expect(t, suffix_error == .None && suffix == "\"_end\"")
		}
		if example.message != "" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				span := messages[0].primary
				if example.attributes == "@(private=1)" {
					testing.expect(t, span.file == 1 && text[int(span.start):int(span.end)] == "1")
				} else {
					name := "default_calling_convention"
					if example.require_results {name = "require_results"}
					if is_private {name = "private"}
					if example.attributes == "@(link_prefix=123)" || example.attributes == "@(link_prefix=\"1wrong\")" ||
					   example.attributes == "@(link_prefix=\"x\", link_prefix=\"y\")" {name = "link_prefix"}
					if example.attributes == "@(link_suffix=\"1wrong\")" {name = "link_suffix"}
					if example.attributes == "@(tag)" || example.attributes == "@(tag=1)" ||
					   example.attributes == "@(tag=\"x\", tag=\"y\")" {name = "tag"}
					testing.expect(t, span.file == 1 && span.end >= span.start + u64(len(name)) &&
						text[int(span.start):int(span.start) + len(name)] == name)
				}
			}
			if example.error == .Diagnostic_Limit {testing.expect(t, sink.budget_stopped && sink.error_count == 2)}
		} else {
			testing.expect(t, sink.message_count == 0 && sink.error_count == 0 && !sink.budget_stopped)
		}
	}
}
