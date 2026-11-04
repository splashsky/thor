package driver

import "core:mem"

import "../diagnostic"
import "../platform"
import "../source"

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
	pool_chunks: [][]u8,
	pool_chunk_count: int,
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
	note_chunks: [][]string,
	note_chunk_count: int,
	collections: []Search_Collection,
	collection_spellings: []string,
	collection_count: int,
	root_files: int,
	root_imports: int,
	runtime_index: int,
	notes: [1]string,
	tool_failure: bool,
	tool_message: string,
	budget: ^diagnostic.Budget,
	warnings_as_errors: bool,
	options: Check_Options,
}

@(private="package", require_results)
graph_create :: proc(fs: platform.File_System, allocator: mem.Allocator) -> Package_Graph {
	graph := Package_Graph{fs = fs, allocator = allocator}
	graph.notes[0] = "\tSuggestion: Is this a single-file package? If so, try compiling using the `-file` flag."
	return graph
}

@(private="package")
graph_free :: proc(graph: ^Package_Graph) {
	for i in 0..<graph.file_count {check_free(&graph.files[i].unit)}
	for chunk in graph.pool_chunks[:graph.pool_chunk_count] {delete(chunk, graph.allocator)}
	if graph.pool_chunks != nil {delete(graph.pool_chunks, graph.allocator)}
	if graph.packages != nil {delete(graph.packages, graph.allocator)}
	if graph.files != nil {delete(graph.files, graph.allocator)}
	if graph.links != nil {delete(graph.links, graph.allocator)}
	if graph.findings != nil {delete(graph.findings, graph.allocator)}
	for chunk in graph.note_chunks[:graph.note_chunk_count] {delete(chunk, graph.allocator)}
	if graph.note_chunks != nil {delete(graph.note_chunks, graph.allocator)}
	if graph.collections != nil {delete(graph.collections, graph.allocator)}
	if graph.collection_spellings != nil {delete(graph.collection_spellings, graph.allocator)}
	graph^ = {}
}

@(private="package", require_results)
graph_new_text_chunk :: proc(graph: ^Package_Graph, required: int) -> bool {
	if graph.pool_chunk_count == max(int) ||
	   !grow_buffer(&graph.pool_chunks, graph.pool_chunk_count + 1, graph.allocator) {return false}
	chunk := make([]u8, max(4096, required), graph.allocator)
	if chunk == nil {return false}
	graph.pool_chunks[graph.pool_chunk_count] = chunk
	graph.pool_chunk_count += 1
	graph.pool = chunk
	graph.pool_used = 0
	return true
}

@(private="package", require_results)
graph_text :: proc(graph: ^Package_Graph, parts: []string) -> string {
	required := 0
	for part in parts {
		if len(part) > max(int) - required {graph.tool_failure = true; return ""}
		required += len(part)
	}
	if required == 0 {return ""}
	if required > len(graph.pool) - graph.pool_used && !graph_new_text_chunk(graph, required) {
		graph.tool_failure = true
		return ""
	}
	start := graph.pool_used
	for part in parts {
		copy(graph.pool[graph.pool_used:], part)
		graph.pool_used += len(part)
	}
	return string(graph.pool[start:graph.pool_used])
}

@(private="package", require_results)
graph_canonical :: proc(graph: ^Package_Graph, path: string) -> string {
	required := max(256, len(path))
	for {
		if required > len(graph.pool) - graph.pool_used && !graph_new_text_chunk(graph, required) {
			graph.tool_failure = true
			return ""
		}
		size, error := graph.fs.canonicalize(path, graph.pool[graph.pool_used:])
		if error == .None {
			start := graph.pool_used
			graph.pool_used += size
			return string(graph.pool[start:graph.pool_used])
		}
		if error != .Too_Large || len(graph.pool) - graph.pool_used > max(int) / 2 {
			graph.tool_failure = true
			return ""
		}
		required = max(256, (len(graph.pool) - graph.pool_used) * 2)
	}
}

