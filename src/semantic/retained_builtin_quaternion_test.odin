package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_builtin_quaternion_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test, duplicate: bool, long_names: bool = false) -> bool {
	text := "L(x=a,w=b,y=c,x=d)" if duplicate else "L(z=a,w=b,y=c,x=d)"
	if long_names {text = "L(kmag=a,real=b,jmag=c,imag=d)"}
	if !retained_builtin_test_make(t, f, text, .Identifier) {return false}
	syntax.destroy_tree(&f.tree)
	tokens: [19]syntax.Token
	tokens[0] = {kind = .Identifier, span = {1, 0, 1}}
	tokens[1] = {kind = .Open_Paren, span = {1, 1, 2}, origin = 1}
	position := 2
	for i in 0..<4 {
		width := 4 if long_names else 1
		index := 2 + 4 * i
		tokens[index] = {kind = .Identifier, span = {1, u64(position), u64(position + width)}, origin = type_of((syntax.Token{}).origin)(index)}
		position += width
		tokens[index + 1] = {kind = .Assign, span = {1, u64(position), u64(position + 1)}, origin = type_of((syntax.Token{}).origin)(index + 1)}
		position += 1
		tokens[index + 2] = {kind = .Identifier, span = {1, u64(position), u64(position + 1)}, origin = type_of((syntax.Token{}).origin)(index + 2)}
		position += 1
		separator: type_of((syntax.Token{}).kind) = .Comma
		if i == 3 {separator = .Close_Paren}
		tokens[index + 3] = {kind = separator, span = {1, u64(position), u64(position + 1)}, origin = type_of((syntax.Token{}).origin)(index + 3)}
		position += 1
	}
	tokens[18] = {kind = .EOF, span = {1, u64(position), u64(position)}, origin = 18}
	nodes: [20]syntax.Node
	nodes[0] = {kind = .File, span = {1, 0, u64(position)}, tokens = {0, 19}}
	nodes[1] = {kind = .Call_Expression, parent = 1, span = {1, 0, u64(position)}, tokens = {0, 18}}
	nodes[2] = {kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}}
	nodes[3] = {kind = .Argument_List, parent = 2, span = {1, 1, u64(position)}, tokens = {1, 18}}
	for i in 0..<4 {
		index := syntax.Token_Index(2 + 4 * i)
		name := tokens[int(index)]
		operator := tokens[int(index) + 1]
		value := tokens[int(index) + 2]
		parent := syntax.Node_ID(5 + 4 * i)
		nodes[4 + 4 * i] = {kind = .Named_Argument, parent = 4, span = {1, name.span.start, value.span.end}, tokens = {index, index + 3}}
		nodes[5 + 4 * i] = {kind = .Identifier_Expression, parent = parent, span = name.span, tokens = {index, index + 1}}
		nodes[6 + 4 * i] = {kind = .Operator, parent = parent, span = operator.span, tokens = {index + 1, index + 2}}
		nodes[7 + 4 * i] = {kind = .Identifier_Expression, parent = parent, span = value.span, tokens = {index + 2, index + 3}}
	}
	tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_quaternion.
@(test)
retained_builtin_quaternion_constructs_ordered_components :: proc(t: ^testing.T) {
	for example in ([?]struct {runtime, long_names: bool}{{false, false}, {false, true}, {true, true}}) {
		f: Retained_Builtin_Test
		if !retained_builtin_quaternion_test_make(t, &f, false, example.long_names) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		kinds := [?]target.Basic_Kind{.I8, .I16, .I32, .I64}
		values := [?]string{"3", "1", "2", "4"}
		names := [?]string{"a", "b", "c", "d"}
		float, _ := retained_typed_basic(f.artifact, .F64)
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		quaternion, _ := retained_typed_basic(f.artifact, .Quaternion256)
		hint, _ := artifact_distinct(f.artifact, quaternion)
		for i in 0..<4 {
			type, _ := retained_typed_basic(f.artifact, kinds[i])
			if example.runtime {type = untyped}
			exact, _ := retained_store_exact(data, 0, exact_test_int(values[i]))
			operand := Retained_Operand{mode = .Constant, type = type, exact = exact}
			symbol_kind := Symbol_Kind.Constant
			if example.runtime && i == 1 {
				operand, symbol_kind = {mode = .Variable, type = float}, .Variable
			}
			_, _ = retained_universe_add(data, names[i], symbol_kind, operand)
		}
		input := retained_builtin_test_input(&f)
		if example.runtime {input.expected_type = hint}
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Quaternion), &report)
		if testing.expect_value(t, error, Error.None) {
			if example.runtime {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, hint)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				basic, _ := retained_basic_info(f.artifact, result.type)
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Quaternion)
				value := data.values[int(result.exact) - 1].value
				testing.expect_value(t, value.kind, Exact_Kind.Quaternion)
				for component, i in ([?]f64{1, 4, 2, 3}) {
					testing.expect_value(t, value.components[i].float, component)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_quaternion_duplicate and m3builtin_quaternion_arity.
@(test)
retained_builtin_quaternion_reports_duplicate_and_arity :: proc(t: ^testing.T) {
	for arity in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		ok := retained_builtin_test_make(t, &f, "L(x)", .Identifier) if arity else retained_builtin_quaternion_test_make(t, &f, true)
		if !ok {retained_builtin_test_destroy(&f); return}
		if !arity {
			data := (^Retained_Checker_Data)(f.checker)
			type, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
			for name in ([?]string{"a", "b", "c", "d"}) {
				_, _ = retained_universe_add(data, name, .Constant, {mode = .Constant, type = type, exact = exact})
			}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Quaternion), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				message := "Too few arguments for 'L', expected 4, got 1" if arity else "Previously assigned field: 'x'"
				primary := source.Span{1, 3, 3} if arity else source.Span{1, 14, 15}
				testing.expect_value(t, messages[0].message, message)
				testing.expect_value(t, messages[0].primary, primary)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
