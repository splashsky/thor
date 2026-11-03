package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
retained_imports_bind_file_local_package_scopes :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	target, _ := artifact_scope(artifact, universe, .Package)
	first, _ := artifact_scope(artifact, pkg, .File)
	second, _ := artifact_scope(artifact, pkg, .File)
	outer, _ := artifact_symbol(artifact, "dep", pkg, .Constant, 0, false, source.Span{2, 1, 4})
	visible, _ := artifact_symbol(artifact, "visible", target, .Constant, 0, false, source.Span{3, 1, 8})
	hidden, _ := artifact_symbol(artifact, "hidden", target, .Constant, 0, true, source.Span{3, 9, 15})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	later, later_error := collect_retained_import(checker, first, target, "dep", source.Span{1, 20, 23})
	earlier, earlier_error := collect_retained_import(checker, first, target, "dep", source.Span{1, 10, 13})
	testing.expect_value(t, later_error, Error.None)
	testing.expect_value(t, earlier_error, Error.None)
	imported, lookup_error := lookup_name(artifact, first, "dep")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, imported, later)
	sibling, sibling_error := lookup_name(artifact, second, "dep")
	testing.expect_value(t, sibling_error, Error.None)
	testing.expect_value(t, sibling, outer)
	bound, bound_error := retained_import_target(checker, earlier)
	testing.expect_value(t, bound_error, Error.None)
	testing.expect_value(t, bound, target)
	member, exported, member_error := lookup_package_member(artifact, bound, "visible")
	testing.expect_value(t, member_error, Error.None)
	testing.expect_value(t, member, visible)
	testing.expect_value(t, exported, true)
	member, exported, member_error = lookup_package_member(artifact, bound, "hidden")
	testing.expect_value(t, member_error, Error.None)
	testing.expect_value(t, member, hidden)
	testing.expect_value(t, exported, false)
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [128]u8
	count, check_error := validate_names(artifact, messages[:], labels[:], text[:])
	testing.expect_value(t, check_error, Error.None)
	if testing.expect_value(t, count, 1) {
		testing.expect_value(t, messages[0].message, "Redeclaration of 'dep' in this scope")
		testing.expect_value(t, messages[0].primary.start, u64(20))
		if testing.expect_value(t, len(messages[0].labels), 1) {
			testing.expect_value(t, messages[0].labels[0].span.start, u64(10))
		}

		@(test)
		retained_imports_reject_invalid_bindings :: proc(t: ^testing.T) {
			artifact, artifact_error := create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, Error.None) {return}
			defer destroy_artifact(&artifact)
			universe, _ := artifact_scope(artifact, 0, .Universe)
			pkg, _ := artifact_scope(artifact, universe, .Package)
			file, _ := artifact_scope(artifact, pkg, .File)
			checker, checker_error := create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, Error.None) {return}
			defer destroy_retained_checker(&checker)
			_, wrong_file := collect_retained_import(checker, pkg, pkg, "dep", {1, 0, 3})
			_, wrong_target := collect_retained_import(checker, file, file, "dep", {1, 0, 3})
			_, wrong_span := collect_retained_import(checker, file, pkg, "dep", {0, 0, 3})
			testing.expect_value(t, wrong_file, Error.Invalid_Scope)
			testing.expect_value(t, wrong_target, Error.Invalid_Scope)
			testing.expect_value(t, wrong_span, Error.Invalid_Value)
			_, lookup_error := lookup_name(artifact, file, "dep")
			testing.expect_value(t, lookup_error, Error.Unresolved)
			unbound, _ := artifact_symbol(artifact, "unbound", file, .Import_Name, 0, false, {1, 4, 11})
			_, target_error := retained_import_target(checker, unbound)
			testing.expect_value(t, target_error, Error.Unresolved)
			ordinary, _ := artifact_symbol(artifact, "ordinary", file, .Constant, 0, false, {1, 12, 20})
			_, ordinary_error := retained_import_target(checker, ordinary)
			testing.expect_value(t, ordinary_error, Error.Invalid_Symbol)
			blank, blank_error := collect_retained_import(checker, file, pkg, "_", {1, 21, 22})
			_, second_blank_error := collect_retained_import(checker, file, pkg, "_", {1, 23, 24})
			testing.expect_value(t, blank_error, Error.None)
			testing.expect_value(t, second_blank_error, Error.None)
			blank_target, blank_target_error := retained_import_target(checker, blank)
			testing.expect_value(t, blank_target_error, Error.None)
			testing.expect_value(t, blank_target, pkg)
			_, blank_lookup_error := lookup_name(artifact, file, "_")
			testing.expect_value(t, blank_lookup_error, Error.Unresolved)
			messages: [2]diagnostic.Message
			labels: [2]diagnostic.Label
			text: [128]u8
			count, check_error := validate_names(artifact, messages[:], labels[:], text[:])
			testing.expect_value(t, check_error, Error.None)
			testing.expect_value(t, count, 0)
		}
	}
}
