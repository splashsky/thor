package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../semantic"
import "../diagnostic"
import "core:testing"

@(private="package")
Resolve_Fixture :: struct {
	snapshot:  source.Snapshot,
	raw:       []lexer.Token,
	input:     []parser.Input_Token,
	workspace: parser.Expression_Workspace,
	nodes:     []syntax.Node,
	root:      syntax.Node_ID,
}

@(private="package")
destroy_resolve_fixture :: proc(fixture: ^Resolve_Fixture) {
	if fixture.workspace != nil {
		parser.destroy_expression_workspace(&fixture.workspace)
	}
	if fixture.snapshot != nil {
		source.destroy_snapshot(&fixture.snapshot)
	}
	if fixture.raw != nil {
		delete(fixture.raw)
	}
	if fixture.input != nil {
		delete(fixture.input)
	}
	if fixture.nodes != nil {
		delete(fixture.nodes)
	}
	fixture^ = {}
}

// Parses one type expression: the fixture owns the snapshot,
// tokens, workspace, and nodes; `root` is the first child of
// the file node.
@(private="package", require_results)
make_resolve_fixture :: proc(t: ^testing.T, text: string, fixture: ^Resolve_Fixture, tag: u32 = 1) -> bool {
	snapshot, snapshot_error := source.create_snapshot(source.File_ID(tag), "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {
		return false
	}
	fixture.snapshot = snapshot
	measured, measure_error := lexer.measure(snapshot)
	if !testing.expect_value(t, measure_error, lexer.Error.None) {
		return false
	}
	if measured.token_count == 0 {
		return false
	}
	raw := make([]lexer.Token, measured.token_count, context.allocator)
	lexical_messages := make([]diagnostic.Message, measured.diagnostic_count + 1, context.allocator)
	defer delete(lexical_messages)
	if raw == nil {
		return false
	}
	_, lexical_error := lexer.scan(snapshot, raw, lexical_messages)
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return false
	}
	sized, size_error := parser.measure_input(snapshot, raw)
	if !testing.expect_value(t, size_error, parser.Input_Error.None) {
		return false
	}
	input := make([]parser.Input_Token, sized.token_count, context.allocator)
	input_messages := make([]diagnostic.Message, sized.diagnostic_count + 1, context.allocator)
	defer delete(input_messages)
	if input == nil {
		return false
	}
	normalized, normalize_error := parser.normalize_input(snapshot, raw, input, input_messages)
	if !testing.expect_value(t, normalize_error, parser.Input_Error.None) {
		return false
	}
	fixture.raw = raw
	fixture.input = input
	end := len(input) - 1
	if end > 0 && input[end-1].synthetic {
		end -= 1
	}
	full := syntax.Token_Range{0, syntax.Token_Index(end)}
	workspace, workspace_error := parser.create_expression_workspace(max(1, end), context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {
		return false
	}
	fixture.workspace = workspace
	typed, type_error := parser.parse_type(snapshot, input, full, workspace, normalized.has_errors, nil, nil)
	if !testing.expect_value(t, type_error, parser.Expression_Error.Insufficient_Buffers) {
		return false
	}
	nodes := make([]syntax.Node, typed.node_count + 1, context.allocator)
	type_messages := make([]diagnostic.Message, typed.diagnostic_count + 1, context.allocator)
	defer delete(type_messages)
	if nodes == nil {
		return false
	}
	fixture.nodes = nodes
	parsed, parse_error := parser.parse_type(snapshot, input, full, workspace, normalized.has_errors, nodes, type_messages)
	if !testing.expect_value(t, parse_error, parser.Expression_Error.None) {
		return false
	}
	if !testing.expect(t, !parsed.has_errors) {
		return false
	}
	for node, i in nodes[:parsed.node_count] {
		if node.parent == 1 {
			fixture.root = syntax.Node_ID(i + 1)
			return true
		}
	}
	return false
}

@(private="package", require_results)
make_resolve_artifact :: proc(t: ^testing.T, artifact: ^semantic.Artifact, scope: ^semantic.Scope_ID) -> bool {
	created, create_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, create_error, semantic.Error.None) {
		return false
	}
	artifact^ = created
	root, scope_error := semantic.artifact_scope(created, 0, .Package)
	if !testing.expect_value(t, scope_error, semantic.Error.None) {
		return false
	}
	scope^ = root
	return true
}

@(test)
resolve_builtin_integers :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "i32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "i32")
	info, info_error := semantic.type_info(artifact, made.pattern)
	testing.expect_value(t, info_error, semantic.Error.None)
	testing.expect(t, info.kind == .Integer)
	testing.expect(t, info.bits == 32)
	testing.expect(t, info.signed)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_visible_type_shadows_builtin :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "int", &fixture) { return }
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) { return }
	boolean, type_error := semantic.artifact_type(artifact, .Boolean)
	if !testing.expect_value(t, type_error, semantic.Error.None) { return }
	_, symbol_error := semantic.artifact_symbol(artifact, "int", scope, .Type_Name, boolean, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) { return }
	made, err := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, err, Resolve_Error.None)
	testing.expect_value(t, made.pattern, boolean)
	inner, scope_error := semantic.artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, scope_error, semantic.Error.None) { return }
	_, value_error := semantic.artifact_symbol(artifact, "int", inner, .Variable, boolean, false, {})
	if !testing.expect_value(t, value_error, semantic.Error.None) { return }
	missing, missing_error := resolve_type(artifact, inner, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, missing_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, missing.missing_name, "int")
}

