package driver

import "core:mem"

import "../diagnostic"
import "../platform"
import "../source"

Package_Owner :: distinct rawptr

Package_Graph_Result :: struct {
	findings: []Package_Finding,
	root_files, root_imports, package_count, file_count, import_count: int,
	has_errors, complete, semantic_mode: bool,
	tool_failure: bool,
	tool_message: string,
	owner: Package_Owner,
}

@(private="package", require_results)
package_finding_before :: proc(left, right: Package_Finding) -> (bool, bool) {
	if left.snapshot == nil || right.snapshot == nil {
		if left.snapshot == nil && right.snapshot == nil {
			if left.message.code == "PKGFILENAME" && right.message.code == "PKGFILENAME" {
				return left.message.message < right.message.message, true
			}
			return left.message.code != "PKGFILENAME" && right.message.code == "PKGFILENAME", true
		}
		return left.snapshot == nil && right.snapshot != nil, true
	}
	a, a_error := source.locate(left.snapshot, left.message.primary.start)
	b, b_error := source.locate(right.snapshot, right.message.primary.start)
	av, av_error := source.view(left.snapshot)
	bv, bv_error := source.view(right.snapshot)
	if a_error != .None || b_error != .None || av_error != .None || bv_error != .None {return false, false}
	a_offset := diagnostic.reference_offset(av.text, left.message)
	b_offset := diagnostic.reference_offset(bv.text, right.message)
	if a_offset != b_offset {return a_offset < b_offset, true}
	if left.eof_point {a.column -= 1}
	if right.eof_point {b.column -= 1}
	if left.message.code == "PAR148" && left.message.primary.start > 0 {a.column -= 1}
	if right.message.code == "PAR148" && right.message.primary.start > 0 {b.column -= 1}
	if a.line != b.line {return a.line < b.line, true}
	if a.column != b.column {return a.column < b.column, true}
	return av.name < bv.name, true
}

@(private="package", require_results)
package_same_finding_position :: proc(left, right: Package_Finding) -> (bool, bool) {
	if left.snapshot == nil || left.snapshot != right.snapshot {return false, true}
	view, view_error := source.view(left.snapshot)
	a, a_error := source.locate(left.snapshot, left.message.primary.start)
	b, b_error := source.locate(right.snapshot, right.message.primary.start)
	if view_error != .None || a_error != .None || b_error != .None {return false, false}
	if left.eof_point {a.column -= 1}
	if right.eof_point {b.column -= 1}
	if left.message.code == "PAR148" && left.message.primary.start > 0 {a.column -= 1}
	if right.message.code == "PAR148" && right.message.primary.start > 0 {b.column -= 1}
	return diagnostic.reference_offset(view.text, left.message) == diagnostic.reference_offset(view.text, right.message) &&
	       a.line == b.line && a.column == b.column, true
}

@(private="package", require_results)
package_sort_findings :: proc(graph: ^Package_Graph) -> bool {
	for i in 1..<graph.finding_count {
		for j := i; j > 0; j -= 1 {
			before, valid := package_finding_before(graph.findings[j], graph.findings[j - 1])
			if !valid {return false}
			if !before {break}
			graph.findings[j], graph.findings[j - 1] = graph.findings[j - 1], graph.findings[j]
		}
	}
	write := 0
	for i in 0..<graph.finding_count {
		finding := graph.findings[i]
		same := false
		if write > 0 {
			valid: bool
			same, valid = package_same_finding_position(graph.findings[write - 1], finding)
			if !valid {return false}
		}
		if same {
			previous := &graph.findings[write - 1].message
			if len(finding.message.notes) > 0 {
				if len(finding.message.notes) > max(int) - len(previous.notes) {return false}
				notes := graph_note_space(graph, len(previous.notes) + len(finding.message.notes))
				if graph.tool_failure {return false}
				count := 0
				for note in previous.notes {
					notes[count] = note
					count += 1
				}
				for note in finding.message.notes {
					duplicate := false
					for old in notes[:count] {
						if old == note {duplicate = true; break}
					}
					if !duplicate {
						notes[count] = note
						count += 1
					}
				}
				previous.notes = notes[:count]
			}
			continue
		}
		graph.findings[write] = finding
		write += 1
	}
	graph.finding_count = write
	return true
}

