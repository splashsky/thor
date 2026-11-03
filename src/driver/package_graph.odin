package driver

import "core:mem"

import "../diagnostic"
import "../platform"
import "../source"

@(private="package")
MAX_FINDINGS :: 2048

@(private="package")
Graph_Package_Status :: enum {Queued, Loaded, Empty, No_Sources, No_Target_Sources}

@(private="package")
Graph_Package :: struct {
	path: string,
	name: string,
	status: Graph_Package_Status,
	root: bool,
}

@(private="package")
Graph_File :: struct {
	unit: Check_Bundle,
	package_index: int,
}

@(private="package")
Graph_Link :: struct {
	package_index: int,
	file_index: int,
	import_index: int,
}

Package_Finding :: struct {
	message: diagnostic.Message,
	snapshot: source.Snapshot,
	eof_point: bool,
}

@(private="package")
Package_Graph :: struct {
	fs: platform.File_System,
	allocator: mem.Allocator,
	pool: []u8,
	pool_used: int,
	packages: []Graph_Package,
	package_count: int,
	files: []Graph_File,
	file_count: int,
	links: []Graph_Link,
	link_count: int,
	findings: []Package_Finding,
	finding_count: int,
	merged_notes: []string,
	merged_note_count: int,
	collections: []Search_Collection,
	collection_spellings: []string,
	collection_count: int,
	root_files: int,
	root_imports: int,
	runtime_index: int,
	notes: [1]string,
	tool_failure: bool,
	tool_message: string,
}

@(private="package", require_results)
graph_create :: proc(fs: platform.File_System, allocator: mem.Allocator) -> Package_Graph {
	graph := Package_Graph{fs = fs, allocator = allocator}
	graph.pool = make([]u8, 8 << 20, allocator)
	graph.packages = make([]Graph_Package, 4096, allocator)
	graph.files = make([]Graph_File, 8192, allocator)
	graph.links = make([]Graph_Link, 16384, allocator)
	graph.findings = make([]Package_Finding, MAX_FINDINGS, allocator)
	graph.merged_notes = make([]string, MAX_FINDINGS * 4, allocator)
	graph.collections = make([]Search_Collection, 256, allocator)
	graph.collection_spellings = make([]string, 256, allocator)
	graph.notes[0] = "\tSuggestion: Is this a single-file package? If so, try compiling using the `-file` flag."
	if graph.pool == nil || graph.packages == nil || graph.files == nil || graph.links == nil || graph.findings == nil || graph.merged_notes == nil || graph.collections == nil || graph.collection_spellings == nil {
		graph.tool_failure = true
	}
	return graph
}

@(private="package")
graph_free :: proc(graph: ^Package_Graph) {
	for i in 0..<graph.file_count {check_free(&graph.files[i].unit)}
	if graph.pool != nil {delete(graph.pool, graph.allocator)}
	if graph.packages != nil {delete(graph.packages, graph.allocator)}
	if graph.files != nil {delete(graph.files, graph.allocator)}
	if graph.links != nil {delete(graph.links, graph.allocator)}
	if graph.findings != nil {delete(graph.findings, graph.allocator)}
	if graph.merged_notes != nil {delete(graph.merged_notes, graph.allocator)}
	if graph.collections != nil {delete(graph.collections, graph.allocator)}
	if graph.collection_spellings != nil {delete(graph.collection_spellings, graph.allocator)}
	graph^ = {}
}

@(private="package", require_results)
graph_text :: proc(graph: ^Package_Graph, parts: []string) -> string {
	start := graph.pool_used
	for part in parts {
		if len(part) > len(graph.pool) - graph.pool_used {
			graph.tool_failure = true
			return ""
		}
		copy(graph.pool[graph.pool_used:], part)
		graph.pool_used += len(part)
	}
	return string(graph.pool[start:graph.pool_used])
}

