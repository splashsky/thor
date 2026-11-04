package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_type_of and m3builtin_type_of_untyped.
@(test)
retained_builtin_type_of_preserves_typed_identity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	argument, _ := syntax.node(f.tree, 5)
	basic, _ := retained_typed_basic(f.artifact, .U32)
	distinct_type, _ := artifact_distinct(f.artifact, basic)
	report: Uncovered_Report
	result, error := retained_builtin_type_of(input, Builtin_ID(Builtin_Kind.Type_Of), &report, node, argument, {mode = .Constant, type = distinct_type})
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Type)
	testing.expect_value(t, result.type, distinct_type)
	testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
	uncovered: [1]Builtin_Uncovered
	report.builtins = uncovered[:]
	_, type_error := retained_builtin_type_of(input, Builtin_ID(Builtin_Kind.Type_Of), &report, node, argument, {mode = .Type, type = basic})
	testing.expect_value(t, type_error, Error.Uncovered_Construct)
}

// Reference: m3builtin_type_of_composite.
@(test)
retained_builtin_type_of_preserves_composite_identity :: proc(t: ^testing.T) {
	for domain in ([4]string{"struct", "array", "slice", "pointer"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .U8)
		type: Type_ID
		switch domain {
		case "struct":
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "value", members, .Variable, element, false, {})
			type, _ = retained_struct_type(f.artifact, members)
		case "array":
			array, _ := artifact_array(f.artifact, element, 3)
			type, _ = artifact_distinct(f.artifact, array)
		case "slice": type, _ = artifact_slice(f.artifact, element)
		case "pointer": type, _ = artifact_pointer(f.artifact, element)
		}
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Type_Of), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Type)
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_type_of_defers_polymorphic_composite :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	poly, _ := artifact_poly(f.artifact, "T")
	slice, _ := artifact_slice(f.artifact, poly)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = slice})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Type_Of), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

@(test)
retained_builtin_type_of_untyped_finds_argument :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(1)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(1)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Type_Of), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'type_of' of untyped integer cannot be determined")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
	}
}
