package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_pointer_identity_cast_respects_vet_policy :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "p", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}},
	}

	// Reference: m3fmt_pointer_constant, m3fmt_pointer_constant_wasm and their wrapped forms.
	@(test)
	retained_uintptr_pointer_constants_keep_exact_values :: proc(t: ^testing.T) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		defer retained_builtin_test_destroy(&f)
		raw, _ := retained_typed_basic(f.artifact, .Rawptr)
		uintptr_type, _ := retained_typed_basic(f.artifact, .Uintptr)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		pointer, _ := artifact_pointer(f.artifact, integer)
		data := (^Retained_Checker_Data)(f.checker)
		for example in ([?]struct {description: target.Description, text: string}{
			{target.windows_amd64(), "18446744073709551615"},
			{target.js_wasm32(), "4294967295"},
		}) {
			exact, exact_error := retained_store_exact(data, 0, {
				kind = .Integer, components = {{kind = .Integer, text = example.text}, {}, {}, {}},
			})
			if !testing.expect_value(t, exact_error, Error.None) {return}
			input := retained_builtin_test_input(&f)
			input.description = example.description
			report: Uncovered_Report
			original := Retained_Operand{mode = .Constant, type = uintptr_type, exact = exact}
			converted, error := retained_cast_value(input, &report, original, raw, false)
			if !testing.expect_value(t, error, Error.None) {continue}
			testing.expect_value(t, converted.mode, Addressing_Mode.Constant)
			testing.expect_value(t, converted.exact, exact)
			typed, typed_error := retained_cast_value(input, &report, converted, pointer, false)
			testing.expect_value(t, typed_error, Error.None)
			testing.expect_value(t, typed.exact, exact)
			round_trip, round_error := retained_cast_value(input, &report, typed, uintptr_type, false)
			testing.expect_value(t, round_error, Error.None)
			testing.expect_value(t, round_trip.exact, exact)
			input.options.vet = {.Cast}
			_, vet_error := retained_cast_value(input, &report, converted, raw, true)
			testing.expect_value(t, vet_error, Error.Uncovered_Construct)
		}
		too_large, _ := retained_store_exact(data, 0, {
			kind = .Integer, components = {{kind = .Integer, text = "4294967296"}, {}, {}, {}},
		})
		input := retained_builtin_test_input(&f)
		input.description = target.js_wasm32()
		report: Uncovered_Report
		_, width_error := retained_cast_value(input, &report, {mode = .Constant, type = uintptr_type, exact = too_large}, raw, false)
		testing.expect_value(t, width_error, Error.Uncovered_Construct)
		_, integer_error := retained_cast_value(input, &report, {mode = .Constant, type = integer, exact = too_large}, raw, false)
		testing.expect_value(t, integer_error, Error.Uncovered_Construct)
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	pointer, _ := retained_typed_basic(artifact, .Rawptr)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	value := Retained_Operand{mode = .Variable, type = pointer, provenance = {2, nodes[1].span}}
	report: Uncovered_Report
	converted, error := retained_cast_value(input, &report, value, pointer, true)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, converted.mode, Addressing_Mode.Value)
	testing.expect_value(t, converted.type, pointer)
	input.options.vet = {.Cast}
	_, vet_error := retained_cast_value(input, &report, value, pointer, true)
	testing.expect_value(t, vet_error, Error.Uncovered_Construct)
	_, call_error := retained_cast_value(input, &report, value, pointer, false)
	testing.expect_value(t, call_error, Error.None)
}
