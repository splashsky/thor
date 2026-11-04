package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_body_checks_generic_type_switch_cases :: proc(t: ^testing.T) {
	text := "package p\nBox :: struct($T: typeid) {value: T}\nU :: union {Box(int), bool}\nf :: proc(x: $T, y: int) {\n" +
	        "switch v in x {case bool: _ = v}\n" +
	        "#partial switch v in x {case Box(string): _ = v}\n" +
	        "#partial switch v in x {case (Box(string)): _ = v}\n" +
	        "#partial switch v in x {case ^Box(string): _ = v}\n" +
	        "#partial switch v in x {case type_of(y): _ = v}\n" +
	        "#partial switch v in x {case Box(int): _ = v; case Box(int): _ = v}\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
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
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	declarations: [3]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 3) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
	}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
	files[0].text_reader = {user_data = &bundle, decode = graph_decode_text_literal}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	notes: [8]string
	buffer: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = buffer[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = declarations[1].declaration, snapshot = bundle.snapshot,
		declaration_files = files[:], description = default_check_description(), diagnostics = &sink,
		scratch = context.allocator, number_reader = files[0].number_reader, text_reader = files[0].text_reader,
	}
	report: semantic.Uncovered_Report
	union_operand, union_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
	if !testing.expectf(t, union_error == .None, "union: %v at %v", union_error, report.first) {return}
	bindings := [?]semantic.Retained_Polymorphic_Binding{{name = "T", value = union_operand}}
	input.polymorphic_bindings = bindings[:]
	input.retention_owner = declarations[2].symbol
	for node, index in nodes {
		if node.kind == .Procedure_Expression {input.node = syntax.Node_ID(index + 1); break}
	}
	report = {}
	error := semantic.retained_check_procedure_body(input, &report)
	if !testing.expectf(t, error == .None, "body: %v, first %v at %v", error, report.first_kind, report.first) {return}
	if !testing.expect_value(t, sink.message_count, 6) {return}
	testing.expect_value(t, messages[0].message, "Unhandled switch case: Box($T=int)")
	testing.expect_value(t, messages[1].message, "Unknown variant type, got 'Box($T=string)'")
	testing.expect_value(t, messages[2].message, messages[1].message)
	testing.expect_value(t, messages[3].message, "Unknown variant type, got '^Box($T=string)'")
	testing.expect_value(t, messages[4].message, "Unknown variant type, got 'int'")
	testing.expect_value(t, messages[5].message, "Duplicate type case 'Box'")
	testing.expect_value(t, messages[1].primary.end - messages[1].primary.start, u64(len("Box")))
	testing.expect_value(t, messages[2].primary.end - messages[2].primary.start, u64(len("(Box(string))")))
	testing.expect_value(t, messages[3].primary.end - messages[3].primary.start, u64(len("^Box(string)")))
	testing.expect_value(t, messages[4].primary.end - messages[4].primary.start, u64(len("type_of(y)")))
	testing.expect_value(t, messages[5].primary.start, u64(384))
	testing.expect_value(t, messages[5].primary.end - messages[5].primary.start, u64(len("Box")))
	if testing.expect_value(t, len(messages[5].labels), 1) {
		testing.expect_value(t, messages[5].labels[0].message, "previous type case")
		testing.expect_value(t, messages[5].labels[0].span.start, u64(379))
		testing.expect_value(t, messages[5].labels[0].span.end, u64(383))
	}
}
