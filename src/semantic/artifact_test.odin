package semantic

import "core:mem"
import "core:testing"

@(test)
create_destroy_round_trip :: proc(t: ^testing.T) {
	artifact, create_error := create_artifact(context.allocator)
	testing.expect_value(t, create_error, Error.None)
	testing.expect(t, artifact != nil, "artifact handle must be nonzero")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	destroy_artifact(&artifact)
	testing.expect(t, artifact == nil, "destroy must nil the handle")
	destroy_artifact(&artifact)
}

@(test)
invalid_allocator_rejected :: proc(t: ^testing.T) {
	artifact, create_error := create_artifact(mem.Allocator{})
	testing.expect_value(t, create_error, Error.Invalid_Allocator)
	testing.expect(t, artifact == nil, "failed create must return a nil handle")
}

@(test)
scope_tree_builds_with_ordered_parents :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, root_error := artifact_scope(artifact, 0, .Package)
	testing.expect_value(t, root_error, Error.None)
	testing.expect_value(t, root, Scope_ID(1))
	child, child_error := artifact_scope(artifact, root, .Procedure)
	testing.expect_value(t, child_error, Error.None)
	leaf, leaf_error := artifact_scope(artifact, child, .Block)
	testing.expect_value(t, leaf_error, Error.None)
	info, info_error := scope_info(artifact, leaf)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.parent, child)
	testing.expect_value(t, info.kind, Scope_Kind.Block)
	_, zero_error := scope_info(artifact, 0)
	testing.expect_value(t, zero_error, Error.Invalid_Scope)
	_, missing_error := scope_info(artifact, 99)
	testing.expect_value(t, missing_error, Error.Invalid_Scope)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
scope_parent_walks_the_chain :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	child, _ := artifact_scope(artifact, root, .Procedure)
	leaf, _ := artifact_scope(artifact, child, .Block)
	parent, parent_error := scope_parent(artifact, leaf)
	testing.expect_value(t, parent_error, Error.None)
	testing.expect_value(t, parent, child)
	grandparent, grandparent_error := scope_parent(artifact, child)
	testing.expect_value(t, grandparent_error, Error.None)
	testing.expect_value(t, grandparent, root)
	noroot, noroot_error := scope_parent(artifact, root)
	testing.expect_value(t, noroot_error, Error.None)
	testing.expect_value(t, noroot, Scope_ID(0))
	_, zero_error := scope_parent(artifact, 0)
	testing.expect_value(t, zero_error, Error.Invalid_Scope)
	_, missing_error := scope_parent(artifact, 99)
	testing.expect_value(t, missing_error, Error.Invalid_Scope)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
scope_rejects_bad_parent_and_kind :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	_, parent_error := artifact_scope(artifact, 99, .Package)
	testing.expect_value(t, parent_error, Error.Invalid_Scope)
	_, kind_error := artifact_scope(artifact, 0, .Invalid)
	testing.expect_value(t, kind_error, Error.Invalid_Kind)
}

