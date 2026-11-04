package driver

import "../diagnostic"
import "../platform"
import "../semantic"
import "core:testing"

@(test)
graph_imports_retain_target_and_file_scope :: proc(t: ^testing.T) {
	graph := graph_create(graph_test_fs(), context.allocator)
	defer graph_free(&graph)
	budget := diagnostic.Budget{limit = 36}
	graph.budget = &budget
	graph_prepare(&graph, platform.Environment{graph_test_environment}, "/libs", "/explicit", nil)
	if !graph.tool_failure {graph_load(&graph, ".odin", Build_Config{"windows", "amd64"}, true)}
	if !testing.expect(t, !graph.tool_failure && graph.finding_count == 0) {return}
	if !testing.expect_value(t, graph.link_count, 1) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	packages := make([]semantic.Scope_ID, graph.package_count, context.allocator)
	defer delete(packages)
	files := make([]semantic.Scope_ID, graph.file_count, context.allocator)
	defer delete(files)
	for &pkg in packages {pkg, _ = semantic.artifact_scope(artifact, universe, .Package)}
	for file, i in graph.files[:graph.file_count] {
		files[i], _ = semantic.artifact_scope(artifact, packages[file.package_index], .File)
	}
	count, collect_error := graph_collect_imports(&graph, checker, packages, files)
	testing.expect_value(t, collect_error, semantic.Error.None)
	testing.expect_value(t, count, 1)
	link := graph.links[0]
	name := graph.packages[link.package_index].name
	symbol, lookup_error := semantic.lookup_name(artifact, files[link.file_index], name)
	testing.expect_value(t, lookup_error, semantic.Error.None)
	target, target_error := semantic.retained_import_target(checker, symbol)
	testing.expect_value(t, target_error, semantic.Error.None)
	testing.expect_value(t, target, packages[link.package_index])
}

@(test)
graph_import_spans_use_written_alias_or_path :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n@(require) import local \"core:fmt\"\n@(require) import \"core:fmt\"\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect_value(t, len(bundle.imports), 2) {return}
	explicit, explicit_ok := graph_import_span(&bundle, 0)
	implicit, implicit_ok := graph_import_span(&bundle, 1)
	testing.expect(t, explicit_ok && implicit_ok)
	testing.expect_value(t, explicit.start, u64(28))
	testing.expect_value(t, implicit.start, bundle.imports[1].path_span.start)
}

@(test)
graph_import_bindings_use_directory_and_file_scope :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n@(require) import local \"core:fmt\"\n@(require) import \"core:fmt\"\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect_value(t, len(bundle.imports), 2) {return}
	packages := [?]Graph_Package{{path = "/project", name = "p"}, {path = "/libs/core/fmt", name = "different"}}
	graph_files := [?]Graph_File{{package_index = 0, unit = bundle}}
	links := [?]Graph_Link{{1, 0, 0}, {1, 0, 1}}
	graph := Package_Graph{packages = packages[:], package_count = len(packages), files = graph_files[:], file_count = len(graph_files), links = links[:], link_count = len(links)}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	target, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	sibling, _ := semantic.artifact_scope(artifact, pkg, .File)
	package_scopes := [?]semantic.Scope_ID{pkg, target}
	file_scopes := [?]semantic.Scope_ID{file}
	count, collect_error := graph_collect_imports(&graph, checker, package_scopes[:], file_scopes[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, count, 2) {return}
	for name in ([?]string{"local", "fmt"}) {
		symbol, lookup_error := semantic.lookup_name(artifact, file, name)
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {continue}
		actual, target_error := semantic.retained_import_target(checker, symbol)
		testing.expect(t, target_error == .None && actual == target)
		_, sibling_error := semantic.lookup_name(artifact, sibling, name)
		testing.expect_value(t, sibling_error, semantic.Error.Unresolved)
	}

	@(test)
	graph_import_implicit_names_fail_closed :: proc(t: ^testing.T) {
		bundle := check_text("input.odin", "package p\nimport explicit \"bad-name\"\nimport \"bad-name\"\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect_value(t, len(bundle.imports), 2) {return}
		for path in ([?]string{"/libs/bad-name", "/libs/123", "/libs/_", "/libs/é"}) {
			packages := [?]Graph_Package{{path = "/project", name = "p"}, {path = path, name = "dependency"}}
			graph_files := [?]Graph_File{{package_index = 0, unit = bundle}}
			links := [?]Graph_Link{{1, 0, 0}, {1, 0, 1}}
			graph := Package_Graph{packages = packages[:], package_count = len(packages), files = graph_files[:], file_count = len(graph_files), links = links[:], link_count = len(links)}
			artifact, artifact_error := semantic.create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
			checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, semantic.Error.None) {semantic.destroy_artifact(&artifact); return}
			universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			target, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			package_scopes := [?]semantic.Scope_ID{pkg, target}
			file_scopes := [?]semantic.Scope_ID{file}
			count, collect_error := graph_collect_imports(&graph, checker, package_scopes[:], file_scopes[:])
			testing.expect_value(t, collect_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, count, 1)
			_, explicit_error := semantic.lookup_name(artifact, file, "explicit")
			testing.expect_value(t, explicit_error, semantic.Error.None)
			_, implicit_error := semantic.lookup_name(artifact, file, search_last_segment(path))
			testing.expect_value(t, implicit_error, semantic.Error.Unresolved)
			semantic.destroy_retained_checker(&checker)
			semantic.destroy_artifact(&artifact)
		}
	}
	_, wrong_name := semantic.lookup_name(artifact, file, "different")
	testing.expect_value(t, wrong_name, semantic.Error.Unresolved)
}