@(private="package", require_results)
graph_canonical :: proc(graph: ^Package_Graph, path: string) -> string {
	size, error := graph.fs.canonicalize(path, graph.pool[graph.pool_used:])
	if error != .None {
		graph.tool_failure = true
		return ""
	}
	start := graph.pool_used
	graph.pool_used += size
	return string(graph.pool[start:graph.pool_used])
}

@(private="package", require_results)
graph_directory_error :: proc(graph: ^Package_Graph, path: string) -> platform.File_Error {
	entries: [1]platform.Directory_Entry
	names: [4096]u8
	_, error := graph.fs.list_directory(path, entries[:], names[:])
	if error == .Too_Many {return .None}
	return error
}

@(private="package")
graph_add_finding :: proc(graph: ^Package_Graph, message: diagnostic.Message, snapshot: source.Snapshot, parse_phase := true) {
	if graph.finding_count >= len(graph.findings) {
		graph.tool_failure = true
		return
	}
	finding := message
	eof_point := false
	if snapshot != nil && parse_phase {
		view, err := source.view(snapshot)
		if err != .None {
			graph.tool_failure = true
			return
		}
		eof_point = finding.code != "PAR001" && finding.primary.start == u64(len(view.text)) && finding.primary.end == finding.primary.start
	}
	if finding.code == "PAR025" && finding.message == "Syntax Error: Expected a type" {
		view, err := source.view(snapshot)
		if err != .None || int(finding.primary.end) > len(view.text) || finding.primary.end < finding.primary.start {
			graph.tool_failure = true
			return
		}
		start := int(finding.primary.start)
		finding.message = graph_text(graph, []string{finding.message, ", got '", view.text[start:finding.primary.end], "'"})
		finding.primary.end = finding.primary.start
	}
	if finding.code == "PAR003" && finding.message == "Syntax Error: Expected 'identifier' after package, got" {
		view, err := source.view(snapshot)
		if err != .None || finding.primary.end > u64(len(view.text)) {
			graph.tool_failure = true
			return
		}
		finding.message = graph_text(graph, []string{finding.message, " '", view.text[finding.primary.start:finding.primary.end], "'"})
		finding.primary.end = finding.primary.start
	} else if finding.code == "PAR003" {
		finding.primary.end = finding.primary.start
	}
	graph.findings[graph.finding_count] = Package_Finding{finding, snapshot, eof_point}
	graph.finding_count += 1
}

@(private="package", require_results)
graph_package :: proc(graph: ^Package_Graph, path: string, root := false) -> int {
	canonical := graph_canonical(graph, path)
	if graph.tool_failure {return -1}
	for item, i in graph.packages[:graph.package_count] {
		if item.path == canonical {
			graph.packages[i].root = graph.packages[i].root || root
			return i
		}
	}
	if graph.package_count >= len(graph.packages) {
		graph.tool_failure = true
		return -1
	}
	index := graph.package_count
	graph.packages[index] = Graph_Package{path = canonical, root = root}
	graph.package_count += 1
	return index
}

@(private="package")
graph_add_collection :: proc(graph: ^Package_Graph, name, path, spelling: string, validate: bool) {
	for collection, i in graph.collections[:graph.collection_count] {
		if collection.name == name {
			graph.tool_message = graph_text(graph, []string{"Library collection '", name, "' already exists with path '", graph.collection_spellings[i], "'\n"})
			graph.tool_failure = true
			return
		}
	}
	if graph.collection_count >= len(graph.collections) {
		graph.tool_failure = true
		return
	}
	canonical := graph_canonical(graph, path)
	if graph.tool_failure {return}
	if validate && graph_directory_error(graph, canonical) != .None {
		graph.tool_message = graph_text(graph, []string{"Library collection '", name, "' path must be a directory, got '", canonical, "'\n"})
		graph.tool_failure = true
		return
	}
	index := graph.collection_count
	graph.collections[index] = Search_Collection{name, canonical}
	graph.collection_spellings[index] = canonical if spelling == "" else spelling
	graph.collection_count += 1
}

