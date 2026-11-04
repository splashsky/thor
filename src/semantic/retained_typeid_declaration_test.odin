package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_typeid_package and m3_typeid_package_wrapped.
@(test)
retained_typeid_package_declaration_provenance :: proc(t: ^testing.T) {
	for example in ([?]struct {package_name, text: string, value: u64}{
		{"main", "package main\nE", 14079016571532950362},
		{"child", "package child\nE", 9897791384193187344},
	}) {
		text := example.text
		name_start := u64(len("package "))
		name_end := name_start + u64(len(example.package_name))
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Package, span = {1, 0, 7}, origin = 0},
			{kind = .Identifier, span = {1, name_start, name_end}, origin = 1},
			{kind = .Identifier, span = {1, name_end + 1, name_end + 2}, origin = 2},
			{kind = .EOF, span = {1, name_end + 2, name_end + 2}, origin = 3},
		}

		// Reference: m3_typeid_package_wrapped.
		@(test)
		retained_wrapped_named_enum_preserves_typeid_provenance :: proc(t: ^testing.T) {
			text := "package main\nE::(enum{A});E"
			snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
			if !testing.expect_value(t, source_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Kw_Package, span = {1, 0, 7}},
				{kind = .Identifier, span = {1, 8, 12}},
				{kind = .Identifier, span = {1, 13, 14}},
				{kind = .Colon, span = {1, 14, 15}}, {kind = .Colon, span = {1, 15, 16}},
				{kind = .Open_Paren, span = {1, 16, 17}}, {kind = .Kw_Enum, span = {1, 17, 21}},
				{kind = .Open_Brace, span = {1, 21, 22}}, {kind = .Identifier, span = {1, 22, 23}},
				{kind = .Close_Brace, span = {1, 23, 24}}, {kind = .Close_Paren, span = {1, 24, 25}},
				{kind = .Semicolon, span = {1, 25, 26}}, {kind = .Identifier, span = {1, 26, 27}},
				{kind = .EOF, span = {1, 27, 27}},
			}

			// Reference: m3_typeid_canonical and m3_typeid_canonical_wrapped.
			@(test)
			retained_generic_record_typeid_uses_checked_arguments :: proc(t: ^testing.T) {
				text := "package main\nBox"
				snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
				if !testing.expect_value(t, source_error, source.Error.None) {return}
				defer source.destroy_snapshot(&snapshot)
				tokens := [?]syntax.Token{
					{kind = .Kw_Package, span = {1, 0, 7}},
					{kind = .Identifier, span = {1, 8, 12}},
					{kind = .Identifier, span = {1, 13, 16}},
					{kind = .EOF, span = {1, 16, 16}},
				}
				nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 16}, tokens = {0, 4}},
					{kind = .Package_Clause, parent = 1, span = {1, 0, 12}, tokens = {0, 2}},
					{kind = .Name, parent = 2, span = {1, 8, 12}, tokens = {1, 2}},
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
				pkg, _ := artifact_scope(artifact, 0, .Package)
				file, _ := artifact_scope(artifact, pkg, .File)
				owner, _ := artifact_symbol(artifact, "Box", pkg, .Constant, 0, false, {1, 13, 16})
				integer, _ := retained_typed_basic(artifact, .Int)
				four, _ := retained_store_exact((^Retained_Checker_Data)(checker), 0, exact_test_int("4"))
				args := [?]Retained_Operand{{mode = .Type, type = integer}, {mode = .Constant, type = integer, exact = four}}
				instance, _, reserve_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
				if !testing.expect_value(t, reserve_error, Error.None) {return}
				fields, _ := artifact_scope(artifact, 0, .Block)
				base, _ := retained_struct_type(artifact, fields)
				testing.expect_value(t, retained_generic_instance_complete(artifact, instance, base), Error.None)
				params := make([dynamic]Retained_Generic_Record_Parameter, 0, 2, context.allocator)
				defer delete(params)
				append(&params, Retained_Generic_Record_Parameter{"T", {}, 0})
				append(&params, Retained_Generic_Record_Parameter{"N", {}, integer})
				input := Retained_Check_Input{checker = checker, tree = tree, scope = file, snapshot = snapshot, scratch = context.allocator}
				record := Retained_Generic_Record{input = input, owner = owner, parameters = params}
				found, bind_error := retained_typeid_bind_generic_record(record, instance, args[:])
				testing.expect_value(t, bind_error, Error.None)
				testing.expect(t, found)
				value, value_error := retained_typeid_value(artifact, instance, false, context.allocator)
				testing.expect_value(t, value_error, Error.None)
				testing.expect_value(t, value, u64(6239123549150905343))
				incomplete, _ := artifact_reserve_named(artifact)
				args[0].type = incomplete
				other, _ := artifact_distinct(artifact, integer)
				found, bind_error = retained_typeid_bind_generic_record(record, other, args[:])
				testing.expect_value(t, bind_error, Error.None)
				testing.expect(t, !found)
				_, value_error = retained_typeid_value(artifact, other, false, context.allocator)
				testing.expect_value(t, value_error, Error.Uncovered_Construct)
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 27}, tokens = {0, 14}},
				{kind = .Package_Clause, parent = 1, span = {1, 0, 12}, tokens = {0, 2}},
				{kind = .Name, parent = 2, span = {1, 8, 12}, tokens = {1, 2}},
				{kind = .Value_Declaration, parent = 1, span = {1, 13, 25}, tokens = {2, 11}},
				{kind = .Name, parent = 4, span = {1, 13, 14}, tokens = {2, 3}},
				{kind = .Value_Region, parent = 4, span = {1, 16, 25}, tokens = {5, 11}},
				{kind = .Expression_List, parent = 6, span = {1, 16, 25}, tokens = {5, 11}},
				{kind = .Parenthesized_Expression, parent = 7, span = {1, 16, 25}, tokens = {5, 11}},
				{kind = .Enum_Type, parent = 8, span = {1, 17, 24}, tokens = {6, 10}},
				{kind = .Operator, parent = 9, span = {1, 17, 21}, tokens = {6, 7}},
				{kind = .Field_List, parent = 9, span = {1, 21, 24}, tokens = {7, 10}},
				{kind = .Enum_Field, parent = 11, span = {1, 22, 23}, tokens = {8, 9}},
				{kind = .Identifier_Expression, parent = 12, span = {1, 22, 23}, tokens = {8, 9}},
				{kind = .Identifier_Expression, parent = 1, span = {1, 26, 27}, tokens = {12, 13}},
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
			universe, _ := artifact_scope(artifact, 0, .Universe)
			pkg, _ := artifact_scope(artifact, universe, .Package)
			file, _ := artifact_scope(artifact, pkg, .File)
			description := target.windows_amd64()
			testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
			symbol, _ := artifact_symbol(artifact, "E", pkg, .Constant, 0, false, {1, 13, 14})
			testing.expect_value(t, retained_register_entity_declaration(checker, file, {symbol, 1, 4, 0}), Error.None)
			files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 14, snapshot = snapshot,
				description = description, scratch = context.allocator, declaration_files = files[:],
			}
			report: Uncovered_Report
			operand, error := retained_resolve_declaration(input, symbol, &report)
			if !testing.expect_value(t, error, Error.None) {return}
			testing.expect_value(t, operand.mode, Addressing_Mode.Type)
			value, value_error := retained_typeid_value(artifact, operand.type, false, context.allocator)
			testing.expect_value(t, value_error, Error.None)
			testing.expect_value(t, value, u64(14079016571532950362))
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, name_end + 2}, tokens = {0, 4}},
			{kind = .Package_Clause, parent = 1, span = {1, 0, name_end}, tokens = {0, 2}},
			{kind = .Name, parent = 2, span = {1, name_start, name_end}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		package_scope, _ := artifact_scope(artifact, 0, .Package)
		file_scope, _ := artifact_scope(artifact, package_scope, .File)
		symbol, _ := artifact_symbol(artifact, "E", package_scope, .Constant, 0, false, {1, name_end + 1, name_end + 2})
		integer, _ := retained_typed_basic(artifact, .Int)
		named, _ := artifact_distinct(artifact, integer)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		input := Retained_Check_Input{checker = checker, tree = tree, scope = file_scope, snapshot = snapshot, scratch = context.allocator}
		found, bind_error := retained_typeid_bind_package_declaration(input, named, symbol)
		testing.expect_value(t, bind_error, Error.None)
		testing.expect(t, found)
		value, value_error := retained_typeid_value(artifact, named, false, context.allocator)
		testing.expect_value(t, value_error, Error.None)
		testing.expect_value(t, value, example.value)
		private, _ := artifact_symbol(artifact, "E", file_scope, .Constant, 0, true, {1, name_end + 1, name_end + 2})
		unknown, _ := artifact_distinct(artifact, integer)
		found, bind_error = retained_typeid_bind_package_declaration(input, unknown, private)
		testing.expect_value(t, bind_error, Error.None)
		testing.expect(t, !found)
		_, value_error = retained_typeid_value(artifact, unknown, false, context.allocator)
		testing.expect_value(t, value_error, Error.Uncovered_Construct)
	}
}