@(require_results)
validate_collections :: proc(fs: platform.File_System, environment: platform.Environment, build_root: string, flags: []string, allocator: mem.Allocator) -> Package_Graph_Result {
	graph, err := new(Package_Graph, allocator)
	if err != nil || graph == nil {return Package_Graph_Result{tool_failure = true}}
	graph^ = graph_create(fs, allocator)
	_ = graph_prepare_collections(graph, environment, build_root, flags)
	return Package_Graph_Result{owner = Package_Owner(graph), tool_failure = graph.tool_failure, tool_message = graph.tool_message}
}

@(require_results)
compose_package :: proc(fs: platform.File_System, environment: platform.Environment, input, suffix, build_root: string, config: Build_Config, flags: []string, allocator: mem.Allocator, error_limit := 36, warnings_as_errors := false, options: Check_Options = {}) -> Package_Graph_Result {
	_, valid_target := check_description_for_config(config)
	if !valid_target {return Package_Graph_Result{tool_failure = true, tool_message = "The target configuration is incomplete or unknown.\n"}}
	graph, err := new(Package_Graph, allocator)
	if err != nil || graph == nil {return Package_Graph_Result{tool_failure = true}}
	graph^ = graph_create(fs, allocator)
	graph.warnings_as_errors = warnings_as_errors
	graph.options = options
	if error_limit <= 0 {return Package_Graph_Result{owner = Package_Owner(graph), tool_failure = true}}
	budget := diagnostic.Budget{limit = error_limit}
	graph.budget = &budget
	graph_prepare(graph, environment, build_root, input, flags)
	if !graph.tool_failure {graph_load(graph, suffix, config)}
	result := Package_Graph_Result{
		owner = Package_Owner(graph),
		root_files = graph.root_files,
		root_imports = graph.root_imports,
		package_count = graph.package_count,
		file_count = graph.file_count,
		import_count = graph.link_count,
	}
	if !graph.tool_failure {
		for finding in graph.findings[:graph.finding_count] {
			if finding.message.severity == .Error {result.has_errors = true; break}
		}
		roots_have_names := true
		for pkg in graph.packages[:graph.package_count] {
			if pkg.root && pkg.name == "" {roots_have_names = false; break}
		}
		if result.has_errors {
			if !package_sort_findings(graph) {graph.tool_failure = true}
		} else if checker_options_requested(options) {
			graph.tool_failure = true
			graph.tool_message = "Requested checking options could not be evaluated.\n"
		} else if graph.root_files != 1 || graph.root_imports != 0 || !roots_have_names {
			graph.tool_failure = true
		} else {
			found := false
			for i in 0..<graph.file_count {
				item := &graph.files[i]
				if item.package_index != 0 || item.unit.excluded {continue}
				found = true
				check_retained(&item.unit, suffix, config, warnings_as_errors)
				if item.unit.tool_failure != "" {
					graph.tool_failure = true
				} else {
					graph.finding_count = 0
					for message in item.unit.messages[:item.unit.finding_count] {
						graph_add_finding(graph, message, item.unit.snapshot, false)
					}
					result.semantic_mode = true
					result.has_errors = item.unit.has_errors
					result.complete = item.unit.complete
				}
				break
			}
			if !found {graph.tool_failure = true}
		}
	}
	result.tool_failure = graph.tool_failure
	result.tool_message = graph.tool_message
	if !result.tool_failure && graph.findings != nil {result.findings = graph.findings[:graph.finding_count]}
	graph.budget = nil
	graph.options = {}
	return result
}

destroy_package_result :: proc(result: ^Package_Graph_Result) {
	if result == nil {return}
	if result.owner != nil {
		graph := (^Package_Graph)(result.owner)
		allocator := graph.allocator
		graph_free(graph)
		free(graph, allocator)
	}
	result^ = {}
}