@(test)
tables_round_trip_values :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	boolean, _ := artifact_type(artifact, .Boolean)
	integer, _ := artifact_integer(artifact, true, 0)
	testing.expect_value(t, boolean, Type_ID(1))
	symbol, symbol_error := artifact_symbol(artifact, "answer", root, .Variable, integer, true, {})
	testing.expect_value(t, symbol_error, Error.None)
	info, _ := symbol_info(artifact, symbol)
	testing.expect_value(t, info.scope, root)
	testing.expect_value(t, info.kind, Symbol_Kind.Variable)
	testing.expect_value(t, info.type, integer)
	testing.expect_value(t, info.private, true)
	name, name_error := symbol_name(artifact, symbol)
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, name, "answer")
	type_info_value, _ := type_info(artifact, boolean)
	testing.expect_value(t, type_info_value.kind, Type_Kind.Boolean)
	constant, _ := artifact_constant_integer(artifact, integer, "42")
	constant_info_value, _ := constant_info(artifact, constant)
	stored_text, stored_error := constant_text(artifact, constant)
	testing.expect_value(t, stored_error, Error.None)
	testing.expect_value(t, stored_text, "42")
	testing.expect_value(t, constant_info_value.kind, Constant_Kind.Integer)
	checked, _ := artifact_checked(artifact, Expression{integer, {}}, .Checked)
	checked_info_value, _ := checked_info(artifact, checked)
	testing.expect_value(t, checked_info_value.expression.type, integer)
	testing.expect_value(t, checked_info_value.status, Check_Status.Checked)
	_, bad_symbol := symbol_info(artifact, 99)
	testing.expect_value(t, bad_symbol, Error.Invalid_Symbol)
	_, bad_type := type_info(artifact, 0)
	testing.expect_value(t, bad_type, Error.Invalid_Type)
	_, bad_constant := constant_info(artifact, 7)
	testing.expect_value(t, bad_constant, Error.Invalid_Constant)
	_, bad_checked := checked_info(artifact, 7)
	testing.expect_value(t, bad_checked, Error.Invalid_Checked)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
appends_reject_dangling_references :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	_, scope_error := artifact_symbol(artifact, "x", 99, .Variable, integer, false, {})
	testing.expect_value(t, scope_error, Error.Invalid_Scope)
	_, type_error := artifact_symbol(artifact, "x", root, .Variable, 99, false, {})
	testing.expect_value(t, type_error, Error.Invalid_Type)
	_, symbol_kind_error := artifact_symbol(artifact, "x", root, .Invalid, integer, false, {})
	testing.expect_value(t, symbol_kind_error, Error.Invalid_Kind)
	_, type_kind_error := artifact_type(artifact, .Invalid)
	testing.expect_value(t, type_kind_error, Error.Invalid_Kind)
	_, constant_error := artifact_constant_integer(artifact, 99, "0")
	testing.expect_value(t, constant_error, Error.Invalid_Type)
	_, checked_error := artifact_checked(artifact, Expression{99, {}}, .Checked)
	testing.expect_value(t, checked_error, Error.Invalid_Type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
published_artifact_seals :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	_, scope_error := artifact_scope(artifact, 0, .Package)
	testing.expect_value(t, scope_error, Error.Published)
	_, type_error := artifact_type(artifact, .Boolean)
	testing.expect_value(t, type_error, Error.Published)
}

@(test)
publish_catches_corruption :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	_, _ = artifact_symbol(artifact, "x", root, .Variable, integer, false, {})
	data := (^Artifact_Data)(artifact)
	data.symbols[0].scope = 99
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.symbols[0].scope = root
	data.symbols[0].kind = .Invalid
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	data.symbols[0].kind = .Variable
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
nil_artifact_fails_closed :: proc(t: ^testing.T) {
	empty: Artifact
	testing.expect_value(t, publish_artifact(empty), Error.Invalid_Artifact)
	_, scope_error := artifact_scope(empty, 0, .Package)
	testing.expect_value(t, scope_error, Error.Invalid_Artifact)
	_, symbol_error := artifact_symbol(empty, "x", 0, .Variable, 0, false, {})
	testing.expect_value(t, symbol_error, Error.Invalid_Artifact)
	_, type_error := artifact_type(empty, .Boolean)
	testing.expect_value(t, type_error, Error.Invalid_Artifact)
	_, constant_error := artifact_constant_integer(empty, 0, "0")
	testing.expect_value(t, constant_error, Error.Invalid_Artifact)
	_, checked_error := artifact_checked(empty, Expression{}, .Checked)
	testing.expect_value(t, checked_error, Error.Invalid_Artifact)
	_, query_error := scope_info(empty, 1)
	testing.expect_value(t, query_error, Error.Invalid_Artifact)
	_, name_error := symbol_name(empty, 1)
	testing.expect_value(t, name_error, Error.Invalid_Artifact)
}

