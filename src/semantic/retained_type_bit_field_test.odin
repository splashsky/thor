package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_bit_field_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	output[0] = 3 if token.origin == 7 else 5
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

// Reference: m3_retained_bit_field_backing_invalid and its wrapped case.
@(test)
retained_bit_field_invalid_backing_stops_field_checks :: proc(t: ^testing.T) {
	text := "bit_field bool {x: string | 0}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Bit_Field, span = {1, 0, 9}, origin = 0},
		{kind = .Identifier, span = {1, 10, 14}, origin = 1},
		{kind = .Open_Brace, span = {1, 15, 16}, origin = 2},
		{kind = .Identifier, span = {1, 16, 17}, origin = 3},
		{kind = .Colon, span = {1, 17, 18}, origin = 4},
		{kind = .Identifier, span = {1, 19, 25}, origin = 5},
		{kind = .Or, span = {1, 26, 27}, origin = 6},
		{kind = .Integer, span = {1, 28, 29}, origin = 7},
		{kind = .Close_Brace, span = {1, 29, 30}, origin = 8},
		{kind = .EOF, span = {1, 30, 30}, origin = 9},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 30}, tokens = {0, 10}},
		{kind = .Bit_Field_Type, parent = 1, span = {1, 0, 30}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 9}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 10, 14}, tokens = {1, 2}},
		{kind = .Field_List, parent = 2, span = {1, 15, 30}, tokens = {2, 9}},
		{kind = .Bit_Field_Declaration, parent = 5, span = {1, 16, 29}, tokens = {3, 8}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Bit_Field)
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 10, 14})
		testing.expect_value(t, messages[0].message, "Backing type for a bit_field must be an integer or an array of an integer")
	}
}

@(test)
retained_bit_field_identity_extent_and_members :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	fields := [?]Retained_Bit_Field{{"a", u8_type, 3, {}}, {"_", u8_type, 2, {}}, {"b", boolean, 1, {}}}
	first, error := retained_bit_field_type(artifact, u16_type, fields[:], description)
	if !testing.expect_value(t, error, Error.None) {return}
	second: Type_ID
	second, error = retained_bit_field_type(artifact, u16_type, fields[:], description)
	if !testing.expect_value(t, error, Error.None) {return}
	equal, equal_error := types_equal(artifact, first, second)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	fields[1].bits = 3
	different: Type_ID
	different, error = retained_bit_field_type(artifact, u16_type, fields[:], description)
	if !testing.expect_value(t, error, Error.None) {return}
	equal, equal_error = types_equal(artifact, first, different)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	named, _ := artifact_distinct(artifact, first)
	other_named, _ := artifact_distinct(artifact, first)
	equal, equal_error = types_equal(artifact, named, other_named)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	size, alignment, extent_error := type_extent(artifact, named, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(2))
	testing.expect_value(t, alignment, u64(2))
	info, _ := type_info(artifact, first)
	member, member_error := lookup_name(artifact, info.members, "b")
	testing.expect_value(t, member_error, Error.None)
	offset, bits, field_error := retained_bit_field_member(artifact, named, member)
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, offset, u64(5))
	testing.expect_value(t, bits, u8(1))
	copy, copy_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, copy_error, Error.None) {return}
	defer destroy_artifact(&copy)
	offset, bits, field_error = retained_bit_field_member(copy, named, member)
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, offset, u64(5))
	testing.expect_value(t, bits, u8(1))
}

