package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

@(test)
retained_procedure_reports_target_incompatible_convention :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, convention_end: u64}{
		{`proc "std"()`, `Invalid procedure calling convention "stdcall" for target architecture, expected either i386 or amd64, got arm64`, 10},
		{`proc "win64"()`, `Invalid procedure calling convention "win64" for target architecture, expected amd64, got arm64`, 12},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		end := u64(len(example.text))
		tokens := [?]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}},
			{kind = .String, span = {1, 5, example.convention_end}},
			{kind = .Open_Paren, span = {1, example.convention_end, end - 1}},
			{kind = .Close_Paren, span = {1, end - 1, end}},
			{kind = .EOF, span = {1, end, end}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Calling_Convention, parent = 2, span = {1, 5, example.convention_end}, tokens = {1, 2}},
			{kind = .Parameter_List, parent = 2, span = {1, example.convention_end, end}, tokens = {2, 4}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {syntax.destroy_tree(&tree); source.destroy_snapshot(&snapshot); return}
		scope, _ := artifact_scope(artifact, 0, .File)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {destroy_artifact(&artifact); syntax.destroy_tree(&tree); source.destroy_snapshot(&snapshot); return}
		description := target.windows_amd64()
		description.operating_system, description.architecture = "linux", "arm64"
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		_, no_sink := retained_resolve_type(input, &report)
		testing.expect_value(t, no_sink, Error.Uncovered_Construct)
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input.diagnostics = &sink
		procedure, error := retained_resolve_type(input, &report)
		if testing.expect_value(t, error, Error.None) {
			path: [65]Type_ID
			testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, end})
				testing.expect_value(t, messages[0].message, example.message)
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

@(private="package")
retained_convention_test_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	if token.kind != .String || len(output) < 5 {return {}, false, .Invalid_Value}
	copy(output, "cdecl")
	return {byte_count = 5}, true, .None
}

@(test)
retained_procedure_convention_target_and_aliases :: proc(t: ^testing.T) {
	windows := target.windows_amd64()
	for example in ([?]struct {written, expected: string}{
		{"odin", ""}, {"c", "cdecl"}, {"std", "stdcall"}, {"fast", "fastcall"},
		{"system", "stdcall"}, {"none", "none"}, {"naked", "naked"},
		{"win64", "win64"}, {"sysv", "sysv"}, {"preserve/none", "preserve/none"},
		{"preserve/most", "preserve/most"}, {"preserve/all", "preserve/all"},
	}) {
		convention, error := retained_proc_convention(example.written, windows)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, convention, example.expected)
	}
	linux := windows
	linux.operating_system = "linux"
	convention, error := retained_proc_convention("system", linux)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, convention, "cdecl")
	linux.architecture = "arm64"
	for name in ([?]string{"std", "fastcall", "sysv", "win64"}) {
		_, error = retained_proc_convention(name, linux)
		testing.expect_value(t, error, Error.Invalid_Kind)
	}
	linux.operating_system = ""
	_, error = retained_proc_convention("system", linux)
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(test)
retained_foreign_defaults_only_override_declared_signature :: proc(t: ^testing.T) {
	text := "proc(proc())"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
		{kind = .Kw_Proc, span = {1, 5, 9}, origin = 2},
		{kind = .Open_Paren, span = {1, 9, 10}, origin = 3},
		{kind = .Close_Paren, span = {1, 10, 11}, origin = 4},
		{kind = .Close_Paren, span = {1, 11, 12}, origin = 5},
		{kind = .EOF, span = {1, 12, 12}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 12}, tokens = {0, 7}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 12}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 12}, tokens = {1, 6}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 11}, tokens = {2, 5}},
		{kind = .Procedure_Type, parent = 5, span = {1, 5, 11}, tokens = {2, 5}},
		{kind = .Operator, parent = 6, span = {1, 5, 9}, tokens = {2, 3}},
		{kind = .Parameter_List, parent = 6, span = {1, 9, 11}, tokens = {3, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	for example in ([?]struct {
		in_foreign: bool,
		declaration: syntax.Node_ID,
		default, outer, inner: string,
	}{
		{false, 0, "", "", ""},
		{true, 0, "", "cdecl", "cdecl"},
		{true, 2, "contextless", "contextless", "cdecl"},
		{true, 2, "system", "stdcall", "cdecl"},
	}) {
		input.foreign_syntax = example.in_foreign
		input.foreign_proc_declaration = example.declaration
		input.foreign_default_convention = example.default
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		data := (^Artifact_Data)(artifact)
		info := data.types[int(procedure) - 1]
		outer, outer_ok := conv_canonical(data, info.conv_off, info.conv_len)
		testing.expect(t, outer_ok)
		testing.expect_value(t, outer, example.outer)
		inner_type := Type_ID(0)
		for symbol in data.symbols {
			if symbol.scope == info.params {inner_type = symbol.type; break}
		}
		if !testing.expect(t, inner_type != 0) {return}
		inner_info := data.types[int(inner_type) - 1]
		inner, inner_ok := conv_canonical(data, inner_info.conv_off, inner_info.conv_len)
		testing.expect(t, inner_ok)
		testing.expect_value(t, inner, example.inner)
	}
	input.foreign_syntax = true
	input.foreign_proc_declaration = 2
	input.foreign_default_convention = "std"
	input.description.operating_system = "linux"
	input.description.architecture = "arm64"
	report: Uncovered_Report
	_, no_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	procedure, invalid_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, invalid_error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 12})
		testing.expect_value(t, messages[0].message, `Invalid procedure calling convention "stdcall" for target architecture, expected either i386 or amd64, got arm64`)
	}
}

@(test)
retained_procedure_decodes_written_convention :: proc(t: ^testing.T) {
	text := `proc "c\x64ecl"()`
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .String, span = {1, 5, 15}, origin = 1},
		{kind = .Open_Paren, span = {1, 15, 16}, origin = 2},
		{kind = .Close_Paren, span = {1, 16, 17}, origin = 3},
		{kind = .EOF, span = {1, 17, 17}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 17}, tokens = {0, 5}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 17}, tokens = {0, 4}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Calling_Convention, parent = 2, span = {1, 5, 15}, tokens = {1, 2}},
		{kind = .Parameter_List, parent = 2, span = {1, 15, 17}, tokens = {2, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		text_reader = {decode = retained_convention_test_text},
		foreign_syntax = true, foreign_proc_declaration = 2, foreign_default_convention = "contextless",
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	info := data.types[int(procedure) - 1]
	convention, ok := conv_canonical(data, info.conv_off, info.conv_len)
	testing.expect(t, ok)
	testing.expect_value(t, convention, "cdecl")
	input.description.operating_system = "linux"
	input.description.architecture = "arm64"
	input.foreign_default_convention = "std"
	explicit, explicit_error := retained_resolve_type(input, &report)
	if testing.expect_value(t, explicit_error, Error.None) {
		explicit_info := data.types[int(explicit) - 1]
		explicit_convention, explicit_ok := conv_canonical(data, explicit_info.conv_off, explicit_info.conv_len)
		testing.expect(t, explicit_ok)
		testing.expect_value(t, explicit_convention, "cdecl")
	}
	input.text_reader = {}
	_, error = retained_resolve_type(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
