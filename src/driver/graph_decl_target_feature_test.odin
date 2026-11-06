package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
Retained_Feature_Test :: struct {
	attributes: string,
	mode: semantic.Retained_Target_Feature_Mode,
	error: semantic.Error,
	valid: bool,
	required, enabled: string,
	target_overrides: string,
	target_defaults: string,
	disabled: bool,
	messages: []string,
	spans: []string,
	point: []bool,
	no_sink, short_sink, mismatch_file, no_text_reader, invalid_target, proven, defaults_known: bool,
}

@(private="package")
retained_feature_test_case :: proc(t: ^testing.T, example: Retained_Feature_Test) {
	prefix, suffix := "package p\n@(", ") f :: proc() {}\n"
	text_bytes := make([]u8, len(prefix) + len(example.attributes) + len(suffix), context.allocator)
	defer delete(text_bytes, context.allocator)
	at := copy(text_bytes, prefix)
	at += copy(text_bytes[at:], example.attributes)
	at += copy(text_bytes[at:], suffix)
	text := string(text_bytes[:at])
	bundle := check_text("features.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	attribute: syntax.Node_ID
	for node, i in nodes {
		if node.kind == .Attributed_Declaration {attribute = syntax.Node_ID(i + 1); break}
	}
	if !testing.expect(t, attribute != 0) {return}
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
	declarations: [1]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	messages: [4]diagnostic.Message
	buffer: [1024]u8
	buffer[0] = 'x'
	messages[0].message = "previous"
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:], message_count = 1, text_count = 1}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = attribute, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = files[0].number_reader, text_reader = files[0].text_reader,
		retention_owner = declarations[0].symbol, diagnostics = &sink,
	}
	report: semantic.Uncovered_Report
	if example.no_sink {input.diagnostics = nil}
	if example.short_sink {sink.messages = messages[:2]}
	if example.mismatch_file {files[0].scope = 0}
	if example.no_text_reader {input.text_reader = {}}
	if example.invalid_target {input.description = {}}
	input.description.feature_overrides = example.target_overrides
	input.description.feature_defaults_known, input.description.feature_defaults = example.defaults_known, example.target_defaults
	input.target_features_proven = example.proven
	result, valid, error := semantic.retained_check_procedure_feature_attributes(input, example.mode, &report)
	if !testing.expectf(t, error == example.error, "%s: expected %v, got %v (no reader %v, bad target %v, mismatched file %v, overrides %v)", example.attributes, example.error, error, example.no_text_reader, example.invalid_target, example.mismatch_file, example.target_overrides) ||
	   !testing.expect_value(t, valid, example.valid) {return}
	if valid {
		ids := [2]semantic.Exact_ID{result.required, result.enabled}
		for expected, i in ([2]string{example.required, example.enabled}) {
			id := ids[i]
			if expected == "" {
				testing.expect_value(t, id, semantic.Exact_ID(0))
			} else {
				output: [128]u8
				formatted, format_error := semantic.retained_exact_format(checker, id, 100, output[:], context.allocator)
				testing.expect_value(t, format_error, semantic.Error.None)
				testing.expect_value(t, formatted, expected)
			}
		}
		testing.expect_value(t, result.disabled, example.disabled)
	} else {
		testing.expect_value(t, result, semantic.Retained_Procedure_Features{})
	}
	count := len(example.messages)
	if !testing.expect_value(t, sink.message_count, 1 + count) {return}
	if !testing.expect_value(t, len(example.spans), count) {return}
	testing.expect_value(t, messages[0].message, "previous")
	testing.expect_value(t, buffer[0], u8('x'))
	if count == 0 {testing.expect_value(t, sink.text_count, 1)}
	for expected, i in example.messages {
		testing.expect_value(t, messages[i + 1].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[i + 1].message, expected)
		start := -1
		for offset := 0; offset + len(example.spans[i]) <= len(text); offset += 1 {
			if text[offset:offset + len(example.spans[i])] == example.spans[i] {start = offset}
		}
		if !testing.expect(t, start >= 0) {return}
		end := start
		if i >= len(example.point) || !example.point[i] {end += len(example.spans[i])}
		testing.expect_value(t, messages[i + 1].primary, source.Span{1, u64(start), u64(end)})
	}
}