@(private="package", require_results)
graph_note_space :: proc(graph: ^Package_Graph, required: int) -> []string {
	if required > len(graph.merged_notes) - graph.merged_note_count {
		if graph.note_chunk_count == max(int) ||
		   !grow_buffer(&graph.note_chunks, graph.note_chunk_count + 1, graph.allocator) {
			graph.tool_failure = true
			return nil
		}
		chunk := make([]string, max(256, required), graph.allocator)
		if chunk == nil {graph.tool_failure = true; return nil}
		graph.note_chunks[graph.note_chunk_count] = chunk
		graph.note_chunk_count += 1
		graph.merged_notes = chunk
		graph.merged_note_count = 0
	}
	start := graph.merged_note_count
	graph.merged_note_count += required
	return graph.merged_notes[start:graph.merged_note_count]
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
graph_add_finding :: proc(graph: ^Package_Graph, message: diagnostic.Message, snapshot: source.Snapshot, parse_phase := true, counted := false) {
	if !counted && !diagnostic.budget_accept(graph.budget, message.severity) {return}
	if graph.finding_count == max(int) || !grow_buffer(&graph.findings, graph.finding_count + 1, graph.allocator) {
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
		lexical_empty_line := (finding.code == "LEX008" || finding.code == "LEX010") && len(view.text) > 0 && view.text[len(view.text) - 1] == '\n'
		eof_point = finding.code != "PAR001" && !lexical_empty_line && finding.primary.start == u64(len(view.text)) && finding.primary.end == finding.primary.start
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
	if graph.package_count == max(int) || !grow_buffer(&graph.packages, graph.package_count + 1, graph.allocator) {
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
	if graph.collection_count == max(int) ||
	   !grow_buffer(&graph.collections, graph.collection_count + 1, graph.allocator) ||
	   !grow_buffer(&graph.collection_spellings, graph.collection_count + 1, graph.allocator) {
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
	root_buffer := make([]u8, 256, graph.allocator)
	if root_buffer == nil {graph.tool_failure = true; return ""}
	defer delete(root_buffer, graph.allocator)
	root_size: int
	root_error: platform.File_Error
	for {
		root_size, root_error = environment.read("ODIN_ROOT", root_buffer)
		if root_error != .Too_Large {break}
		if len(root_buffer) > max(int) / 2 || !grow_buffer(&root_buffer, len(root_buffer) * 2, graph.allocator) {
			graph.tool_failure = true
			return ""
		}
	}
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
	if graph.options.bedrock {
		write := 0
		for i in 0..<graph.collection_count {
			collection := graph.collections[i]
			if collection.name == "core" || collection.name == "vendor" {continue}
			graph.collections[write] = collection
			graph.collection_spellings[write] = graph.collection_spellings[i]
			write += 1
		}
		graph.collection_count = write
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
	text := graph_text(graph, []string{prefix, search_nul_prefix(imp.path), suffix})
	graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = text}, unit.snapshot)
}

@(private="package")
Import_Context :: struct {
	graph: ^Package_Graph,
	package_index: int,
	entries: []Import_Entry,
	count: int,
}

@(private="package")
Import_Entry :: struct {
	start: u64,
	target: string,
	reported: bool,
}

@(private="package", require_results)
graph_import_resolution :: proc(input: ^Import_Context, path: string, start, path_span: source.Span) -> (diagnostic.Message, bool, string, bool) {
	graph := input.graph
	lookup_path := path
	if len(path) > len("core:") && path[:len("core:")] == "core:" {
		relative := path[len("core:"):]
		for prefix in ([?]string{"runtime", "intrinsics", "builtin"}) {
			if len(relative) >= len(prefix) && relative[:len(prefix)] == prefix {
				lookup_path = graph_text(graph, []string{"base:", relative})
				if graph.tool_failure {return {}, false, "", true}
				break
			}
		}
	}
	if lookup_path == "base:builtin" || lookup_path == "base:intrinsics" {return {}, false, "", false}
	imp := [1]Package_Import{Package_Import{path = lookup_path, path_span = path_span}}
	resolutions: [1]Search_Resolution
	messages: [1]diagnostic.Message
	base_size := len(graph.packages[input.package_index].path)
	for collection in graph.collections[:graph.collection_count] {base_size = max(base_size, len(collection.dir))}
	if len(path) >= max(int) - base_size {return {}, false, "", true}
	pool := make([]u8, base_size + len(path) + 1, graph.allocator)
	if pool == nil {return {}, false, "", true}
	defer delete(pool, graph.allocator)
	result := resolve_imports(imp[:], 1, graph.packages[input.package_index].path, graph.collections[:graph.collection_count], resolutions[:], messages[:], pool)
	if result.capacity_exceeded {return {}, false, "", true}
	span := start
	text := ""
	target := ""
	display_path := search_nul_prefix(path)
	switch resolutions[0].kind {
	case .Missing_Collection:
		span.end = path_span.end
		text = "Syntax Error: Expected a collection name"
	case .Unknown_Collection:
		colon := 0
		for colon < len(path) && path[colon] != ':' {colon += 1}
		span.end = path_span.end
		text = graph_text(graph, []string{"Syntax Error: Unknown library collection: '", search_nul_prefix(path[:colon]), "'"})
	case .Invalid:
		span.end = path_span.end
		text = graph_text(graph, []string{"Syntax Error: Invalid import path: '", search_nul_prefix(resolutions[0].invalid_path), "'"})
	case .Relative, .Collection:
		error := graph_directory_error(graph, resolutions[0].identity)
		if error == .Not_Found {
			span.end = span.start
			text = graph_text(graph, []string{"Syntax Error: Path does not exist: ", display_path})
		} else if error == .Invalid_Path {
			span.end = span.start
			text = graph_text(graph, []string{"Syntax Error: Invalid path: ", display_path})
		} else if error == .Not_Directory {
			span.end = span.start
			text = graph_text(graph, []string{"Syntax Error: Expected a directory for a package, got a file: ", display_path})
		} else if error == .Directory_Unreadable {
			span.end = span.start
			text = graph_text(graph, []string{"Syntax Error: Unknown error whilst reading path ", display_path})
		} else if error != .None {
			probe: [1]u8
			_, read_error := graph.fs.read_file(resolutions[0].identity, probe[:])
			if read_error == .None || read_error == .Too_Large {
				span.end = span.start
				text = graph_text(graph, []string{"Syntax Error: Expected a directory for a package, got a file: ", display_path})
			} else {
				return {}, false, "", true
			}
		} else {
			target = graph_text(graph, []string{resolutions[0].identity})
		}
	}
	if graph.tool_failure {return {}, false, "", true}
	if text == "" {return {}, false, target, false}
	return diagnostic.Message{code = "PKGREF", severity = .Error, primary = span, message = text}, true, "", false
}

@(private="package", require_results)
graph_inline_import :: proc(ctx: rawptr, path: string, start, path_span: source.Span) -> (diagnostic.Message, bool, bool) {
	input := (^Import_Context)(ctx)
	finding, found, target, failed := graph_import_resolution(input, path, start, path_span)
	if failed {return {}, false, true}
	if input.count == max(int) || !grow_buffer(&input.entries, input.count + 1, input.graph.allocator) {return {}, false, true}
	input.entries[input.count] = Import_Entry{start.start, target, found}
	input.count += 1
	return finding, found, false
}

@(private="package")
graph_resolve_file :: proc(graph: ^Package_Graph, file_index: int, input: ^Import_Context) {
	unit := &graph.files[file_index].unit
	for imp, import_index in unit.imports {
		if graph.tool_failure {return}
		if unit.has_parse_stop && imp.path_span.start >= unit.parse_stop {continue}
		start := unit.import_starts[import_index]
		deprecated_error := false
		for message in unit.messages[:unit.finding_count] {
			if message.code == "PKGDEPRECATED" && message.primary.start == start.start && message.primary.end > message.primary.start {
				deprecated_error = true
				break
			}
		}
		if deprecated_error {continue}
		lo, hi := 0, input.count
		for lo < hi {
			mid := lo + (hi - lo) / 2
			if input.entries[mid].start < start.start {lo = mid + 1} else {hi = mid}
		}
		target_path := ""
		if lo < input.count && input.entries[lo].start == start.start {
			entry := input.entries[lo]
			if entry.reported {continue}
			target_path = entry.target
		} else {
			finding, found, resolved, failed := graph_import_resolution(input, imp.path, start, imp.path_span)
			if failed {graph.tool_failure = true; return}
			if found {
				graph_add_finding(graph, finding, unit.snapshot)
				continue
			}
			target_path = resolved
		}
		if target_path == "" {continue}
		target := graph_package(graph, target_path)
		if target < 0 {return}
		if graph.link_count == max(int) || !grow_buffer(&graph.links, graph.link_count + 1, graph.allocator) {graph.tool_failure = true; return}
		graph.links[graph.link_count] = Graph_Link{target, file_index, import_index}
		graph.link_count += 1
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
graph_load :: proc(graph: ^Package_Graph, suffix: string, config: Build_Config, retain_all := false, retain_invalid_imaginary := false) {
	files := make([]Discovery_File, 64, graph.allocator)
	identities := make([]u8, 4096, graph.allocator)
	contents := make([]u8, 524288, graph.allocator)
	entries := make([]platform.Directory_Entry, 128, graph.allocator)
	names := make([]u8, 16384, graph.allocator)
	scratch := make([]u8, 4096, graph.allocator)
	if files == nil || identities == nil || contents == nil || entries == nil || names == nil || scratch == nil {
		graph.tool_failure = true
	} else {
		index := 0
		for index < graph.package_count && !graph.tool_failure {
			found: Discovery_Result
			for {
				overflow: Discovery_Overflow
				found, overflow = discover_sources_into(graph.fs, graph.packages[index].path, suffix, files, identities, contents, entries, names, scratch, config, true)
				if overflow == .None {break}
				ok := false
				switch overflow {
				case .Files:
					if len(files) <= max(int) / 2 {ok = grow_buffer(&files, len(files) * 2, graph.allocator)}
				case .Identities:
					if len(identities) <= max(int) / 2 {ok = grow_buffer(&identities, len(identities) * 2, graph.allocator)}
				case .Contents:
					if len(contents) <= max(int) / 2 {ok = grow_buffer(&contents, len(contents) * 2, graph.allocator)}
				case .Directory:
					if len(entries) <= max(int) / 2 && len(names) <= max(int) / 2 {
						ok = grow_buffer(&entries, len(entries) * 2, graph.allocator) && grow_buffer(&names, len(names) * 2, graph.allocator)
					}
				case .Path:
					if len(scratch) <= max(int) / 2 {ok = grow_buffer(&scratch, len(scratch) * 2, graph.allocator)}
				case .None:
				}
				if !ok {graph.tool_failure = true; break}
			}
			if graph.tool_failure {break}
			if found.error != .None || found.truncated {
				graph.tool_failure = true
				break
			}
			if found.files == 0 {
				total := found.skipped
				if total == 0 {
					graph.packages[index].status = .Empty
				} else {
					graph.packages[index].status = .No_Sources
					for entry in entries[:total] {
						if entry.kind == .File && graph_has_suffix(entry.name, suffix) {
							graph.packages[index].status = .No_Target_Sources
							break
						}
					}
				}
				index += 1
				continue
			}
			graph.packages[index].status = .Loaded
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
				if graph.file_count >= int(max(u32)) || !grow_buffer(&graph.files, graph.file_count + 1, graph.allocator) {
					graph.tool_failure = true
					break
				}
				file_index := graph.file_count
				graph.file_count += 1
				item := &graph.files[file_index]
				item.package_index = index
				import_context := Import_Context{graph = graph, package_index = index}
				defer if import_context.entries != nil {delete(import_context.entries, graph.allocator)}
				item.unit = check_text(file.identity, string(file.bytes), graph.allocator, config, inspect_package = true, file_id = source.File_ID(file_index + 1), keep_parsed = retain_all || index == 0 && graph.root_files == 0, budget = graph.budget, allow_runtime = index == graph.runtime_index, import_context = &import_context, warnings_as_errors = graph.warnings_as_errors, options = graph.options, retain_invalid_imaginary = retain_invalid_imaginary)
				unit := &item.unit
				if unit.tool_failure != "" {graph.tool_failure = true; break}
				if unit.excluded {
					for message in unit.messages[:unit.finding_count] {
						graph_add_finding(graph, message, unit.snapshot, counted = true)
					}
					continue
				}
				if index == 0 {
					graph.root_files += 1
					graph.root_imports += len(unit.imports)
				}
				if unit.package_name != "" {
					if graph.packages[index].name == "" {
						graph.packages[index].name = unit.package_name
					} else if graph.packages[index].name != unit.package_name {
						text := graph_text(graph, []string{"Syntax Error: Different package name, expected '", graph.packages[index].name, "', got '", unit.package_name, "'"})
						graph_add_finding(graph, diagnostic.Message{code = "PKGREF", severity = .Error, primary = unit.package_span, message = text, notes = graph.notes[:]}, unit.snapshot)
					}
				}
				for message in unit.messages[:unit.finding_count] {
					graph_add_finding(graph, message, unit.snapshot, counted = true)
				}
				if graph.budget != nil && graph.budget.stopped {break}
				graph_resolve_file(graph, file_index, &import_context)
			}
			if graph.budget != nil && graph.budget.stopped {break}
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
	if graph.budget != nil && graph.budget.stopped {return}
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
			notes := graph_note_space(graph, 1)
			if graph.tool_failure {return}
			notes[0] = graph_text(graph, []string{"\tSuggestion: Add 'package ", name, "' to the top of the file"})
			finding.message.notes = notes
		}
	}
}
