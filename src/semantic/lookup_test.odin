package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(private="package")
lookup_scope :: proc(t: ^testing.T, artifact: Artifact, parent: Scope_ID, kind: Scope_Kind) -> Scope_ID {
	id, error := artifact_scope(artifact, parent, kind)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
lookup_symbol :: proc(t: ^testing.T, artifact: Artifact, name: string, scope: Scope_ID, kind: Symbol_Kind, type: Type_ID, private: bool) -> Symbol_ID {
	id, error := artifact_symbol(artifact, name, scope, kind, type, private, {})
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
lookup_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [512]u8,
}

@(test)
lookup_walks_scopes_with_shadowing :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	inner := lookup_scope(t, artifact, root, .Procedure)
	integer, _ := artifact_integer(artifact, true, 0)
	outer := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	shadow := lookup_symbol(t, artifact, "x", inner, .Variable, integer, false)
	if root == 0 || inner == 0 || outer == 0 || shadow == 0 {
		return
	}
	found, lookup_error := lookup_name(artifact, inner, "x")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, shadow)
	found, _ = lookup_name(artifact, inner, "missing")
	testing.expect_value(t, found, Symbol_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
lookup_is_order_independent_and_blank_safe :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	later := lookup_symbol(t, artifact, "later", root, .Variable, integer, false)
	blank := lookup_symbol(t, artifact, "_", root, .Variable, integer, false)
	if root == 0 || later == 0 || blank == 0 {
		return
	}
	found, lookup_error := lookup_name(artifact, root, "later")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, later)
	missed, miss_error := lookup_name(artifact, root, "_")
	testing.expect_value(t, miss_error, Error.Unresolved)
	testing.expect_value(t, missed, Symbol_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
direct_duplicates_report_sem001 :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	first := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	second := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	blank_a := lookup_symbol(t, artifact, "_", root, .Variable, integer, false)
	blank_b := lookup_symbol(t, artifact, "_", root, .Variable, integer, false)
	if first == 0 || second == 0 || blank_a == 0 || blank_b == 0 {
		return
	}
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect(t, len(c.messages[0].labels) == 1, "redeclaration names its previous declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
direct_duplicates_report_point_primary :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	first, first_error := artifact_symbol(artifact, "x", root, .Variable, integer, false, source.Span{1, 20, 21})
	second, second_error := artifact_symbol(artifact, "x", root, .Variable, integer, false, source.Span{1, 27, 28})
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	if first == 0 || second == 0 {
		return
	}
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].primary.start, u64(27))
	testing.expect_value(t, c.messages[0].primary.end, u64(27))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
direct_duplicate_pairs_use_same_file_source_order :: proc(t: ^testing.T) {
	cases := [?]struct {first, second, primary, previous: source.Span}{
		{{1, 20, 21}, {1, 10, 11}, {1, 20, 20}, {1, 10, 11}},
		{{1, 10, 11}, {1, 20, 21}, {1, 20, 20}, {1, 10, 11}},
		{{1, 20, 21}, {2, 10, 11}, {2, 10, 10}, {1, 20, 21}},
		{{0, 20, 21}, {0, 10, 11}, {0, 10, 10}, {0, 20, 21}},
	}
	for item in cases {
		artifact, error := create_artifact(context.allocator)
		if !testing.expect_value(t, error, Error.None) {continue}
		root := lookup_scope(t, artifact, 0, .Package)
		integer, _ := artifact_integer(artifact, true, 0)
		first, first_error := artifact_symbol(artifact, "x", root, .Variable, integer, false, item.first)
		_, second_error := artifact_symbol(artifact, "x", root, .Variable, integer, false, item.second)
		testing.expect_value(t, first_error, Error.None)
		testing.expect_value(t, second_error, Error.None)
		found, lookup_error := lookup_name(artifact, root, "x")
		testing.expect_value(t, lookup_error, Error.None)
		testing.expect_value(t, found, first)
		c: lookup_case
		count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
		testing.expect_value(t, check_error, Error.None)
		if testing.expect_value(t, count, 1) {
			testing.expect_value(t, c.messages[0].primary, item.primary)
			if testing.expect_value(t, len(c.messages[0].labels), 1) {testing.expect_value(t, c.messages[0].labels[0].span, item.previous)}
		}
		destroy_artifact(&artifact)
	}
}