@(private="package")
graph_prepare_collections :: proc(graph: ^Package_Graph, environment: platform.Environment, build_root: string, flags: []string) -> string {
	if graph.tool_failure {return ""}
	root_buffer: [8192]u8
	root_size, root_error := environment.read("ODIN_ROOT", root_buffer[:])
	if root_error != .None && root_error != .Not_Found {
		graph.tool_failure = true
		return ""
	}
	from_environment := root_error == .None && root_size > 0
	root := build_root
	if from_environment {root = string(root_buffer[:root_size])}
	if root == "" {graph.tool_failure = true; return ""}
	if from_environment && (root[len(root) - 1] == '/' || root[len(root) - 1] == '\\' || graph_directory_error(graph, root) != .None) {
		graph.tool_message = graph_text(graph, []string{"Invalid ODIN_ROOT, directory does not exist, got ", root, "\n"})
		graph.tool_failure = true
		return ""
	}
	canonical_root := graph_canonical(graph, root)
	if graph.tool_failure {return ""}
	for name in ([?]string{"base", "core", "vendor", "shared"}) {
		path := graph_text(graph, []string{canonical_root, "/", name})
		graph_add_collection(graph, name, path, "", false)
		if graph.tool_failure {return ""}
	}
	for flag in flags {
		prefix := ""
		if len(flag) >= len("-collection:") && flag[:len("-collection:")] == "-collection:" {
			prefix = "-collection:"
		} else if len(flag) >= len("--collection:") && flag[:len("--collection:")] == "--collection:" {
			prefix = "--collection:"
		}
		if prefix == "" {continue}
		value := flag[len(prefix):]
		equal := 0
		for equal < len(value) && value[equal] != '=' {equal += 1}
		if equal == 0 || equal >= len(value) - 1 {graph.tool_failure = true; return ""}
		graph_add_collection(graph, value[:equal], value[equal + 1:], value[equal + 1:], true)
		if graph.tool_failure {return ""}
	}
	return canonical_root
}

@(private="package")
graph_prepare :: proc(graph: ^Package_Graph, environment: platform.Environment, build_root, input: string, flags: []string) {
	canonical_root := graph_prepare_collections(graph, environment, build_root, flags)
	if graph.tool_failure {return}
	if graph_package(graph, input, true) < 0 {return}
	runtime := graph_text(graph, []string{canonical_root, "/base/runtime"})
	if graph_directory_error(graph, runtime) != .None {graph.tool_failure = true; return}
	graph.runtime_index = graph_package(graph, runtime, true)
}

@(private="package")
graph_import_finding :: proc(graph: ^Package_Graph, file_index, import_index: int, prefix, suffix: string, span_end: bool) {
	unit := &graph.files[file_index].unit
	imp := unit.imports[import_index]
	span := unit.import_starts[import_index]
	if span_end {span.end = imp.path_span.end}
	text := graph_text(graph, []string{prefix, imp.path, suffix})
	graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = text}, unit.snapshot)
}