// Reference: m3decl_proc_target_features and m3decl_proc_invalid_features.
@(test)
retained_procedure_target_features :: proc(t: ^testing.T) {
	for example in ([?]Retained_Feature_Test{
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, valid = true, required = "\"sse2\""},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, no_sink = true, valid = true, required = "\"sse2\""},
		{attributes = "require_target_feature=\"sse2,-avx2\"", mode = .Default, valid = true, required = "\"sse2,-avx2\""},
		{attributes = "require_target_feature=\"-sse2\"", mode = .Default, valid = true, required = "\"-sse2\"", disabled = true},
		{attributes = "require_target_feature=\"avx2\"", mode = .Default, valid = true, required = "\"avx2\"", disabled = true},
		{attributes = "enable_target_feature=\"avx2\"", mode = .Default, valid = true, enabled = "\"avx2\""},
		{attributes = "enable_target_feature=\"avx2\"", mode = .Default_Strict, valid = true, required = "\"avx2\"", disabled = true},
		{attributes = "require_target_feature=\"\", enable_target_feature=\"\"", mode = .Unknown, valid = true},
		{attributes = "require_target_feature", mode = .Unknown, messages = {"Expected a string value for 'require_target_feature'"}, spans = {"require_target_feature"}},
		{attributes = "enable_target_feature=42", mode = .Unknown, messages = {"Expected a string value for 'enable_target_feature'"}, spans = {"enable_target_feature=42"}},
		{attributes = "require_target_feature=\"sse2\", require_target_feature=\"sse2\"", mode = .Default, messages = {"Previous declaration of 'require_target_feature'"}, spans = {"require_target_feature=\"sse2\""}},
		{attributes = "require_target_feature, enable_target_feature=42, enable_target_feature=\"sse2\"", mode = .Default,
		 messages = {"Expected a string value for 'require_target_feature'", "Expected a string value for 'enable_target_feature'", "Previous declaration of 'enable_target_feature'"},
		 spans = {"require_target_feature", "enable_target_feature=42", "enable_target_feature=\"sse2\""}},
		{attributes = "require_target_feature=\"not_a_feature\"", mode = .Default, messages = {"Required target feature 'not_a_feature' is not a valid target feature"}, spans = {"f :: proc"}, point = {true}},
		{attributes = "require_target_feature=\"sse2,-bad,avx2\"", mode = .Default, messages = {"Required target feature '-bad' is not a valid target feature"}, spans = {"f :: proc"}, point = {true}},
		{attributes = "require_target_feature=\"bad\\x00tail\"", mode = .Default, messages = {"Required target feature 'bad' is not a valid target feature"}, spans = {"f :: proc"}, point = {true}},
		{attributes = "enable_target_feature=\"not_a_feature\"", mode = .Default, messages = {"Procedure enabled target feature 'not_a_feature' is not a valid target feature"}, spans = {"f :: proc"}, point = {true}},
		{attributes = "enable_target_feature=\"not_a_feature\"", mode = .Default_Strict, messages = {"Required target feature 'not_a_feature' is not a valid target feature"}, spans = {"f :: proc"}, point = {true}},
		{attributes = "require_target_feature=\"not_a_feature\", enable_target_feature=\"sse2\"", mode = .Default,
		 messages = {"A procedure cannot have both @(require_target_feature=\"...\") and @(enable_target_feature=\"...\")", "Required target feature 'not_a_feature' is not a valid target feature"},
		 spans = {"f :: proc", "f :: proc"}, point = {true, true}},
		{attributes = "require_target_feature=\"not_a_feature\", enable_target_feature=\"sse2\"", mode = .Default_Strict,
		 messages = {"A procedure cannot have both @(require_target_feature=\"...\") and @(enable_target_feature=\"...\")"},
		 spans = {"f :: proc"}, point = {true}},
		{attributes = "require_target_feature=\"avx2\"", mode = .Unknown, error = .Uncovered_Construct},
		{attributes = "require_target_feature=FLAG", mode = .Default, error = .Uncovered_Construct},
		{attributes = "require_target_feature, unrelated", mode = .Default, error = .Uncovered_Construct},
		{attributes = "require_target_feature", mode = .Default, no_sink = true, error = .Uncovered_Construct},
		{attributes = "require_target_feature=42, require_target_feature=\"sse2\"", mode = .Default, short_sink = true, error = .Exhausted},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, mismatch_file = true, error = .Uncovered_Construct},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, no_text_reader = true, error = .Uncovered_Construct},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, invalid_target = true, error = .Uncovered_Construct},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, target_overrides = "-sse2", error = .Uncovered_Construct},
		{attributes = "require_target_feature=\"sse2\"", mode = .Default, target_overrides = "-sse2", proven = true, valid = true, required = "\"sse2\"", disabled = true},
		{attributes = "require_target_feature=\"avx2\"", mode = .Default, target_defaults = "sse2,avx2", defaults_known = true, error = .Uncovered_Construct},
		{attributes = "require_target_feature=\"avx2\"", mode = .Default, target_defaults = "sse2,avx2", defaults_known = true, proven = true, valid = true, required = "\"avx2\""},
	}) {
		retained_feature_test_case(t, example)
	}
}