@(test)
explicit_redeclaration_reports_caller_spans :: proc(t: ^testing.T) {
	c: lookup_case
	primary := source.Span{1, 25, 25}
	previous := source.Span{1, 10, 14}
	count, error := check_name_redeclaration("libc", primary, previous, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, error, Error.None)
	if testing.expect_value(t, count, 1) {
		testing.expect_value(t, c.messages[0].message, "Redeclaration of 'libc' in this scope")
		testing.expect_value(t, c.messages[0].primary, primary)
		if testing.expect_value(t, len(c.messages[0].labels), 1) {testing.expect_value(t, c.messages[0].labels[0].span, previous)}
	}
	_, exhausted := check_name_redeclaration("libc", primary, previous, c.messages[:], c.labels[:0], c.text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
result_shadow_reports_sem030 :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	sig := lookup_scope(t, artifact, root, .Block)
	integer, _ := artifact_integer(artifact, true, 0)
	made, symbol_error := artifact_symbol(artifact, "res", sig, .Variable, integer, false, source.Span{1, 31, 34})
	testing.expect_value(t, symbol_error, Error.None)
	if made == 0 || sig == 0 {
		return
	}
	c: lookup_case
	count, check_error := check_result_shadow(artifact, made, "res", source.Span{1, 43, 43}, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
	testing.expect(t, len(c.messages[0].labels) == 1, "result shadow names its result declaration")
	testing.expect_value(t, c.messages[0].labels[0].span.start, u64(31))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
reported_only_undeclared_shapes :: proc(t: ^testing.T) {
	one := [?]diagnostic.Message{{code = "SEM025", severity = .Error, primary = source.Span{1, 7, 21}}}
	testing.expect(t, reported_only_undeclared(one[:], 7), "leading undeclared suppresses")
	two := [?]diagnostic.Message{{code = "SEM025", severity = .Error, primary = source.Span{1, 7, 16}}, {code = "SEM025", severity = .Error, primary = source.Span{1, 19, 29}}}
	testing.expect(t, reported_only_undeclared(two[:], 7), "paired undeclared suppresses")
	late := [?]diagnostic.Message{{code = "SEM025", severity = .Error, primary = source.Span{1, 11, 25}}}
	testing.expect(t, !reported_only_undeclared(late[:], 7), "trailing undeclared keeps the follow-on")
	mixed := [?]diagnostic.Message{{code = "SEM025", severity = .Error, primary = source.Span{1, 7, 16}}, {code = "SEM009", severity = .Error, primary = source.Span{1, 9, 10}}}
	testing.expect(t, !reported_only_undeclared(mixed[:], 7), "other failures keep the follow-on")
	empty := [?]diagnostic.Message{}
	testing.expect(t, !reported_only_undeclared(empty[:], 7), "silence keeps the follow-on")
}

@(test)
uses_resolve_or_report_sem025 :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	made := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	if root == 0 || made == 0 {
		return
	}
	c: lookup_case
	found, found_diagnostics, found_error := check_use(artifact, root, "x", {}, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found_diagnostics, 0)
	testing.expect_value(t, found, made)
	missing: lookup_case
	_, missed_diagnostics, missed_error := check_use(artifact, root, "z", {}, missing.messages[:], missing.labels[:], missing.text[:])
	testing.expect_value(t, missed_error, Error.None)
	testing.expect_value(t, missed_diagnostics, 1)
	testing.expect_value(t, missing.messages[0].code, "SEM025")
	testing.expect_value(t, missing.messages[0].message, "Undeclared name: z")
	blank: lookup_case
	_, blank_diagnostics, blank_error := check_use(artifact, root, "_", {}, blank.messages[:], blank.labels[:], blank.text[:])
	testing.expect_value(t, blank_error, Error.None)
	testing.expect_value(t, blank_diagnostics, 1)
	testing.expect_value(t, blank.messages[0].code, "SEM025")
	testing.expect_value(t, blank.messages[0].message, "'_' cannot be used as a value")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
using_edge_resolves_foreign_members :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	provider := lookup_scope(t, artifact, root, .Block)
	viewer := lookup_scope(t, artifact, root, .Procedure)
	integer, _ := artifact_integer(artifact, true, 0)
	value := lookup_symbol(t, artifact, "v", provider, .Variable, integer, false)
	hidden := lookup_symbol(t, artifact, "hidden", provider, .Variable, integer, true)
	imported := lookup_symbol(t, artifact, "inner", viewer, .Import_Name, integer, false)
	if root == 0 || provider == 0 || viewer == 0 || value == 0 || hidden == 0 || imported == 0 {
		return
	}
	testing.expect_value(t, artifact_using(artifact, viewer, provider, imported, {}), Error.None)
	found, lookup_error := lookup_name(artifact, viewer, "v")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, value)
	missed, miss_error := lookup_name(artifact, viewer, "hidden")
	testing.expect_value(t, miss_error, Error.Unresolved)
	testing.expect_value(t, missed, Symbol_ID(0))
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
nested_scope_hides_outer_variables :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	outer := lookup_scope(t, artifact, root, .Block)
	inner := lookup_scope(t, artifact, outer, .Nested)
	integer, _ := artifact_integer(artifact, true, 0)
	variable := lookup_symbol(t, artifact, "v", outer, .Variable, integer, false)
	constant := lookup_symbol(t, artifact, "c", outer, .Constant, integer, false)
	global := lookup_symbol(t, artifact, "g", root, .Variable, integer, false)
	hidden := lookup_symbol(t, artifact, "w", outer, .Variable, integer, false)
	shadow := lookup_symbol(t, artifact, "v", inner, .Variable, integer, false)
	if root == 0 || outer == 0 || inner == 0 || variable == 0 || constant == 0 || global == 0 || hidden == 0 || shadow == 0 {
		return
	}
	found, found_error := lookup_name(artifact, inner, "v")
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found, shadow)
	seen, seen_error := lookup_name(artifact, inner, "c")
	testing.expect_value(t, seen_error, Error.None)
	testing.expect_value(t, seen, constant)
	top, top_error := lookup_name(artifact, inner, "g")
	testing.expect_value(t, top_error, Error.None)
	testing.expect_value(t, top, global)
	missed, miss_error := lookup_name(artifact, inner, "w")
	testing.expect_value(t, miss_error, Error.Unresolved)
	testing.expect_value(t, missed, Symbol_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
direct_against_using_reports_sem002 :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	body := lookup_scope(t, artifact, root, .Procedure)
	integer, _ := artifact_integer(artifact, true, 0)
	provided := lookup_symbol(t, artifact, "v", root, .Variable, integer, false)
	local := lookup_symbol(t, artifact, "v", body, .Variable, integer, false)
	imported := lookup_symbol(t, artifact, "inner", body, .Import_Name, integer, false)
	if provided == 0 || local == 0 || imported == 0 {
		return
	}
	testing.expect_value(t, artifact_using(artifact, body, root, imported, {}), Error.None)
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, c.messages[0].code, "SEM002")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
two_usings_collide_with_sem003 :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	first_root := lookup_scope(t, artifact, 0, .Package)
	second_root := lookup_scope(t, artifact, 0, .Package)
	body := lookup_scope(t, artifact, first_root, .Procedure)
	integer, _ := artifact_integer(artifact, true, 0)
	first_v := lookup_symbol(t, artifact, "v", first_root, .Variable, integer, false)
	second_v := lookup_symbol(t, artifact, "v", second_root, .Variable, integer, false)
	first_import := lookup_symbol(t, artifact, "inner", body, .Import_Name, integer, false)
	second_import := lookup_symbol(t, artifact, "inner2", body, .Import_Name, integer, false)
	if first_v == 0 || second_v == 0 || first_import == 0 || second_import == 0 {
		return
	}
	testing.expect_value(t, artifact_using(artifact, body, first_root, first_import, {}), Error.None)
	testing.expect_value(t, artifact_using(artifact, body, second_root, second_import, {}), Error.None)
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, c.messages[0].code, "SEM003")
	testing.expect(t, len(c.messages[0].labels) == 2, "namespace collision names both providers")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