@(private="package")
graph_resolve_file :: proc(graph: ^Package_Graph, package_index, file_index: int) {
	unit := &graph.files[file_index].unit
	for imp, import_index in unit.imports {
		if graph.tool_failure {return}
		if unit.has_parse_stop && imp.path_span.start >= unit.parse_stop {continue}
		if imp.path == "base:builtin" || imp.path == "base:intrinsics" {continue}
		input := [1]Package_Import{imp}
		resolutions: [1]Search_Resolution
		messages: [1]diagnostic.Message
		pool: [16384]u8
		result := resolve_imports(input[:], 1, graph.packages[package_index].path, graph.collections[:graph.collection_count], resolutions[:], messages[:], pool[:])
		if result.capacity_exceeded {graph.tool_failure = true; return}
		resolution := resolutions[0]
		switch resolution.kind {
		case .Missing_Collection:
			span := unit.import_starts[import_index]
			span.end = imp.path_span.end
			graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = "Syntax Error: Expected a collection name"}, unit.snapshot)
		case .Unknown_Collection:
			colon := 0
			for colon < len(imp.path) && imp.path[colon] != ':' {colon += 1}
			span := unit.import_starts[import_index]
			span.end = imp.path_span.end
			text := graph_text(graph, []string{"Syntax Error: Unknown library collection: '", imp.path[:colon], "'"})
			graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = text}, unit.snapshot)
		case .Invalid:
			span := unit.import_starts[import_index]
			span.end = imp.path_span.end
			text := graph_text(graph, []string{"Syntax Error: Invalid import path: '", resolution.invalid_path, "'"})
			graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = text}, unit.snapshot)
		case .Relative, .Collection:
			error := graph_directory_error(graph, resolution.identity)
			if error == .Not_Found {
				graph_import_finding(graph, file_index, import_index, "Syntax Error: Path does not exist: ", "", false)
				continue
			}
			if error != .None {
				probe: [1]u8
				_, read_error := graph.fs.read_file(resolution.identity, probe[:])
				if read_error == .None || read_error == .Too_Large {
					graph_import_finding(graph, file_index, import_index, "Syntax Error: Expected a directory for a package, got a file: ", "", false)
				} else {
					graph.tool_failure = true
				}
				continue
			}
			target := graph_package(graph, resolution.identity)
			if target < 0 {return}
			if graph.link_count >= len(graph.links) {graph.tool_failure = true; return}
			graph.links[graph.link_count] = Graph_Link{target, file_index, import_index}
			graph.link_count += 1
		}
	}
}

@(private="package", require_results)
graph_has_suffix :: proc(name, suffix: string) -> bool {
	return suffix != "" && len(name) >= len(suffix) && name[len(name) - len(suffix):] == suffix
}

@(private="package", require_results)
graph_directory_finding_prefix :: proc(graph: ^Package_Graph, status: Graph_Package_Status, suffix: string) -> string {
	switch status {
	case .Empty:
		return "Syntax Error: Empty directory: "
	case .No_Sources:
		return graph_text(graph, []string{"Syntax Error: Empty directory that contains no ", suffix, " files: "})
	case .No_Target_Sources:
		return graph_text(graph, []string{"Syntax Error: Directory contains no ", suffix, " files for the specified platform: "})
	case .Queued, .Loaded:
		return ""
	}
	return ""
}

