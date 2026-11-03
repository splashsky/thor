package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_builtin_simd_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test, count: int, distinct_names := false) -> bool {
	if !retained_builtin_test_make(t, f, "L(x)", .Identifier) {return false}
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	text: [1024]u8
	at := copy(text[:], "L(x")
	for i in 0..<count {
		at += copy(text[at:], ",y")
		if distinct_names {text[at - 1] = u8('y') + u8(i)}
	}
	at += copy(text[at:], ")")
	snapshot, snapshot_error := source.create_snapshot(1, "input", string(text[:at]), context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return false}
	f.snapshot = snapshot
	tokens := make([dynamic]syntax.Token, context.allocator)
	defer delete(tokens)
	append(&tokens, syntax.Token{kind = .Identifier, span = {1, 0, 1}})
	append(&tokens, syntax.Token{kind = .Open_Paren, span = {1, 1, 2}, origin = 1})
	append(&tokens, syntax.Token{kind = .Identifier, span = {1, 2, 3}, origin = 2})
	for i in 0..<count {
		start := u64(3 + 2 * i)
		append(&tokens, syntax.Token{kind = .Comma, span = {1, start, start + 1}, origin = type_of((syntax.Token{}).origin)(len(tokens))})
		append(&tokens, syntax.Token{kind = .Identifier, span = {1, start + 1, start + 2}, origin = type_of((syntax.Token{}).origin)(len(tokens))})
	}
	append(&tokens, syntax.Token{kind = .Close_Paren, span = {1, u64(at - 1), u64(at)}, origin = type_of((syntax.Token{}).origin)(len(tokens))})
	append(&tokens, syntax.Token{kind = .EOF, span = {1, u64(at), u64(at)}, origin = type_of((syntax.Token{}).origin)(len(tokens))})
	nodes := make([dynamic]syntax.Node, context.allocator)
	defer delete(nodes)
	append(&nodes, syntax.Node{kind = .File, span = {1, 0, u64(at)}, tokens = {0, syntax.Token_Index(len(tokens))}})
	append(&nodes, syntax.Node{kind = .Call_Expression, parent = 1, span = {1, 0, u64(at)}, tokens = {0, syntax.Token_Index(len(tokens) - 1)}})
	append(&nodes, syntax.Node{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}})
	append(&nodes, syntax.Node{kind = .Argument_List, parent = 2, span = {1, 1, u64(at)}, tokens = {1, syntax.Token_Index(len(tokens) - 1)}})
	append(&nodes, syntax.Node{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}})
	for i in 0..<count {
		start := u64(4 + 2 * i)
		index := syntax.Token_Index(4 + 2 * i)
		append(&nodes, syntax.Node{kind = .Identifier_Expression, parent = 4, span = {1, start, start + 1}, tokens = {index, index + 1}})
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_swizzle_simd, m3builtin_swizzle_simd_power, and m3builtin_swizzle_simd_limit.
@(test)
retained_builtin_swizzle_simd_checks_shape :: proc(t: ^testing.T) {
	for example in ([?]struct {count: int, message: string}{
		{2, ""},
		{3, "'swizzle' with a #simd vector must have a power of two arguments, got 3"},
		{65, "'swizzle' with a #simd vector must have a power of two arguments, got 65"},
		{128, "'swizzle' constructs a #simd vector beyond the maximum element count of 64, got 128"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, example.count) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .F32)
		vector, _ := retained_simd_type(f.artifact, element, 4)
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		zero, _ := retained_store_exact(data, 0, exact_test_int("0"))
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = vector})
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = zero})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Swizzle), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.message == "" {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				info, info_error := type_info(f.artifact, result.type)
				testing.expect_value(t, info_error, Error.None)
				testing.expect_value(t, info.kind, Type_Kind.SIMD)
				testing.expect_value(t, info.elem_a, element)
				testing.expect_value(t, info.count, u64(example.count))
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, example.message)
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, u64(4 + 2 * example.count)})
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