using_edges_reject_bad_targets :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	body := lookup_scope(t, artifact, root, .Procedure)
	if root == 0 || body == 0 {
		return
	}
	testing.expect_value(t, artifact_using(artifact, body, 99, 0, {}), Error.Invalid_Scope)
	testing.expect_value(t, artifact_using(artifact, 99, root, 0, {}), Error.Invalid_Scope)
	testing.expect_value(t, artifact_using(artifact, root, body, 0, {}), Error.None)
	testing.expect_value(t, artifact_using(artifact, body, body, 0, {}), Error.Invalid_Scope)
	testing.expect_value(t, artifact_using(artifact, body, root, 99, {}), Error.Invalid_Symbol)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
graph_file_scopes_preserve_package_and_import_visibility :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	universe := lookup_scope(t, artifact, 0, .Universe)
	pkg := lookup_scope(t, artifact, universe, .Package)
	first := lookup_scope(t, artifact, pkg, .File)
	second := lookup_scope(t, artifact, pkg, .File)
	integer := type_integer(t, artifact)
	global := lookup_symbol(t, artifact, "value", pkg, .Constant, integer, false)
	hidden := lookup_symbol(t, artifact, "secret", first, .Constant, integer, true)
	restricted := lookup_symbol(t, artifact, "restricted", pkg, .Constant, integer, true)
	other := lookup_symbol(t, artifact, "alias", pkg, .Constant, integer, false)
	imported := lookup_symbol(t, artifact, "alias", first, .Import_Name, 0, false)

	found, error := lookup_name(artifact, first, "value")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, global)
	found, error = lookup_name(artifact, first, "secret")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, hidden)
	_, error = lookup_name(artifact, second, "secret")
	testing.expect_value(t, error, Error.Unresolved)
	found, error = lookup_name(artifact, first, "alias")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, imported)
	found, error = lookup_name(artifact, second, "alias")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, other)

	member, exported, member_error := lookup_package_member(artifact, pkg, "value")
	testing.expect_value(t, member_error, Error.None)
	testing.expect_value(t, member, global)
	testing.expect(t, exported)
	member, exported, member_error = lookup_package_member(artifact, pkg, "restricted")
	testing.expect_value(t, member_error, Error.None)
	testing.expect_value(t, member, restricted)
	testing.expect(t, !exported)
	_, _, member_error = lookup_package_member(artifact, pkg, "secret")
	testing.expect_value(t, member_error, Error.Unresolved)
	_, _, member_error = lookup_package_member(artifact, first, "secret")
	testing.expect_value(t, member_error, Error.Invalid_Scope)
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
graph_file_imports_collide_only_in_their_own_scope :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	universe := lookup_scope(t, artifact, 0, .Universe)
	pkg := lookup_scope(t, artifact, universe, .Package)
	first := lookup_scope(t, artifact, pkg, .File)
	second := lookup_scope(t, artifact, pkg, .File)
	_ = lookup_symbol(t, artifact, "lib", first, .Import_Name, 0, false)
	_ = lookup_symbol(t, artifact, "lib", second, .Import_Name, 0, false)
	_ = lookup_symbol(t, artifact, "lib", first, .Import_Name, 0, false)
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, count, 1)
	if count == 1 {testing.expect_value(t, c.messages[0].message, "Redeclaration of 'lib' in this scope")}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