@(test)
resolve_default_int_spelling :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "int", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spelling, "int")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Integer)
	testing.expect(t, info.bits == 0)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_simd_unwraps_array :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "#simd[4]f32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	info, info_error := semantic.type_info(artifact, made.pattern)
	testing.expect_value(t, info_error, semantic.Error.None)
	testing.expect(t, info.kind == .Array)
	testing.expect_value(t, info.count, u64(4))
	element, element_error := semantic.type_info(artifact, info.elem_a)
	testing.expect_value(t, element_error, semantic.Error.None)
	testing.expect(t, element.kind == .Float)
	testing.expect_value(t, element.bits, u16(32))
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_proc_signature_simple :: proc(t: ^testing.T) {	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "proc(x: int)", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	info, info_error := semantic.type_info(artifact, made.pattern)
	testing.expect_value(t, info_error, semantic.Error.None)
	testing.expect(t, info.kind == .Proc)
	testing.expect(t, info.params != 0, "a resolved signature mints a parameter scope")
	testing.expect(t, info.results != 0, "a resolved signature mints a result scope")
	testing.expect_value(t, info.conv_len, u32(0))
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_proc_signature_results :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "proc(x: int) -> (a, b: int)", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	info, info_error := semantic.type_info(artifact, made.pattern)
	testing.expect_value(t, info_error, semantic.Error.None)
	testing.expect(t, info.kind == .Proc)
	testing.expect(t, info.results != 0, "a multi-result signature mints a result scope")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_proc_signature_undeclared_param :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "proc(x: Undefined)", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, made.pattern, 0)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.missing_name, "Undefined")
}

@(test)
resolve_proc_signature_rejects_poly :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "proc(x: $T)", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Unsupported_Shape)
	testing.expect_value(t, made.pattern, 0)
	testing.expect_value(t, made.spec, 0)
}

@(test)
resolve_poly_variable_mints_and_reuses :: proc(t: ^testing.T) {
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	first_fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&first_fixture)
	if !make_resolve_fixture(t, "$T", &first_fixture, 2) {
		return
	}
	first, first_error := resolve_type(artifact, scope, first_fixture.snapshot, first_fixture.nodes, first_fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, first_error, Resolve_Error.None)
	testing.expect_value(t, first.spec, 0)
	testing.expect_value(t, first.spelling, "$T")
	first_info, _ := semantic.type_info(artifact, first.pattern)
	testing.expect(t, first_info.kind == .Poly)
	second_fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&second_fixture)
	if !make_resolve_fixture(t, "$T", &second_fixture, 3) {
		return
	}
	second, second_error := resolve_type(artifact, scope, second_fixture.snapshot, second_fixture.nodes, second_fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, second_error, Resolve_Error.None)
	testing.expect_value(t, second.pattern, first.pattern)
	third_fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&third_fixture)
	if !make_resolve_fixture(t, "$E", &third_fixture, 4) {
		return
	}
	third, third_error := resolve_type(artifact, scope, third_fixture.snapshot, third_fixture.nodes, third_fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, third_error, Resolve_Error.None)
	testing.expect(t, third.pattern != first.pattern)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_specialization_binds_both_variables :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "$T/[]$E", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spelling, "$T/[]$E")
	pattern_info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, pattern_info.kind == .Poly)
	spec_info, _ := semantic.type_info(artifact, made.spec)
	testing.expect(t, spec_info.kind == .Slice)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_composite_shapes :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "map[string][3]^i32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "map[string][3]^i32")
	top, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, top.kind == .Map)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_array_count_exact :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "[3]int", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Array)
	testing.expect_value(t, info.count, u64(3))
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_undeclared_name_reports_failure :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "Nope", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, made.missing_name, "Nope")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_unsupported_shapes_fail_closed :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "[dynamic]int", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	_, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Unsupported_Shape)
	length_fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&length_fixture)
	if !make_resolve_fixture(t, "[$N]int", &length_fixture, 5) {
		return
	}
	_, length_error := resolve_type(artifact, scope, length_fixture.snapshot, length_fixture.nodes, length_fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, length_error, Resolve_Error.Unsupported_Shape)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(private="package", require_results)
declare_resolve_enum :: proc(t: ^testing.T, artifact: semantic.Artifact, scope: semantic.Scope_ID, name: string) -> (enum_type: semantic.Type_ID, ok: bool) {
	members, scope_error := semantic.artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, scope_error, semantic.Error.None) || members == 0 {
		return 0, false
	}
	base, base_error := semantic.artifact_integer(artifact, true, 0)
	if !testing.expect_value(t, base_error, semantic.Error.None) || base == 0 {
		return 0, false
	}
	made, made_error := semantic.artifact_enum(artifact, members, base)
	if !testing.expect_value(t, made_error, semantic.Error.None) || made == 0 {
		return 0, false
	}
	symbol, symbol_error := semantic.artifact_symbol(artifact, name, scope, .Type_Name, made, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) || symbol == 0 {
		return 0, false
	}
	return made, true
}

