package driver

import "../diagnostic"
import "../semantic"
import "../source"

@(private="package")
Graph_File_Read_Entry :: struct {
	path: string,
	status: semantic.Retained_File_Read_Status,
	mode: semantic.Retained_File_Read_Mode,
	contents: []u8,
	content_count: int,
}

@(private="package")
Graph_File_Read_Context :: struct {
	graph: ^Package_Graph,
	entries: []Graph_File_Read_Entry,
	count: int,
}

@(private="package")
graph_file_reader_destroy :: proc(reader: ^Graph_File_Read_Context) {
	for entry in reader.entries[:reader.count] {
		if entry.contents != nil {delete(entry.contents, reader.graph.allocator)}
	}
	if reader.entries != nil {delete(reader.entries, reader.graph.allocator)}
	reader^ = {}
}

@(private="package")
graph_file_read :: proc(user_data: rawptr, file: source.File_ID, path: string, mode: semantic.Retained_File_Read_Mode, contents, resolved_path: []u8) -> (semantic.Retained_File_Read_Result, semantic.Error) {
	reader := (^Graph_File_Read_Context)(user_data)
	if reader == nil || reader.graph == nil || file == 0 {return {}, .Invalid_Value}
	if mode != .Exists && mode != .Contents {return {}, .Invalid_Value}
	if mode == .Exists && (len(contents) != 0 || len(resolved_path) != 0) {return {}, .Invalid_Value}
	graph := reader.graph
	if graph.fs.read_file == nil {return {}, .None}
	base := ""
	found := false
	for graph_file in graph.files[:graph.file_count] {
		view, view_error := source.view(graph_file.unit.snapshot)
		if view_error != .None {return {}, .Invalid_Value}
		if view.file != file {continue}
		if found {return {}, .Invalid_Value}
		found = true
		end := 0
		for byte, i in view.name {
			if byte == '/' || byte == '\\' {end = i}
		}
		if end == 0 && len(view.name) > 0 && view.name[0] == '/' {
			base = "/"
		} else if end == 2 && len(view.name) >= 3 && view.name[1] == ':' {
			base = view.name[:3]
		} else {
			base = view.name[:end]
		}
		if !search_is_clean_base(base) {return {}, .None}
	}
	if !found || path == "" {return {}, .None}
	for byte in path {
		if byte == 0 {return {}, .None}
	}
	identity := path
	pool: []u8
	defer if pool != nil {delete(pool, graph.allocator)}
	if !search_is_absolute(path) {
		max_base := len(base)
		for collection in graph.collections[:graph.collection_count] {max_base = max(max_base, len(collection.dir))}
		if len(path) >= max(int) - max_base {return {}, .Too_Large}
		capacity := max_base + len(path) + 1
		pool = make([]u8, capacity, graph.allocator)
		if len(pool) != capacity {return {}, .Allocation_Failed}
		imports := [?]Package_Import{{path = path}}
		resolutions: [1]Search_Resolution
		messages: [1]diagnostic.Message
		summary := resolve_imports(imports[:], 1, base, graph.collections[:graph.collection_count], resolutions[:], messages[:], pool)
		if summary.capacity_exceeded {return {}, .Invalid_Value}
		if summary.unresolved != 0 || summary.resolved != 1 {return {}, .None}
		identity = resolutions[0].identity
	}
	index := -1
	for entry, i in reader.entries[:reader.count] {
		if entry.path == identity {index = i; break}
	}
	if index < 0 {
		if reader.count == max(int) || !grow_buffer(&reader.entries, reader.count + 1, graph.allocator) {
			return {}, .Allocation_Failed
		}
		stored := graph_text(graph, []string{identity})
		if graph.tool_failure {return {}, .Allocation_Failed}
		index = reader.count
		reader.entries[index] = {path = stored}
		reader.count += 1
	} else if mode == .Exists || reader.entries[index].mode == .Contents {
		return graph_file_read_cached(reader.entries[index], mode, contents, resolved_path)
	}
	entry := &reader.entries[index]
	entry.mode = mode
	if mode == .Exists {
		_, read_error := graph.fs.read_file(entry.path, nil)
		#partial switch read_error {
		case .None, .Too_Large: entry.status = .Found
		case .Not_Found: entry.status = .Not_Found
		}
		return graph_file_read_cached(entry^, mode, contents, resolved_path)
	}
	capacity := 4096
	for {
		buffer := make([]u8, capacity, graph.allocator)
		if len(buffer) != capacity {return {}, .Allocation_Failed}
		count, read_error := graph.fs.read_file(entry.path, buffer)
		if read_error == .None {
			if count < 0 || count > len(buffer) {delete(buffer, graph.allocator); return {}, .Invalid_Value}
			entry.status, entry.contents, entry.content_count = .Found, buffer, count
			break
		}
		delete(buffer, graph.allocator)
		if read_error == .Not_Found {entry.status = .Not_Found; break}
		if read_error != .Too_Large {entry.status = .Unknown; break}
		if capacity > max(int) / 2 {return {}, .Too_Large}
		capacity *= 2
	}
	return graph_file_read_cached(entry^, mode, contents, resolved_path)
}

@(private="package")
graph_file_read_cached :: proc(entry: Graph_File_Read_Entry, mode: semantic.Retained_File_Read_Mode, contents, resolved_path: []u8) -> (semantic.Retained_File_Read_Result, semantic.Error) {
	if mode == .Exists {return {status = entry.status}, .None}
	if entry.status != .Found && entry.status != .Not_Found && entry.status != .Permission {
		return {status = entry.status}, .None
	}
	result := semantic.Retained_File_Read_Result{
		status = entry.status, content_count = entry.content_count, path_count = len(entry.path),
	}
	if result.content_count > len(contents) || result.path_count > len(resolved_path) {
		result.status = .Too_Small
		return result, .None
	}
	copy(contents, entry.contents[:entry.content_count])
	copy(resolved_path, entry.path)
	return result, .None
}
