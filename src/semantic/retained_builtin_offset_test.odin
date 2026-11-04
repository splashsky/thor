package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_builtin_offset_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test, selector: bool) -> bool {
	text := "L(x.y)" if selector else "L(x,y)"
	if !retained_builtin_test_make(t, f, text, .Identifier) {return false}
	syntax.destroy_tree(&f.tree)
	separator: type_of((syntax.Token{}).kind) = .Comma
	if selector {separator = .Dot}
	tokens := [7]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = separator, span = {1, 3, 4}, origin = 3},
		{kind = .Identifier, span = {1, 4, 5}, origin = 4},
		{kind = .Close_Paren, span = {1, 5, 6}, origin = 5},
		{kind = .EOF, span = {1, 6, 6}, origin = 6},
	}
	nodes := [8]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
		{kind = .Selector_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Name, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
	}
	node_count := 8
	if !selector {
		nodes[4] = {kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}}
		nodes[5] = {kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}}
		node_count = 6
	}
	tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_offset_of and m3builtin_offset_indirect.
@(test)
retained_builtin_offsets_promoted_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {selector, indirect: bool}{{false, false}, {true, false}, {false, true}}) {
		f: Retained_Builtin_Test
		if !retained_builtin_offset_test_make(t, &f, example.selector) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		u8_type, _ := retained_typed_basic(f.artifact, .U8)
		u32_type, _ := retained_typed_basic(f.artifact, .U32)
		u64_type, _ := retained_typed_basic(f.artifact, .U64)
		inner_scope, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "a", inner_scope, .Variable, u8_type, false, {})
		_, _ = artifact_symbol(f.artifact, "y", inner_scope, .Variable, u32_type, false, {})
		inner, _ := retained_struct_type(f.artifact, inner_scope)
		field_type := inner
		if example.indirect {field_type, _ = artifact_pointer(f.artifact, inner)}
		outer_scope, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "pad", outer_scope, .Variable, u64_type, false, {})
		carrier, _ := artifact_symbol(f.artifact, "inner", outer_scope, .Variable, field_type, false, {})
		if !testing.expect_value(t, retained_struct_add_using(f.artifact, outer_scope, carrier, {}), Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}

		// Reference: m3builtin_offset_of_by_string.
		@(test)
		retained_builtin_offset_by_string_selects_fields :: proc(t: ^testing.T) {
			for example in ([?]struct {name, offset: string, indirect: bool}{
				{"pad", "0", false}, {"y", "12", false},
				{"y", "", true}, {"missing", "", false},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_offset_test_make(t, &f, false) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				u8_type, _ := retained_typed_basic(f.artifact, .U8)
				u32_type, _ := retained_typed_basic(f.artifact, .U32)
				u64_type, _ := retained_typed_basic(f.artifact, .U64)
				inner_scope, _ := artifact_scope(f.artifact, 0, .Block)
				_, _ = artifact_symbol(f.artifact, "a", inner_scope, .Variable, u8_type, false, {})
				_, _ = artifact_symbol(f.artifact, "y", inner_scope, .Variable, u32_type, false, {})
				inner, _ := retained_struct_type(f.artifact, inner_scope)
				field_type := inner
				if example.indirect {field_type, _ = artifact_pointer(f.artifact, inner)}
				outer_scope, _ := artifact_scope(f.artifact, 0, .Block)
				_, _ = artifact_symbol(f.artifact, "pad", outer_scope, .Variable, u64_type, false, {})
				carrier, _ := artifact_symbol(f.artifact, "inner", outer_scope, .Variable, field_type, false, {})
				if !testing.expect_value(t, retained_struct_add_using(f.artifact, outer_scope, carrier, {}), Error.None) {
					retained_builtin_test_destroy(&f)
					return
				}

				// Reference: m3builtin_offset_string_bad_constant, m3builtin_offset_string_empty, and bystring_string.
				@(test)
				retained_builtin_offset_by_string_rejects_bad_fields :: proc(t: ^testing.T) {
					for example in 0..<3 {
						f: Retained_Builtin_Test
						if !retained_builtin_offset_test_make(t, &f, false) {retained_builtin_test_destroy(&f); return}
						if example == 1 {
							syntax.destroy_tree(&f.tree)
							source.destroy_snapshot(&f.snapshot)
							snapshot, snapshot_error := source.create_snapshot(1, "input", "L(x,(y))", context.allocator)
							if !testing.expect_value(t, snapshot_error, source.Error.None) {retained_builtin_test_destroy(&f); return}
							f.snapshot = snapshot
							tokens := [9]syntax.Token{
								{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
								{kind = .Identifier, span = {1, 2, 3}, origin = 2}, {kind = .Comma, span = {1, 3, 4}, origin = 3},
								{kind = .Open_Paren, span = {1, 4, 5}, origin = 4}, {kind = .Identifier, span = {1, 5, 6}, origin = 5},
								{kind = .Close_Paren, span = {1, 6, 7}, origin = 6}, {kind = .Close_Paren, span = {1, 7, 8}, origin = 7},
								{kind = .EOF, span = {1, 8, 8}, origin = 8},
							}
							nodes := [7]syntax.Node{
								{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
								{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
								{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
								{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
								{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
								{kind = .Parenthesized_Expression, parent = 4, span = {1, 4, 7}, tokens = {4, 7}},
								{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
							}
							tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
							if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
							f.tree = tree
						}
						data := (^Retained_Checker_Data)(f.checker)
						members, _ := artifact_scope(f.artifact, 0, .Block)
						struct_type, _ := retained_struct_type(f.artifact, members)
						_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = struct_type})
						if example == 1 {
							integer, _ := retained_untyped_basic(f.artifact, .Integer)
							exact, _ := retained_store_exact(data, 0, exact_test_int("42"))
							_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = exact})
						} else if example == 2 {
							string_type, _ := retained_untyped_basic(f.artifact, .String)
							exact, _ := retained_store_exact(data, 0, exact_string(""))
							_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
						} else {
							string_type, _ := retained_typed_basic(f.artifact, .String)
							_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = string_type})
						}
						input := retained_builtin_test_input(&f)
						messages: [1]diagnostic.Message
						text: [96]u8
						sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
						input.diagnostics = &sink
						report: Uncovered_Report
						result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Offset_Of_By_String), &report)
						if testing.expect_value(t, error, Error.None) {
							testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
							if testing.expect_value(t, sink.message_count, 1) {
								testing.expect_value(t, messages[0].message, "Expected a constant (non-empty) string for field argument")
								testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
								expected := source.Span{1, 4, 5}
								if example == 1 {expected = {1, 5, 6}}
								testing.expect_value(t, messages[0].primary, expected)
							}
						}

						// Reference: m3builtin_offset_promoted_bit_field.
						@(test)
						retained_builtin_offsets_promoted_bit_fields :: proc(t: ^testing.T) {
							for kind in ([?]Builtin_Kind{.Offset_Of, .Offset_Of_By_String}) {
								for later in ([?]bool{false, true}) {
									f: Retained_Builtin_Test
									if !retained_builtin_offset_test_make(t, &f, false) {retained_builtin_test_destroy(&f); return}
									data := (^Retained_Checker_Data)(f.checker)
									u8_type, _ := retained_typed_basic(f.artifact, .U8)
									u16_type, _ := retained_typed_basic(f.artifact, .U16)
									fields := [?]Retained_Bit_Field{{"y", u8_type, 3, {}}, {"z", u8_type, 5, {}}}
									if later {fields[0].name, fields[1].name = "z", "y"}
									bits, bit_error := retained_bit_field_type(f.artifact, u16_type, fields[:], target.windows_amd64())
									if !testing.expect_value(t, bit_error, Error.None) {retained_builtin_test_destroy(&f); return}
									outer_scope, _ := artifact_scope(f.artifact, 0, .Block)
									_, _ = artifact_symbol(f.artifact, "pad", outer_scope, .Variable, u8_type, false, {})
									carrier, _ := artifact_symbol(f.artifact, "bits", outer_scope, .Variable, bits, false, {})
									if !testing.expect_value(t, retained_struct_add_using(f.artifact, outer_scope, carrier, {}), Error.None) {
										retained_builtin_test_destroy(&f)
										return
									}
									outer, _ := retained_struct_type(f.artifact, outer_scope)
									_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = outer})
									string_type, _ := retained_untyped_basic(f.artifact, .String)
									exact, _ := retained_store_exact(data, 0, exact_string("y"))
									_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
									entries: [1]Builtin_Uncovered
									report := Uncovered_Report{builtins = entries[:]}
									result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
									if later {
										testing.expect_value(t, error, Error.Uncovered_Construct)
										testing.expect_value(t, report.builtin_total, u64(1))
									} else if testing.expect_value(t, error, Error.None) {
										testing.expect_value(t, result.mode, Addressing_Mode.Constant)
										testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "2")
									}
									retained_builtin_test_destroy(&f)
								}
							}
						}
						retained_builtin_test_destroy(&f)
					}
				}
				outer, _ := retained_struct_type(f.artifact, outer_scope)
				named, _ := artifact_distinct(f.artifact, outer)
				_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = named})
				string_type, _ := retained_untyped_basic(f.artifact, .String)
				exact, _ := retained_store_exact(data, 0, exact_string(example.name))
				_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Offset_Of_By_String), &report)
				if example.offset == "" {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				} else if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Constant)
					basic, basic_error := retained_basic_info(f.artifact, result.type)
					testing.expect_value(t, basic_error, Error.None)
					testing.expect_value(t, basic.typed, target.Basic_Kind.Uintptr)
					testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.offset)
				}
				retained_builtin_test_destroy(&f)
			}
		}
		outer, _ := retained_struct_type(f.artifact, outer_scope)
		named, _ := artifact_distinct(f.artifact, outer)
		if example.selector {
			pointer, _ := artifact_pointer(f.artifact, named)
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		} else {
			_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = named})
		}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Offset_Of), &report)
		if example.indirect {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			basic, basic_error := retained_basic_info(f.artifact, result.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.typed, target.Basic_Kind.Uintptr)
			testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "12")
		}
		retained_builtin_test_destroy(&f)
	}
}