@(test)
retained_bit_field_validation_fails_closed :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	le_type, _ := retained_typed_basic(artifact, .U16le)
	be_type, _ := retained_typed_basic(artifact, .U16be)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	floating, _ := retained_typed_basic(artifact, .F32)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	array, _ := artifact_array(artifact, u16_type, 4)
	tests := [?]struct {
		backing: Type_ID,
		fields: []Retained_Bit_Field,
		error: Error,
	}{
		{boolean, []Retained_Bit_Field{}, .Invalid_Kind},
		{u8_type, []Retained_Bit_Field{{"a", floating, 1, {}}}, .Invalid_Kind},
		{u8_type, []Retained_Bit_Field{{"a", untyped, 1, {}}}, .Invalid_Kind},
		{u8_type, []Retained_Bit_Field{{"a", u8_type, 0, {}}}, .Invalid_Value},
		{u16_type, []Retained_Bit_Field{{"a", u8_type, 9, {}}}, .Invalid_Value},
		{u8_type, []Retained_Bit_Field{{"a", u8_type, 5, {}}, {"b", u8_type, 4, {}}}, .Invalid_Value},
		{u16_type, []Retained_Bit_Field{{"a", u8_type, 2, {}}, {"a", u8_type, 2, {}}}, .Invalid_Value},
		{le_type, []Retained_Bit_Field{{"a", be_type, 2, {}}}, .Invalid_Value},
		{le_type, []Retained_Bit_Field{{"a", u16_type, 2, {}}}, .Invalid_Value},
		{u8_type, []Retained_Bit_Field{{"a", le_type, 2, {}}, {"b", be_type, 2, {}}}, .Invalid_Value},
		{array, []Retained_Bit_Field{{"a", u8_type, 8, {}}, {"b", u16_type, 16, {}}}, .None},
		{u8_type, []Retained_Bit_Field{{"_", u8_type, 1, {}}, {"_", u8_type, 1, {}}}, .None},
	}
	for item in tests {
		_, error := retained_bit_field_type(artifact, item.backing, item.fields, description)
		testing.expect_value(t, error, item.error)
	}
	incompatible := description
	incompatible.layout.basic.integer_16 = {size = 4, align = 4}
	_, error := retained_bit_field_type(artifact, u16_type, nil, incompatible)
	testing.expect_value(t, error, Error.Invalid_Kind)
}

@(test)
retained_bit_field_rejects_legacy_publication :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, false, 8)
	_, type_error := retained_bit_field_type(artifact, integer, []Retained_Bit_Field{{"a", integer, 1, {}}}, target.windows_amd64())
	testing.expect_value(t, type_error, Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
}

@(test)
retained_bit_field_resolves_tree_and_shadows_outer_names :: proc(t: ^testing.T) {
	for shadow in ([2]bool{false, true}) {
		text := "bit_field u8 {a:u8|3,b:u8|a}" if shadow else "bit_field u8 {a:u8|3,b:u8|5}"
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Bit_Field, span = {1, 0, 9}, origin = 0},
			{kind = .Identifier, span = {1, 10, 12}, origin = 1},
			{kind = .Open_Brace, span = {1, 13, 14}, origin = 2},
			{kind = .Identifier, span = {1, 14, 15}, origin = 3},
			{kind = .Colon, span = {1, 15, 16}, origin = 4},
			{kind = .Identifier, span = {1, 16, 18}, origin = 5},
			{kind = .Or, span = {1, 18, 19}, origin = 6},
			{kind = .Integer, span = {1, 19, 20}, origin = 7},
			{kind = .Comma, span = {1, 20, 21}, origin = 8},
			{kind = .Identifier, span = {1, 21, 22}, origin = 9},
			{kind = .Colon, span = {1, 22, 23}, origin = 10},
			{kind = .Identifier, span = {1, 23, 25}, origin = 11},
			{kind = .Or, span = {1, 25, 26}, origin = 12},
			{kind = .Identifier if shadow else .Integer, span = {1, 26, 27}, origin = 13},
			{kind = .Close_Brace, span = {1, 27, 28}, origin = 14},
			{kind = .EOF, span = {1, 28, 28}, origin = 15},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 28}, tokens = {0, 16}},
			{kind = .Bit_Field_Type, parent = 1, span = {1, 0, 28}, tokens = {0, 15}},
			{kind = .Operator, parent = 2, span = {1, 0, 9}, tokens = {0, 1}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 10, 12}, tokens = {1, 2}},
			{kind = .Field_List, parent = 2, span = {1, 13, 28}, tokens = {2, 15}},
			{kind = .Bit_Field_Declaration, parent = 5, span = {1, 14, 20}, tokens = {3, 8}},
			{kind = .Name_List, parent = 6, span = {1, 14, 15}, tokens = {3, 4}},
			{kind = .Name, parent = 7, span = {1, 14, 15}, tokens = {3, 4}},
			{kind = .Operator, parent = 6, span = {1, 15, 16}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 16, 18}, tokens = {5, 6}},
			{kind = .Operator, parent = 6, span = {1, 18, 19}, tokens = {6, 7}},
			{kind = .Bit_Width, parent = 6, span = {1, 19, 20}, tokens = {7, 8}},
			{kind = .Literal_Expression, parent = 12, span = {1, 19, 20}, tokens = {7, 8}},
			{kind = .Bit_Field_Declaration, parent = 5, span = {1, 21, 27}, tokens = {9, 14}},
			{kind = .Name_List, parent = 14, span = {1, 21, 22}, tokens = {9, 10}},
			{kind = .Name, parent = 15, span = {1, 21, 22}, tokens = {9, 10}},
			{kind = .Operator, parent = 14, span = {1, 22, 23}, tokens = {10, 11}},
			{kind = .Identifier_Expression, parent = 14, span = {1, 23, 25}, tokens = {11, 12}},
			{kind = .Operator, parent = 14, span = {1, 25, 26}, tokens = {12, 13}},
			{kind = .Bit_Width, parent = 14, span = {1, 26, 27}, tokens = {13, 14}},
			{kind = .Identifier_Expression if shadow else .Literal_Expression, parent = 20, span = {1, 26, 27}, tokens = {13, 14}},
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
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		untyped, _ := retained_untyped_basic(artifact, .Integer)
		testing.expect_value(t, retained_universe_constant(data, "a", untyped, exact_test_int("1")), Error.None)
		scope, _ := artifact_scope(artifact, universe, .File)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
			number_reader = {decode = retained_bit_field_test_number},
		}
		report: Uncovered_Report
		resolved, error := retained_resolve_type(input, &report)
		if shadow {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], source.Span{1, 26, 27})
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		info, info_error := type_info(artifact, resolved)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.Bit_Field)
		member, member_error := lookup_name(artifact, info.members, "b")
		testing.expect_value(t, member_error, Error.None)
		offset, bits, field_error := retained_bit_field_member(artifact, resolved, member)
		testing.expect_value(t, field_error, Error.None)
		testing.expect_value(t, offset, u64(3))
		testing.expect_value(t, bits, u8(5))
	}
}