@(private="package")
graph_load :: proc(graph: ^Package_Graph, suffix: string, config: Build_Config) {
	files := make([]Discovery_File, 4096, graph.allocator)
	identities := make([]u8, 2 << 20, graph.allocator)
	contents := make([]u8, 16 << 20, graph.allocator)
	entries := make([]platform.Directory_Entry, 8192, graph.allocator)
	names := make([]u8, 1 << 20, graph.allocator)
	scratch := make([]u8, 16384, graph.allocator)
	if files == nil || identities == nil || contents == nil || entries == nil || names == nil || scratch == nil {
		graph.tool_failure = true
	} else {
		index := 0
		for index < graph.package_count && !graph.tool_failure {
			pkg := &graph.packages[index]
			found := discover_sources(graph.fs, pkg.path, suffix, files, identities, contents, entries, names, scratch, config, true)
			if found.error != .None || found.truncated {
				graph.tool_failure = true
				break
			}
			if found.files == 0 {
				total := found.skipped
				if total == 0 {
					pkg.status = .Empty
				} else {
					pkg.status = .No_Sources
					for entry in entries[:total] {
						if entry.kind == .File && graph_has_suffix(entry.name, suffix) {
							pkg.status = .No_Target_Sources
							break
						}
					}
				}
				index += 1
				continue
			}
			pkg.status = .Loaded
			for file in files[:found.files] {
				start := 0
				for j in 0..<len(file.identity) {
					if file.identity[j] == '/' || file.identity[j] == '\\' {start = j + 1}
				}
				if start < len(file.identity) && file.identity[start] == '_' {
					text := graph_text(graph, []string{"Syntax Error: Files cannot start with '_', got '", file.identity, "'"})
					graph_add_finding(graph, diagnostic.Message{code = "PKGFILENAME", severity = .Error, message = text}, nil)
				}
			}
			for i := found.files - 1; i >= 0; i -= 1 {
				file := files[i]
				if graph.file_count >= len(graph.files) {
					graph.tool_failure = true
					break
				}
				file_index := graph.file_count
				graph.file_count += 1
				item := &graph.files[file_index]
				item.package_index = index
				item.unit = check_text(file.identity, string(file.bytes), graph.allocator, config, inspect_package = true, file_id = source.File_ID(file_index + 1), keep_parsed = index == 0 && graph.root_files == 0)
				unit := &item.unit
				if unit.tool_failure != "" {graph.tool_failure = true; break}
				if unit.package_name == "builtin" || unit.package_name == "intrinsics" || unit.package_name == "runtime" && index != graph.runtime_index {
					text := graph_text(graph, []string{"Syntax Error: Use of reserved package name '", unit.package_name, "'"})
					graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = unit.package_name_span, message = text}, unit.snapshot)
				}
				if unit.excluded {
					for message in unit.messages[:unit.finding_count] {
						graph_add_finding(graph, message, unit.snapshot)
					}
					continue
				}
				if index == 0 {
					graph.root_files += 1
					graph.root_imports += len(unit.imports)
				}
				if unit.package_name != "" {
					if pkg.name == "" {
						pkg.name = unit.package_name
					} else if pkg.name != unit.package_name {
						text := graph_text(graph, []string{"Syntax Error: Different package name, expected '", pkg.name, "', got '", unit.package_name, "'"})
						graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = unit.package_span, message = text, notes = graph.notes[:]}, unit.snapshot)
					}
				}
				for message in unit.messages[:unit.finding_count] {
					graph_add_finding(graph, message, unit.snapshot)
				}
				graph_resolve_file(graph, index, file_index)
			}
			index += 1
		}
	}
	if files != nil {delete(files, graph.allocator)}
	if identities != nil {delete(identities, graph.allocator)}
	if contents != nil {delete(contents, graph.allocator)}
	if entries != nil {delete(entries, graph.allocator)}
	if names != nil {delete(names, graph.allocator)}
	if scratch != nil {delete(scratch, graph.allocator)}
	if graph.tool_failure {return}
	for link in graph.links[:graph.link_count] {
		pkg := graph.packages[link.package_index]
		if pkg.root {continue}
		prefix := graph_directory_finding_prefix(graph, pkg.status, suffix)
		if prefix != "" {graph_import_finding(graph, link.file_index, link.import_index, prefix, "", false)}
	}
	for i := graph.package_count - 1; i >= 0; i -= 1 {
		pkg := graph.packages[i]
		if !pkg.root {continue}
		prefix := graph_directory_finding_prefix(graph, pkg.status, suffix)
		if prefix != "" {
			text := graph_text(graph, []string{prefix, pkg.path})
			graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, message = text}, nil)
			break
		}
	}
	for file in graph.files[:graph.file_count] {
		name := graph.packages[file.package_index].name
		if name == "" {continue}
		for i in 0..<graph.finding_count {
			finding := &graph.findings[i]
			if finding.snapshot != file.unit.snapshot || finding.message.code != "PAR002" || finding.message.message != "Syntax Error: Expected a package declaration at the beginning of the file" {continue}
			if graph.merged_note_count >= len(graph.merged_notes) {graph.tool_failure = true; return}
			at := graph.merged_note_count
			graph.merged_notes[at] = graph_text(graph, []string{"\tSuggestion: Add 'package ", name, "' to the top of the file"})
			graph.merged_note_count += 1
			finding.message.notes = graph.merged_notes[at:at + 1]
		}
	}
}