@(test)
resolve_bit_set_domain :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "bit_set[E]", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	enum_type, enum_ok := declare_resolve_enum(t, artifact, scope, "E")
	if !enum_ok {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "bit_set[E]")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Bit_Set)
	testing.expect_value(t, info.elem_a, enum_type)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_bit_set_undeclared_domain :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "bit_set[Nope]", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, made.missing_name, "Nope")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_bit_set_backing :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "bit_set[E; u16]", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	enum_type, enum_ok := declare_resolve_enum(t, artifact, scope, "E")
	if !enum_ok {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "bit_set[E; u16]")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Bit_Set)
	testing.expect_value(t, info.elem_a, enum_type)
	backing, _ := semantic.type_info(artifact, info.elem_b)
	testing.expect(t, backing.kind == .Integer)
	testing.expect_value(t, backing.bits, u16(16))
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_bit_set_undeclared_backing :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "bit_set[E; Nope]", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	_, enum_ok := declare_resolve_enum(t, artifact, scope, "E")
	if !enum_ok {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, made.missing_name, "Nope")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_bit_set_non_enum_domain :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "bit_set[i32]", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	_, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Artifact_Failure)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_builtin_any :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "any", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "any")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Any)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_builtin_cstring :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "cstring", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "cstring")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .CString)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_matrix_decimal_dimensions :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "matrix[2, 3]f32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "matrix[2, 3]f32")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Matrix)
	testing.expect_value(t, info.rows, u64(2))
	testing.expect_value(t, info.cols, u64(3))
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_matrix_bad_element_stays_silent :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "matrix[2, 2]bool", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	_, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Unsupported_Shape)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_matrix_computed_dimensions_stay_silent :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "matrix[n, 2]f32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	_, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.Unsupported_Shape)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_matrix_validated_cache_resolves :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "matrix[n, 2]f32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	float, _ := semantic.artifact_float(artifact, 32)
	minted, _ := semantic.artifact_matrix(artifact, float, 4, 2)
	if minted == 0 {
		return
	}
	cache := make(Matrix_Dim_Cache, 4, context.allocator)
	defer delete(cache)
	inner: syntax.Node_ID
	for node, i in fixture.nodes {
		if node.parent == fixture.root {
			inner = syntax.Node_ID(i + 1)
			break
		}
	}
	testing.expect(t, inner != 0)
	if inner == 0 {
		return
	}
	type_node, type_ok := resolve_at(fixture.nodes, inner)
	testing.expect(t, type_ok)
	if !type_ok {
		return
	}
	testing.expect_value(t, type_node.kind, syntax.Kind.Matrix_Type)
	cache[type_node.span] = Matrix_Dim_Entry{status = .Valid, type = minted}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, &cache)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.pattern, minted)
	testing.expect_value(t, made.spelling, "matrix[n, 2]f32")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_matrix_pending_cache_replays_undeclared :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "matrix[n, 2]f32", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	cache := make(Matrix_Dim_Cache, 4, context.allocator)
	defer delete(cache)
	inner: syntax.Node_ID
	for node, i in fixture.nodes {
		if node.parent == fixture.root {
			inner = syntax.Node_ID(i + 1)
			break
		}
	}
	testing.expect(t, inner != 0)
	if inner == 0 {
		return
	}
	type_node, type_ok := resolve_at(fixture.nodes, inner)
	testing.expect(t, type_ok)
	if !type_ok {
		return
	}
	testing.expect_value(t, type_node.kind, syntax.Kind.Matrix_Type)
	cache[type_node.span] = Matrix_Dim_Entry{status = .Pending, name = "N", span = type_node.span}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, &cache)
	testing.expect_value(t, resolve_error, Resolve_Error.Undeclared_Name)
	testing.expect_value(t, made.missing_name, "N")
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}

@(test)
resolve_builtin_typeid :: proc(t: ^testing.T) {
	fixture: Resolve_Fixture
	defer destroy_resolve_fixture(&fixture)
	if !make_resolve_fixture(t, "typeid", &fixture) {
		return
	}
	artifact: semantic.Artifact
	scope: semantic.Scope_ID
	defer semantic.destroy_artifact(&artifact)
	if !make_resolve_artifact(t, &artifact, &scope) {
		return
	}
	made, resolve_error := resolve_type(artifact, scope, fixture.snapshot, fixture.nodes, fixture.root, default_check_description(), context.allocator, nil)
	testing.expect_value(t, resolve_error, Resolve_Error.None)
	testing.expect_value(t, made.spec, 0)
	testing.expect_value(t, made.spelling, "typeid")
	info, _ := semantic.type_info(artifact, made.pattern)
	testing.expect(t, info.kind == .Typeid)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
}