graph_nested_procedure_sees_file_globals_but_not_outer_locals_or_labels :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	universe := lookup_scope(t, artifact, 0, .Universe)
	pkg := lookup_scope(t, artifact, universe, .Package)
	file := lookup_scope(t, artifact, pkg, .File)
	outer := lookup_scope(t, artifact, file, .Procedure)
	inner := lookup_scope(t, artifact, outer, .Nested)
	integer := type_integer(t, artifact)
	global := lookup_symbol(t, artifact, "global", file, .Variable, integer, true)
	_ = lookup_symbol(t, artifact, "local", outer, .Variable, integer, false)
	_ = lookup_symbol(t, artifact, "label", outer, .Label, 0, false)
	found, error := lookup_name(artifact, inner, "global")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, global)
	_, error = lookup_name(artifact, inner, "local")
	testing.expect_value(t, error, Error.Unresolved)
	_, error = lookup_name(artifact, inner, "label")
	testing.expect_value(t, error, Error.Unresolved)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
using_edges_can_refer_to_later_scopes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	viewer := lookup_scope(t, artifact, root, .Block)
	provider := lookup_scope(t, artifact, root, .Block)
	integer := type_integer(t, artifact)
	member := lookup_symbol(t, artifact, "field", provider, .Variable, integer, false)
	testing.expect_value(t, artifact_using(artifact, viewer, provider, 0, {}), Error.None)
	found, error := lookup_name(artifact, viewer, "field")
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, found, member)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
name_validation_reports_exhaustion :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root := lookup_scope(t, artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 0)
	first := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	second := lookup_symbol(t, artifact, "x", root, .Variable, integer, false)
	if first == 0 || second == 0 {
		return
	}
	c: lookup_case
	count, check_error := validate_names(artifact, c.messages[:0], c.labels[:], c.text[:])
	testing.expect_value(t, check_error, Error.Exhausted)
	testing.expect_value(t, count, 0)
}
