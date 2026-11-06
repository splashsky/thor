package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_enum_set_membership.
@(test)
retained_enum_set_membership_infers_and_folds :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, invert, backing, positive, runtime, expected: bool, mask: string}{
		{false, false, false, false, false, true, "33"},
		{true, false, false, false, false, false, "32"},
		{false, true, false, false, false, true, "32"},
		{true, true, false, false, false, false, "33"},
		{false, false, true, true, false, true, "8"},
		{true, false, true, true, false, false, "1"},
		{false, false, false, true, false, true, "1"},
		{true, true, false, true, false, true, "4"},
		{false, false, true, true, true, false, "0"},
		{true, true, true, true, true, false, "0"},
	}) {
		op_text := "not_in" if example.invert else "in"
		spelling: string
		if example.wrapped {
			spelling = "(.A) not_in (s)" if example.invert else "(.A) in (s)"
		} else {
			spelling = ".A not_in s" if example.invert else ".A in s"
		}

		snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		left_end: u64 = 4 if example.wrapped else 2
		op_start, op_end := left_end + 1, left_end + 1 + u64(len(op_text))
		right_start := op_end + 1
		end := u64(len(spelling))
		op_kind := type_of((syntax.Token{}).kind).Kw_Not_In if example.invert else type_of((syntax.Token{}).kind).Kw_In
		tokens: [11]syntax.Token
		nodes: [9]syntax.Node
		token_count, node_count := 0, 0
		if example.wrapped {
			tokens = {
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Paren, span = {1, 3, 4}},
				{kind = op_kind, span = {1, op_start, op_end}}, {kind = .Open_Paren, span = {1, right_start, right_start + 1}},
				{kind = .Identifier, span = {1, right_start + 1, right_start + 2}},
				{kind = .Close_Paren, span = {1, right_start + 2, end}}, {kind = .EOF, span = {1, end, end}}, {}, {},
			}
			nodes = {
				{kind = .File, span = {1, 0, end}, tokens = {0, 9}},
				{kind = .Binary_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 8}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 4}},
				{kind = .Implicit_Selector_Expression, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
				{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Name, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 2, span = {1, op_start, op_end}, tokens = {4, 5}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, right_start, end}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 8, span = {1, right_start + 1, right_start + 2}, tokens = {6, 7}},
			}
			token_count, node_count = 9, 9
		} else {
			tokens = {
				{kind = .Dot, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = op_kind, span = {1, op_start, op_end}}, {kind = .Identifier, span = {1, right_start, end}},
				{kind = .EOF, span = {1, end, end}}, {}, {}, {}, {}, {}, {},
			}
			nodes = {
				{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
				{kind = .Binary_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
				{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Name, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Operator, parent = 2, span = {1, op_start, op_end}, tokens = {2, 3}},
				{kind = .Identifier_Expression, parent = 2, span = {1, right_start, end}, tokens = {3, 4}}, {}, {},
			}
			token_count, node_count = 5, 7
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		base, _ := retained_typed_basic(artifact, .I8)
		enum_type, _ := retained_enum_type(artifact, members, base, description)
		named_enum, _ := artifact_distinct(artifact, enum_type)
		a := "3" if example.positive else "-2"
		b := "5" if example.positive else "3"
		member, add_error := retained_enum_add(artifact, enum_type, named_enum, "A", exact_test_int(a), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
		_, add_error = retained_enum_add(artifact, enum_type, named_enum, "B", exact_test_int(b), false, {}, description, context.allocator)
		testing.expect_value(t, add_error, Error.None)
		testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
		backing := Type_ID(0)
		if example.backing {backing, _ = retained_typed_basic(artifact, .U32)}
		set, set_error := retained_enum_bit_set(artifact, named_enum, backing, description, context.allocator)
		testing.expect_value(t, set_error, Error.None)
		named_set, _ := artifact_distinct(artifact, set)
		data := (^Retained_Checker_Data)(checker)
		mask, mask_error := retained_store_exact(data, 0, exact_test_int(example.mask))
		testing.expect_value(t, mask_error, Error.None)
		operand := Retained_Operand{mode = .Constant, type = named_set, exact = mask}
		kind := Symbol_Kind.Constant
		if example.runtime {kind, operand.mode, operand.exact = .Variable, .Variable, 0}
		_, binding_error := retained_universe_add(data, "s", kind, operand)
		testing.expect_value(t, binding_error, Error.None)
		owner, _ := artifact_symbol(artifact, "owner", scope, .Procedure, 0, false, {})
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink, retention_owner = owner,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.runtime {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.exact, Exact_ID(0))
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			if testing.expect(t, result.exact != 0) {
				value := data.values[int(result.exact) - 1].value
				testing.expect_value(t, value.kind, Exact_Kind.Bool)
				testing.expect_value(t, value.boolean, example.expected)
			}
			count, _ := retention_dependency_count(artifact)
			if testing.expect_value(t, count, 1) {
				dependency, _ := retention_dependency_at(artifact, 0)
				testing.expect_value(t, dependency.symbol, member)
			}
		}

		// Reference: m3expr_enum_set_membership and m3expr_enum_set_out_of_range.
		@(test)
		retained_enum_set_membership_checks_identity_and_bounds :: proc(t: ^testing.T) {
			for example in ([?]struct {element, mask: string, wide, other_type, covered, expected: bool}{
				{"-2", "33", false, false, true, true},
				{"0", "33", false, false, true, false},
				{"3", "33", false, false, true, true},
				{"-3", "33", false, false, false, false},
				{"4", "33", false, false, false, false},
				{"-2", "33", false, true, false, false},
				{"-2", "-1", false, false, false, false},
				{"100", "1267650600228229401496703205376", true, false, true, true},
				{"99", "1267650600228229401496703205376", true, false, true, false},
			}) {
				snapshot, snapshot_error := source.create_snapshot(1, "input", "x in s", context.allocator)
				if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
				tokens := [?]syntax.Token{
					{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_In, span = {1, 2, 4}},
					{kind = .Identifier, span = {1, 5, 6}}, {kind = .EOF, span = {1, 6, 6}},
				}
				nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 6}, tokens = {0, 4}},
					{kind = .Binary_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 3}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
					{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 5, 6}, tokens = {2, 3}},
				}
				tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
				artifact, _ := create_artifact(context.allocator)
				checker, _ := create_retained_checker(artifact, context.allocator)
				universe, _ := artifact_scope(artifact, 0, .Universe)
				scope, _ := artifact_scope(artifact, universe, .Package)
				members, _ := artifact_scope(artifact, scope, .Block)
				description := target.windows_amd64()
				testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
				base, _ := retained_typed_basic(artifact, .I8)
				enum_type, _ := retained_enum_type(artifact, members, base, description)
				named, _ := artifact_distinct(artifact, enum_type)
				_, add_error := retained_enum_add(artifact, enum_type, named, "Low", exact_test_int("0" if example.wide else "-2"), false, {}, description, context.allocator)
				testing.expect_value(t, add_error, Error.None)
				_, add_error = retained_enum_add(artifact, enum_type, named, "High", exact_test_int("100" if example.wide else "3"), false, {}, description, context.allocator)
				testing.expect_value(t, add_error, Error.None)
				testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
				set, set_error := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
				testing.expect_value(t, set_error, Error.None)
				operand_type := named
				if example.other_type {operand_type, _ = artifact_distinct(artifact, enum_type)}
				data := (^Retained_Checker_Data)(checker)
				element, _ := retained_store_exact(data, 0, exact_test_int(example.element))
				mask, _ := retained_store_exact(data, 0, exact_test_int(example.mask))
				_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = operand_type, exact = element})
				_, _ = retained_universe_add(data, "s", .Constant, {mode = .Constant, type = set, exact = mask})
				input := Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
					description = description, scratch = context.allocator,
				}
				report: Uncovered_Report
				result, error := check_retained_expression(input, &report)
				if example.covered {
					testing.expect_value(t, error, Error.None)
					testing.expect_value(t, result.mode, Addressing_Mode.Constant)
					if testing.expect(t, result.exact != 0) {
						testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.expected)
					}
				} else {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				}
				destroy_retained_checker(&checker)
				destroy_artifact(&artifact)
				syntax.destroy_tree(&tree)
				source.destroy_snapshot(&snapshot)
			}
		}

		// Reference: m3expr_enum_set_membership.
		@(test)
		retained_enum_set_membership_accepts_explicit_selectors :: proc(t: ^testing.T) {
			for wrapped in ([2]bool{false, true}) {
				spelling := "(E.A) in (s)" if wrapped else "E.A in s"
				snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
				if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
				bare_tokens := [?]syntax.Token{
					{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
					{kind = .Identifier, span = {1, 2, 3}}, {kind = .Kw_In, span = {1, 4, 6}},
					{kind = .Identifier, span = {1, 7, 8}}, {kind = .EOF, span = {1, 8, 8}},
				}
				bare_nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 8}, tokens = {0, 6}},
					{kind = .Binary_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 5}},
					{kind = .Selector_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
					{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
					{kind = .Operator, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
					{kind = .Name, parent = 3, span = {1, 2, 3}, tokens = {2, 3}},
					{kind = .Operator, parent = 2, span = {1, 4, 6}, tokens = {3, 4}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 7, 8}, tokens = {4, 5}},
				}
				wrapped_tokens := [?]syntax.Token{
					{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
					{kind = .Dot, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
					{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Kw_In, span = {1, 6, 8}},
					{kind = .Open_Paren, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
					{kind = .Close_Paren, span = {1, 11, 12}}, {kind = .EOF, span = {1, 12, 12}},
				}
				wrapped_nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 12}, tokens = {0, 10}},
					{kind = .Binary_Expression, parent = 1, span = {1, 0, 12}, tokens = {0, 9}},
					{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
					{kind = .Selector_Expression, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
					{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
					{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
					{kind = .Name, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
					{kind = .Operator, parent = 2, span = {1, 6, 8}, tokens = {5, 6}},
					{kind = .Parenthesized_Expression, parent = 2, span = {1, 9, 12}, tokens = {6, 9}},
					{kind = .Identifier_Expression, parent = 9, span = {1, 10, 11}, tokens = {7, 8}},
				}
				tree, tree_error := syntax.create_tree(snapshot, wrapped_tokens[:] if wrapped else bare_tokens[:],
				                                      wrapped_nodes[:] if wrapped else bare_nodes[:], context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
				artifact, _ := create_artifact(context.allocator)
				checker, _ := create_retained_checker(artifact, context.allocator)
				universe, _ := artifact_scope(artifact, 0, .Universe)
				scope, _ := artifact_scope(artifact, universe, .Package)
				members, _ := artifact_scope(artifact, scope, .Block)
				description := target.windows_amd64()
				testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
				base, _ := retained_typed_basic(artifact, .I8)
				enum_type, _ := retained_enum_type(artifact, members, base, description)
				named, _ := artifact_distinct(artifact, enum_type)
				_, add_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("0"), false, {}, description, context.allocator)
				testing.expect_value(t, add_error, Error.None)
				testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
				set, set_error := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
				testing.expect_value(t, set_error, Error.None)
				data := (^Retained_Checker_Data)(checker)
				mask, _ := retained_store_exact(data, 0, exact_test_int("1"))
				_, _ = retained_universe_add(data, "E", .Type_Name, {mode = .Type, type = named})
				_, _ = retained_universe_add(data, "s", .Constant, {mode = .Constant, type = set, exact = mask})
				input := Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
					description = description, scratch = context.allocator,
				}
				report: Uncovered_Report
				result, error := check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				if testing.expect(t, result.exact != 0) {testing.expect(t, data.values[int(result.exact) - 1].value.boolean)}
				destroy_retained_checker(&checker)
				destroy_artifact(&artifact)
				syntax.destroy_tree(&tree)
				source.destroy_snapshot(&snapshot)
			}
		}
		testing.expect_value(t, sink.message_count, 0)
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