@(test)
retained_bit_field_resolves_anonymous_enum_type :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "bit_field u8 {a:enum u8{X,Y}|5}"
		if wrapped {text = "bit_field u8 {a:(enum u8{X,Y})|5}"}
		offset := u64(1) if wrapped else 0
		index := syntax.Token_Index(1) if wrapped else 0
		inner := syntax.Node_ID(10) + syntax.Node_ID(index)
		end := u64(len(text))
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := make([dynamic]syntax.Token, context.allocator)
		defer delete(tokens)
		append(&tokens,
			syntax.Token{kind = .Kw_Bit_Field, span = {1, 0, 9}, origin = 0},
			syntax.Token{kind = .Identifier, span = {1, 10, 12}, origin = 1},
			syntax.Token{kind = .Open_Brace, span = {1, 13, 14}, origin = 2},
			syntax.Token{kind = .Identifier, span = {1, 14, 15}, origin = 3},
			syntax.Token{kind = .Colon, span = {1, 15, 16}, origin = 4},
		)
		if wrapped {append(&tokens, syntax.Token{kind = .Open_Paren, span = {1, 16, 17}, origin = 5})}
		append(&tokens,
			syntax.Token{kind = .Kw_Enum, span = {1, 16 + offset, 20 + offset}, origin = type_of(tokens[0].origin)(5 + index)},
			syntax.Token{kind = .Identifier, span = {1, 21 + offset, 23 + offset}, origin = type_of(tokens[0].origin)(6 + index)},
			syntax.Token{kind = .Open_Brace, span = {1, 23 + offset, 24 + offset}, origin = type_of(tokens[0].origin)(7 + index)},
			syntax.Token{kind = .Identifier, span = {1, 24 + offset, 25 + offset}, origin = type_of(tokens[0].origin)(8 + index)},
			syntax.Token{kind = .Comma, span = {1, 25 + offset, 26 + offset}, origin = type_of(tokens[0].origin)(9 + index)},
			syntax.Token{kind = .Identifier, span = {1, 26 + offset, 27 + offset}, origin = type_of(tokens[0].origin)(10 + index)},
			syntax.Token{kind = .Close_Brace, span = {1, 27 + offset, 28 + offset}, origin = type_of(tokens[0].origin)(11 + index)},
		)
		if wrapped {append(&tokens, syntax.Token{kind = .Close_Paren, span = {1, 29, 30}, origin = 13})}
		append(&tokens,
			syntax.Token{kind = .Or, span = {1, 28 + 2 * offset, 29 + 2 * offset}, origin = type_of(tokens[0].origin)(12 + 2 * index)},
			syntax.Token{kind = .Integer, span = {1, 29 + 2 * offset, 30 + 2 * offset}, origin = type_of(tokens[0].origin)(13 + 2 * index)},
			syntax.Token{kind = .Close_Brace, span = {1, end - 1, end}, origin = type_of(tokens[0].origin)(14 + 2 * index)},
			syntax.Token{kind = .EOF, span = {1, end, end}, origin = type_of(tokens[0].origin)(15 + 2 * index)},
		)
		nodes := make([dynamic]syntax.Node, context.allocator)
		defer delete(nodes)
		append(&nodes,
			syntax.Node{kind = .File, span = {1, 0, end}, tokens = {0, 16 + 2 * index}},
			syntax.Node{kind = .Bit_Field_Type, parent = 1, span = {1, 0, end}, tokens = {0, 15 + 2 * index}},
			syntax.Node{kind = .Operator, parent = 2, span = {1, 0, 9}, tokens = {0, 1}},
			syntax.Node{kind = .Identifier_Expression, parent = 2, span = {1, 10, 12}, tokens = {1, 2}},
			syntax.Node{kind = .Field_List, parent = 2, span = {1, 13, end}, tokens = {2, 15 + 2 * index}},
			syntax.Node{kind = .Bit_Field_Declaration, parent = 5, span = {1, 14, end - 1}, tokens = {3, 14 + 2 * index}},
			syntax.Node{kind = .Name_List, parent = 6, span = {1, 14, 15}, tokens = {3, 4}},
			syntax.Node{kind = .Name, parent = 7, span = {1, 14, 15}, tokens = {3, 4}},
			syntax.Node{kind = .Operator, parent = 6, span = {1, 15, 16}, tokens = {4, 5}},
		)
		if wrapped {
			append(&nodes, syntax.Node{kind = .Parenthesized_Expression, parent = 6, span = {1, 16, 30}, tokens = {5, 14}})
		}
		parent := syntax.Node_ID(10) if wrapped else syntax.Node_ID(6)
		append(&nodes,
			syntax.Node{kind = .Enum_Type, parent = parent, span = {1, 16 + offset, 28 + offset}, tokens = {5 + index, 12 + index}},
			syntax.Node{kind = .Operator, parent = inner, span = {1, 16 + offset, 20 + offset}, tokens = {5 + index, 6 + index}},
			syntax.Node{kind = .Identifier_Expression, parent = inner, span = {1, 21 + offset, 23 + offset}, tokens = {6 + index, 7 + index}},
			syntax.Node{kind = .Field_List, parent = inner, span = {1, 23 + offset, 28 + offset}, tokens = {7 + index, 12 + index}},
			syntax.Node{kind = .Enum_Field, parent = inner + 3, span = {1, 24 + offset, 25 + offset}, tokens = {8 + index, 9 + index}},
			syntax.Node{kind = .Identifier_Expression, parent = inner + 4, span = {1, 24 + offset, 25 + offset}, tokens = {8 + index, 9 + index}},
			syntax.Node{kind = .Enum_Field, parent = inner + 3, span = {1, 26 + offset, 27 + offset}, tokens = {10 + index, 11 + index}},
			syntax.Node{kind = .Identifier_Expression, parent = inner + 6, span = {1, 26 + offset, 27 + offset}, tokens = {10 + index, 11 + index}},
			syntax.Node{kind = .Operator, parent = 6, span = {1, 28 + 2 * offset, 29 + 2 * offset}, tokens = {12 + 2 * index, 13 + 2 * index}},
			syntax.Node{kind = .Bit_Width, parent = 6, span = {1, 29 + 2 * offset, 30 + 2 * offset}, tokens = {13 + 2 * index, 14 + 2 * index}},
			syntax.Node{kind = .Literal_Expression, parent = inner + 9, span = {1, 29 + 2 * offset, 30 + 2 * offset}, tokens = {13 + 2 * index, 14 + 2 * index}},
		)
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
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		scope, _ := artifact_scope(artifact, universe, .File)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
			number_reader = {decode = retained_bit_field_test_number},
		}
		report: Uncovered_Report
		resolved, error := retained_resolve_type(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		info, info_error := type_info(artifact, resolved)
		testing.expect_value(t, info_error, Error.None)
		member, member_error := lookup_name(artifact, info.members, "a")
		testing.expect_value(t, member_error, Error.None)
		field, field_error := symbol_info(artifact, member)
		testing.expect_value(t, field_error, Error.None)
		field_type, type_error := type_info(artifact, field.type)
		testing.expect_value(t, type_error, Error.None)
		testing.expect_value(t, field_type.kind, Type_Kind.Enum)
		_, bits, bits_error := retained_bit_field_member(artifact, resolved, member)
		testing.expect_value(t, bits_error, Error.None)
		testing.expect_value(t, bits, u8(5))
	}
}
