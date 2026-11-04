package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

// Reference: m3generics_record_type_parameter.
@(test)
retained_generic_record_instantiates_type_parameters :: proc(t: ^testing.T) {
	for valid_field in ([?]bool{true, false}) {
		text := "Box::struct(T:typeid){value:T}\nBox(int)\n$T/Box($E)" if valid_field else "Box::struct(T:typeid){value:X}\nBox(int)\n$T/Box($E)"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 3}, origin = 0},
			{kind = .Colon, span = {1, 3, 4}, origin = 1},
			{kind = .Colon, span = {1, 4, 5}, origin = 2},
			{kind = .Kw_Struct, span = {1, 5, 11}, origin = 3},
			{kind = .Open_Paren, span = {1, 11, 12}, origin = 4},
			{kind = .Identifier, span = {1, 12, 13}, origin = 5},
			{kind = .Colon, span = {1, 13, 14}, origin = 6},
			{kind = .Identifier, span = {1, 14, 20}, origin = 7},
			{kind = .Close_Paren, span = {1, 20, 21}, origin = 8},
			{kind = .Open_Brace, span = {1, 21, 22}, origin = 9},
			{kind = .Identifier, span = {1, 22, 27}, origin = 10},
			{kind = .Colon, span = {1, 27, 28}, origin = 11},
			{kind = .Identifier, span = {1, 28, 29}, origin = 12},
			{kind = .Close_Brace, span = {1, 29, 30}, origin = 13},
			{kind = .Identifier, span = {1, 31, 34}, origin = 14},
			{kind = .Open_Paren, span = {1, 34, 35}, origin = 15},
			{kind = .Identifier, span = {1, 35, 38}, origin = 16},
			{kind = .Close_Paren, span = {1, 38, 39}, origin = 17},
			{kind = .Dollar, span = {1, 40, 41}, origin = 18},
			{kind = .Identifier, span = {1, 41, 42}, origin = 19},
			{kind = .Divide, span = {1, 42, 43}, origin = 20},
			{kind = .Identifier, span = {1, 43, 46}, origin = 21},
			{kind = .Open_Paren, span = {1, 46, 47}, origin = 22},
			{kind = .Dollar, span = {1, 47, 48}, origin = 23},
			{kind = .Identifier, span = {1, 48, 49}, origin = 24},
			{kind = .Close_Paren, span = {1, 49, 50}, origin = 25},
			{kind = .EOF, span = {1, 50, 50}, origin = 26},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 50}, tokens = {0, 27}},
			{kind = .Value_Declaration, parent = 1, span = {1, 0, 30}, tokens = {0, 14}},
			{kind = .Name, parent = 2, span = {1, 0, 3}, tokens = {0, 1}},
			{kind = .Value_Region, parent = 2, span = {1, 5, 30}, tokens = {3, 14}},
			{kind = .Expression_List, parent = 4, span = {1, 5, 30}, tokens = {3, 14}},
			{kind = .Struct_Type, parent = 5, span = {1, 5, 30}, tokens = {3, 14}},
			{kind = .Operator, parent = 6, span = {1, 5, 11}, tokens = {3, 4}},
			{kind = .Parameter_List, parent = 6, span = {1, 11, 21}, tokens = {4, 9}},
			{kind = .Parameter_Declaration, parent = 8, span = {1, 12, 20}, tokens = {5, 8}},
			{kind = .Name_List, parent = 9, span = {1, 12, 13}, tokens = {5, 6}},
			{kind = .Name, parent = 10, span = {1, 12, 13}, tokens = {5, 6}},
			{kind = .Operator, parent = 9, span = {1, 13, 14}, tokens = {6, 7}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 14, 20}, tokens = {7, 8}},
			{kind = .Field_List, parent = 6, span = {1, 21, 30}, tokens = {9, 14}},
			{kind = .Field_Declaration, parent = 14, span = {1, 22, 29}, tokens = {10, 13}},
			{kind = .Name_List, parent = 15, span = {1, 22, 27}, tokens = {10, 11}},
			{kind = .Name, parent = 16, span = {1, 22, 27}, tokens = {10, 11}},
			{kind = .Operator, parent = 15, span = {1, 27, 28}, tokens = {11, 12}},
			{kind = .Identifier_Expression, parent = 15, span = {1, 28, 29}, tokens = {12, 13}},
			{kind = .Call_Expression, parent = 1, span = {1, 31, 39}, tokens = {14, 18}},
			{kind = .Identifier_Expression, parent = 20, span = {1, 31, 34}, tokens = {14, 15}},
			{kind = .Argument_List, parent = 20, span = {1, 34, 39}, tokens = {15, 18}},
			{kind = .Identifier_Expression, parent = 22, span = {1, 35, 38}, tokens = {16, 17}},
			{kind = .Polymorphic_Type, parent = 1, span = {1, 40, 50}, tokens = {18, 26}},
			{kind = .Operator, parent = 24, span = {1, 40, 41}, tokens = {18, 19}},
			{kind = .Name, parent = 24, span = {1, 41, 42}, tokens = {19, 20}},
			{kind = .Operator, parent = 24, span = {1, 42, 43}, tokens = {20, 21}},
			{kind = .Call_Expression, parent = 24, span = {1, 43, 50}, tokens = {21, 26}},
			{kind = .Identifier_Expression, parent = 28, span = {1, 43, 46}, tokens = {21, 22}},
			{kind = .Argument_List, parent = 28, span = {1, 46, 50}, tokens = {22, 26}},
			{kind = .Polymorphic_Type, parent = 30, span = {1, 47, 49}, tokens = {23, 25}},
			{kind = .Operator, parent = 31, span = {1, 47, 48}, tokens = {23, 24}},
			{kind = .Name, parent = 31, span = {1, 48, 49}, tokens = {24, 25}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {source.destroy_snapshot(&snapshot); return}
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		file, _ := artifact_scope(artifact, pkg, .File)
		owner, _ := artifact_symbol(artifact, "Box", pkg, .Constant, 0, false, {1, 0, 3})
		if !valid_field {
			incomplete, _ := artifact_reserve_named(artifact)
			_, _ = artifact_symbol(artifact, "X", pkg, .Type_Name, incomplete, false, {})
		}
		declaration := Collected_Declaration{owner, 1, 2, 0}
		testing.expect_value(t, retained_register_declaration(checker, file, declaration), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 20, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, declaration_files = files[:],
		}
		report: Uncovered_Report
		declaration_data := (^Retained_Checker_Data)(checker)
		declaration_data.declarations[0].state = .Resolving
		_, active_error := check_retained_expression(input, &report)
		testing.expect_value(t, active_error, Error.Uncovered_Construct)
		testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 0)
		declaration_data.declarations[0].state = .Unresolved
		value, error := check_retained_expression(input, &report)
		if valid_field {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, value.mode, Addressing_Mode.Type)
				arena: mem.Dynamic_Arena
				mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
				scratch := mem.dynamic_arena_allocator(&arena)
				name, name_ok := render_member_type(artifact, value.type, target.windows_amd64(), scratch)
				testing.expect(t, name_ok)
				testing.expect_value(t, name, "Box($T=int)")
				deref, deref_ok := render_deref_type(artifact, value.type, target.windows_amd64(), scratch)
				testing.expect(t, deref_ok)
				testing.expect_value(t, deref, name)
				mem.dynamic_arena_destroy(&arena)
				repeated, repeat_error := retained_resolve_type(input, &report)
				testing.expect_value(t, repeat_error, Error.None)
				testing.expect_value(t, repeated, value.type)
				data := (^Artifact_Data)(artifact)
				info := data.types[int(value.type) - 1]
				testing.expect_value(t, info.kind, Type_Kind.Distinct)
				base := data.types[int(info.elem_a) - 1]
				member, member_error := lookup_name(artifact, base.members, "value")
				testing.expect_value(t, member_error, Error.None)
				int_symbol, _ := lookup_name(artifact, file, "int")
				integer, _ := symbol_type(artifact, int_symbol)
				member_type, _ := symbol_type(artifact, member)
				equal, equal_error := types_equal(artifact, member_type, integer)
				testing.expect_value(t, equal_error, Error.None)
				testing.expect(t, equal)
				pattern_text := make([dynamic]u8, 0, 32, context.allocator)
				pattern_error := retained_generic_pattern_render(input, 24, &pattern_text, &report, 0)
				testing.expect_value(t, pattern_error, Error.None)
				testing.expect_value(t, string(pattern_text[:]), "$T/Box($E)")
				delete(pattern_text)
				wrapped, _ := artifact_distinct(artifact, value.type)
				other_record, _ := artifact_distinct(artifact, info.elem_a)
				other_element, _ := retained_typed_basic(artifact, .F32)
				inferred: [2]Retained_Polymorphic_Syntax_Binding
				inferred_count := 0
				matched, deduction_error := retained_deduce_polymorphic_syntax(input, 24, wrapped, inferred[:], &inferred_count, &report)
				testing.expect_value(t, deduction_error, Error.None)
				testing.expect(t, matched)
				if testing.expect_value(t, inferred_count, 2) {
					testing.expect_value(t, inferred[0].name, "E")
					testing.expect_value(t, inferred[0].type, integer)
					testing.expect_value(t, inferred[1].name, "T")
					testing.expect_value(t, inferred[1].type, wrapped)
				}
				matched, deduction_error = retained_deduce_polymorphic_syntax(input, 24, other_record, inferred[:], &inferred_count, &report)
				testing.expect_value(t, deduction_error, Error.None)
				testing.expect(t, !matched)
				testing.expect_value(t, inferred_count, 2)
				inferred = {}
				inferred_count = 0
				matched, deduction_error = retained_deduce_polymorphic_syntax(input, 28, wrapped, inferred[:], &inferred_count, &report)
				testing.expect_value(t, deduction_error, Error.None)
				testing.expect(t, matched)
				if testing.expect_value(t, inferred_count, 1) {
					testing.expect_value(t, inferred[0].name, "E")
					testing.expect_value(t, inferred[0].type, integer)
				}
				exact_three, _ := retained_store_exact(declaration_data, 0, exact_test_int("3"))
				value_argument := Retained_Operand{mode = .Constant, type = integer, exact = exact_three}
				value_instance, _, value_error := retained_generic_instance_reserve(checker, owner, []Retained_Operand{value_argument}, context.allocator)
				testing.expect_value(t, value_error, Error.None)
				testing.expect_value(t, retained_generic_instance_complete(artifact, value_instance, info.elem_a), Error.None)
				value_wrapped, _ := artifact_distinct(artifact, value_instance)
				inferred = {}
				inferred_count = 0
				matched, deduction_error = retained_deduce_polymorphic_syntax(input, 24, value_wrapped, inferred[:], &inferred_count, &report)
				testing.expect_value(t, deduction_error, Error.None)
				testing.expect(t, matched)
				if testing.expect_value(t, inferred_count, 2) {
					testing.expect_value(t, inferred[0].name, "E")
					testing.expect_value(t, inferred[0].kind, Retained_Polymorphic_Syntax_Kind.Value)
					testing.expect_value(t, inferred[0].value.type, integer)
					equal_value, compare_error := exact_compare(.Equal, declaration_data.values[int(inferred[0].value.exact) - 1].value, exact_test_int("3"), context.allocator)
					testing.expect_value(t, compare_error, Error.None)
					testing.expect(t, equal_value)
					testing.expect_value(t, inferred[1].type, value_wrapped)
					value_scope, _ := artifact_scope(artifact, file, .Block)
					testing.expect_value(t, retained_generic_bind(checker, value_scope, "E", inferred[0].value, {1, 48, 49}), Error.None)
					body_input := input
					bindings := [?]Retained_Polymorphic_Binding{{"E", inferred[0].value}}
					body_input.scope, body_input.node, body_input.polymorphic_bindings = value_scope, 31, bindings[:]
					body_value, body_error := check_retained_expression(body_input, &report)
					testing.expect_value(t, body_error, Error.None)
					testing.expect_value(t, body_value.mode, Addressing_Mode.Constant)
					testing.expect_value(t, body_value.exact, inferred[0].value.exact)
				}
				bool_type, _ := retained_typed_basic(artifact, .Bool)
				float_type, _ := retained_typed_basic(artifact, .F32)
				string_type, _ := retained_typed_basic(artifact, .String)
				for item in ([?]struct {type: Type_ID, value: Exact_Value}{
					{bool_type, exact_bool(true)},
					{float_type, {kind = .Float, components = {{kind = .Float, float = 1.5}, {}, {}, {}}}},
					{string_type, exact_string("ok")},
				}) {
					exact_id, _ := retained_store_exact(declaration_data, 0, item.value)
					argument := Retained_Operand{mode = .Constant, type = item.type, exact = exact_id}
					instance, _, instance_error := retained_generic_instance_reserve(checker, owner, []Retained_Operand{argument}, context.allocator)
					testing.expect_value(t, instance_error, Error.None)
					testing.expect_value(t, retained_generic_instance_complete(artifact, instance, info.elem_a), Error.None)
					inferred = {}
					inferred_count = 0
					matched, deduction_error = retained_deduce_polymorphic_syntax(input, 28, instance, inferred[:], &inferred_count, &report)
					testing.expect_value(t, deduction_error, Error.None)
					testing.expect(t, matched)
					if testing.expect_value(t, inferred_count, 1) {
						testing.expect_value(t, inferred[0].kind, Retained_Polymorphic_Syntax_Kind.Value)
						testing.expect_value(t, inferred[0].value.type, item.type)
						same_value, same_error := exact_compare(.Equal, declaration_data.values[int(inferred[0].value.exact) - 1].value, item.value, context.allocator)
						testing.expect_value(t, same_error, Error.None)
						testing.expect(t, same_value)
						matched, deduction_error = retained_deduce_polymorphic_syntax(input, 23, integer, inferred[:], &inferred_count, &report)
						testing.expect_value(t, deduction_error, Error.None)
						testing.expect(t, matched)
					}
				}
				for example, index in ([3]struct {actual, element: Type_ID}{
					{wrapped, integer}, {wrapped, other_element}, {other_record, integer},
				}) {
					bindings_scope, _ := artifact_scope(artifact, file, .Block)
					t_value := Retained_Operand{mode = .Type, type = example.actual}
					e_value := Retained_Operand{mode = .Type, type = example.element}
					testing.expect_value(t, retained_generic_bind(checker, bindings_scope, "T", t_value, {1, 41, 42}), Error.None)
					testing.expect_value(t, retained_generic_bind(checker, bindings_scope, "E", e_value, {1, 48, 49}), Error.None)
					bindings := [?]Retained_Polymorphic_Binding{{"T", t_value}, {"E", e_value}}
					specialized := input
					specialized.scope, specialized.node, specialized.polymorphic_bindings = bindings_scope, 24, bindings[:]
					specialized_type, specialized_error := retained_resolve_type(specialized, &report)
					if index == 0 {
						testing.expect_value(t, specialized_error, Error.None)
						testing.expect_value(t, specialized_type, wrapped)
					} else {
						testing.expect_value(t, specialized_error, Error.Uncovered_Construct)
					}
				}
				local, _ := artifact_scope(artifact, file, .Block)
				distinct_type, _ := artifact_distinct(artifact, integer)
				_, _ = artifact_symbol(artifact, "int", local, .Type_Name, distinct_type, false, {})
				input.scope = local
				other, other_error := retained_resolve_type(input, &report)
				testing.expect_value(t, other_error, Error.None)
				testing.expect(t, other != value.type)
				incomplete, _ := artifact_reserve_named(artifact)
				alias, _ := artifact_alias(artifact, incomplete)
				inner, _ := artifact_scope(artifact, local, .Block)
				_, _ = artifact_symbol(artifact, "int", inner, .Type_Name, alias, false, {})
				input.scope = inner
				before := len(data.generic_instances)
				_, incomplete_error := retained_resolve_type(input, &report)
				testing.expect_value(t, incomplete_error, Error.Uncovered_Construct)
				testing.expect_value(t, len(data.generic_instances), before)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			instances := (^Artifact_Data)(artifact).generic_instances
			if testing.expect_value(t, len(instances), 1) {
				testing.expect_value(t, instances[0].state, Retained_Generic_Instance_State.Incomplete)
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