@(test)
pool_growth_keeps_names_stable :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	buffer: [8]u8
	buffer[0], buffer[1], buffer[2], buffer[3] = 's', 'y', 'm', '_'
	for i in 0..<300 {
		value := i
		for d in 4..<8 {
			buffer[d] = '0'
		}
		for d := 7; d >= 4; d -= 1 {
			buffer[d] = u8(value % 10) + '0'
			value /= 10
			if d == 4 {
				break
			}
		}
		_, append_error := artifact_symbol(artifact, string(buffer[:]), root, .Variable, integer, false, {})
		testing.expect_value(t, append_error, Error.None)
	}
	first, _ := symbol_name(artifact, 1)
	testing.expect_value(t, first, "sym_0000")
	last, _ := symbol_name(artifact, 300)
	testing.expect_value(t, last, "sym_0299")
	middle, _ := symbol_name(artifact, 150)
	testing.expect_value(t, middle, "sym_0149")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
symbol_type_and_kind_answer_recorded_values :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 32)
	made, make_error := artifact_symbol(artifact, "x", root, .Variable, integer, false, {1, 10, 14})
	testing.expect_value(t, make_error, Error.None)
	found_type, type_error := symbol_type(artifact, made)
	testing.expect_value(t, type_error, Error.None)
	testing.expect_value(t, found_type, integer)
	found_kind, kind_error := symbol_kind(artifact, made)
	testing.expect_value(t, kind_error, Error.None)
	testing.expect_value(t, found_kind, Symbol_Kind.Variable)
	found_span, span_error := symbol_span(artifact, made)
	testing.expect_value(t, span_error, Error.None)
	testing.expect_value(t, found_span.start, u64(10))
	testing.expect_value(t, found_span.end, u64(14))
	_, invalid_span_error := symbol_span(artifact, 0)
	testing.expect_value(t, invalid_span_error, Error.Invalid_Symbol)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, made, integer), Error.None)
	after, _ := symbol_type(artifact, made)
	testing.expect_value(t, after, integer)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, 999, integer), Error.Invalid_Symbol)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, made, 0), Error.Invalid_Type)
	_, bad_type_error := symbol_type(artifact, 999)
	testing.expect_value(t, bad_type_error, Error.Invalid_Symbol)
	_, bad_kind_error := symbol_kind(artifact, 0)
	testing.expect_value(t, bad_kind_error, Error.Invalid_Symbol)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	_, published_span_error := symbol_span(artifact, made)
	testing.expect_value(t, published_span_error, Error.None)
}

@(test)
symbol_kind_reassigns_recorded_kind :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	made, make_error := artifact_symbol(artifact, "x", root, .Constant, 0, false, {})
	testing.expect_value(t, make_error, Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, made, .Type_Name), Error.None)
	promoted, kind_error := symbol_kind(artifact, made)
	testing.expect_value(t, kind_error, Error.None)
	testing.expect_value(t, promoted, Symbol_Kind.Type_Name)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, 999, .Type_Name), Error.Invalid_Symbol)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, made, .Invalid), Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
symbol_alias_marks_transparent_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	made, make_error := artifact_symbol(artifact, "A", root, .Type_Name, 0, false, {})
	testing.expect_value(t, make_error, Error.None)
	plain, plain_error := symbol_alias(artifact, made)
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain, false)
	testing.expect_value(t, artifact_mark_symbol_alias(artifact, made), Error.None)
	marked, marked_error := symbol_alias(artifact, made)
	testing.expect_value(t, marked_error, Error.None)
	testing.expect_value(t, marked, true)
	testing.expect_value(t, artifact_mark_symbol_alias(artifact, 999), Error.Invalid_Symbol)
	_, bad_error := symbol_alias(artifact, 0)
	testing.expect_value(t, bad_error, Error.Invalid_Symbol)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
