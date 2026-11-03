package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"

// Owned package inputs assemble caller-supplied files without touching the
// filesystem: lookup stays pure string matching over supplied paths, and
// `discover_sources` owns directory discovery and byte loading. Files
// keep input order (their snapshot IDs follow the same order), imports keep
// source order, and every traversal runs in index order, so repeated runs
// over the same inputs produce identical records and findings. Only
// collisions provable from local spelling are reported: explicit alias
// clashes, repeated unnamed paths, package clause mismatches, and import
// cycles. Derived-name collisions across distinct paths, unused imports,
// and path existence stay downstream obligations; unused imports are never
// errors here.

Package_File :: struct {
	path:                string,
	snapshot:            source.Snapshot,
	tokens:              []parser.Input_Token,
	raw:                 []lexer.Token,
	nodes:               []syntax.Node,
	outline:             parser.File_Result,
	upstream_has_errors: bool,
}

Package_Import :: struct {
	file:      int,
	alias:     string,
	has_alias: bool,
	path:      string,
	path_span: source.Span,
}

Package_Edge :: struct {
	from_file:    int,
	to_file:      int,
	import_index: int,
}

Package_Result :: struct {
	name:              string,
	files:             int,
	imports:           int,
	edges:             int,
	diagnostics:       int,
	has_errors:        bool,
	capacity_exceeded: bool,
}

@(private="package")
Package_State :: struct {
	files:    []Package_File,
	imports:  []Package_Import,
	edges:    []Package_Edge,
	messages: []diagnostic.Message,
	pool:     []u8,
	pool_used: int,
	trail:    []int,
	result:   Package_Result,
	import_count: int,
	edge_count: int,
	message_count: int,
	stop:     bool,
}

@(private="package")
package_emit :: proc(state: ^Package_State, primary: source.Span, code, message, help: string) {
	if state.stop {
		return
	}
	if state.message_count >= len(state.messages) {
		state.stop = true
		state.result.capacity_exceeded = true
		return
	}
	state.messages[state.message_count] = diagnostic.Message{code = code, severity = .Error, primary = primary, message = message, help = help}
	state.message_count += 1
	state.result.diagnostics += 1
	state.result.has_errors = true
}

@(private="package", require_results)
package_clause_name :: proc(file: Package_File) -> (name: string, span: source.Span, ok: bool) {
	nodes := file.nodes[:file.outline.node_count]
	for i in 0..<len(nodes) {
		if nodes[i].kind != .Package_Clause {
			continue
		}
		for child in nodes {
			if int(child.parent) - 1 != i || child.kind != .Name {
				continue
			}
			view, view_error := source.view(file.snapshot)
			if view_error != .None || child.span.end > u64(len(view.text)) {
				return "", {}, false
			}
			return view.text[child.span.start:child.span.end], child.span, true
		}
		return "", {}, false
	}
	return "", {}, false
}

@(private="package", require_results)
package_node_text :: proc(file: Package_File, node: syntax.Node) -> (string, bool) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None || node.span.end > u64(len(view.text)) {
		return "", false
	}
	return view.text[node.span.start:node.span.end], true
}

// Collects one file's imports in source order. Undecodable paths are
// skipped: the lexer finding or a PKG005 covers them, and no edge or
// duplicate verdict may rest on unknown bytes.
@(private="package")
package_collect_file :: proc(state: ^Package_State, file_index: int) {
	file := state.files[file_index]
	nodes := file.nodes[:file.outline.node_count]
	for i in 0..<len(nodes) {
		if state.stop {
			return
		}
		if nodes[i].kind != .Import_Declaration {
			continue
		}
		alias, has_alias := "", false
		path := ""
		path_span := nodes[i].span
		path_ok := false
		for child in nodes {
			if int(child.parent) - 1 != i {
				continue
			}
			if child.kind == .Name && !has_alias {
				text, ok := package_node_text(file, child)
				if !ok {
					continue
				}
				alias, has_alias = text, true
			} else if child.kind == .Value_Region && !path_ok {
				if int(child.tokens.end) - int(child.tokens.start) != 1 {
					continue
				}
				token_index := int(child.tokens.start)
				if token_index >= len(file.tokens) {
					continue
				}
				origin := int(file.tokens[token_index].origin)
				if origin >= len(file.raw) || file.raw[origin].malformed {
					continue
				}
				remaining := state.pool[state.pool_used:]
				decoded, literal_error := literal.decode_text(file.snapshot, file.raw[origin], remaining)
				if literal_error == .Insufficient_Buffer {
					state.stop = true
					state.result.capacity_exceeded = true
					return
				}
				if literal_error != .None {
					continue
				}
				if decoded.has_errors {
					package_emit(state, file.raw[origin].span, "PKG005", "The import path is not a valid string.", "Write a quoted path with valid escapes.")
					continue
				}
				state.pool_used += decoded.byte_count
				normalized, _, path_error := parser.normalize_import_path(string(remaining[:decoded.byte_count]))
				if path_error != .None {continue}
				path = normalized
				path_span = file.raw[origin].span
				path_ok = true
			}
		}
		if !path_ok {
			continue
		}
		if state.import_count >= len(state.imports) {
			state.stop = true
			state.result.capacity_exceeded = true
			return
		}
		state.imports[state.import_count] = Package_Import{file_index, alias, has_alias, path, path_span}
		state.import_count += 1
		state.result.imports += 1
	}
}

@(require_results)
inspect_package_file :: proc(file: Package_File, imports: []Package_Import, messages: []diagnostic.Message, text_pool: []u8) -> Package_Result {
	files := [1]Package_File{file}
	state := Package_State{files = files[:], imports = imports, messages = messages, pool = text_pool}
	state.result.files = 1
	state.result.has_errors = file.upstream_has_errors || file.outline.has_errors
	state.result.name, _, _ = package_clause_name(file)
	package_collect_file(&state, 0)
	state.result.imports = state.import_count
	return state.result
}

// Duplicate verdicts rest only on locally certain collisions: repeated
// explicit aliases, and repeated paths without aliases (whose derived names
// are necessarily equal). Mixed and cross-path unnamed collisions need the
// imported packages' clauses and stay downstream.
@(private="package")
package_check_duplicates :: proc(state: ^Package_State, start, end: int) {
	for a in start..<end {
		if state.stop {
			return
		}
		for b in a + 1..<end {
			first := state.imports[a]
			second := state.imports[b]
			if first.has_alias && second.has_alias && first.alias == second.alias {
				package_emit(state, second.path_span, "PKG002", "This import alias is already declared in this file.", "Give each import a distinct alias.")
				continue
			}
			if !first.has_alias && !second.has_alias && first.path == second.path {
				package_emit(state, second.path_span, "PKG003", "Importing the same path twice without an alias redeclares its package name.", "Add distinct aliases or remove the duplicate import.")
			}
		}
	}
}

// Directory of a supplied file path: bytes before the last separator, or the
// empty root when there is none. Separators are forward slashes only.
@(private="package", require_results)
package_dir_of :: proc(path: string) -> string {
	for i := len(path) - 1; i >= 0; i -= 1 {
		if path[i] == '/' {
			return path[:i]
		}
	}
	return ""
}

// Whether an import path may name a supplied file: only explicitly relative
// paths resolve locally. Anything else is an external collection or library.
@(private="package", require_results)
package_is_relative :: proc(path: string) -> bool {
	return path == "." || path == ".." || len(path) > 2 && (path[:3] == "../" || (len(path) > 1 && path[:2] == "./"))
}

// Lexically joins a base directory with a relative path into scratch,
// resolving dot segments without touching the filesystem. Returns the
// normalized length, or -1 when the path escapes, is absolute, or overflows.
@(private="package", require_results)
package_join_normalize :: proc(base, rel: string, scratch: []u8) -> int {
	if len(rel) > 0 && rel[0] == '/' {
		return -1
	}
	parts := [?]string{base, rel}
	n := 0
	for part in parts {
		i := 0
		for i <= len(part) {
			j := i
			for j < len(part) && part[j] != '/' {
				j += 1
			}
			segment := part[i:j]
			if segment == "" || segment == "." {
				// drop
			} else if segment == ".." {
				if n == 0 {
					return -1
				}
				n -= 1
				for n > 0 && scratch[n - 1] != '/' {
					n -= 1
				}
			} else {
				if n + len(segment) + 1 > len(scratch) {
					return -1
				}
				copy(scratch[n:], segment)
				n += len(segment)
				scratch[n] = '/'
				n += 1
			}
			i = j + 1
		}
	}
	if n > 0 {
		n -= 1
	}
	return n
}

// Resolves one import to a supplied file index, or -1 for external paths.
// Only explicitly relative paths resolve; matching is byte equality over
// lexically normalized directories, with the lowest-index file of a
// directory as its representative.
@(private="package", require_results)
package_resolve :: proc(state: ^Package_State, importer: int, path: string, scratch: []u8) -> int {
	if !package_is_relative(path) {
		return -1
	}
	n := package_join_normalize(package_dir_of(state.files[importer].path), path, scratch)
	if n < 0 {
		return -1
	}
	target := string(scratch[:n])
	best := -1
	for file, i in state.files {
		if package_dir_of(file.path) != target {
			continue
		}
		best = i
		break
	}
	return best
}

// Builds internal import edges in import order. Unresolvable paths stay
// external without findings; existence and loading belong to platform I/O.
@(private="package")
package_build_edges :: proc(state: ^Package_State, scratch: []u8) {
	for imp, i in state.imports[:state.import_count] {
		if state.stop {
			return
		}
		to := package_resolve(state, imp.file, imp.path, scratch)
		if to < 0 {
			continue
		}
		if state.edge_count >= len(state.edges) {
			state.stop = true
			state.result.capacity_exceeded = true
			return
		}
		state.edges[state.edge_count] = Package_Edge{imp.file, to, i}
		state.edge_count += 1
		state.result.edges += 1
	}
}

// Seeks a closed walk from one file back to itself through import edges in
// source order, using an explicit stack over caller trail storage. Reports
// the first closing import; files off every cycle find nothing.
@(private="package")
package_seek_cycle :: proc(state: ^Package_State, start: int) {
	files := len(state.files)
	parent := state.trail[:files]
	stack := state.trail[files:2 * files]
	for i in 0..<files {
		parent[i] = -1
	}
	depth := 0
	stack[0] = start
	parent[start] = start
	depth = 1
	for depth > 0 {
		top := stack[depth - 1]
		advanced := false
		for edge in state.edges[:state.edge_count] {
			if edge.from_file != top {
				continue
			}
			if edge.to_file == start {
				imp := state.imports[edge.import_index]
				package_emit(state, imp.path_span, "PKG004", "Cyclic importation through this path.", "Restructure the imports to remove the cycle.")
				return
			}
			if parent[edge.to_file] != -1 {
				continue
			}
			parent[edge.to_file] = top
			stack[depth] = edge.to_file
			depth += 1
			advanced = true
			break
		}
		if !advanced {
			depth -= 1
		}
	}
}

// Reports one cycle per participating file in index order. Shared edges may
// close several files' walks; each report names its own closing import.
@(private="package")
package_check_cycles :: proc(state: ^Package_State) {
	if len(state.trail) < 2 * len(state.files) {
		if len(state.files) > 0 {
			state.stop = true
			state.result.capacity_exceeded = true
		}
		return
	}
	for f in 0..<len(state.files) {
		if state.stop {
			return
		}
		package_seek_cycle(state, f)
	}
}

// Assembles owned package inputs from caller-supplied files. Snapshots,
// token streams, and file-tree nodes stay caller-owned and live for the call;
// decoded paths borrow the text pool, while names and aliases borrow
// snapshot text. Imports, edges, messages, pools, and trail are all caller
// bounds; exhausting any of them fails the composition without hiding
// collected findings. No allocation, no I/O, no filesystem access, and no
// semantic decisions: lookup here is pure string matching.
@(require_results)
assemble_package :: proc(files: []Package_File, imports: []Package_Import, edges: []Package_Edge, messages: []diagnostic.Message, text_pool: []u8, trail: []int, path_scratch: []u8) -> Package_Result {
	state := Package_State{files = files, imports = imports, edges = edges, messages = messages, pool = text_pool, trail = trail}
	state.result.files = len(files)
	for file in files {
		if file.upstream_has_errors || file.outline.has_errors {
			state.result.has_errors = true
		}
		state.result.diagnostics += file.outline.diagnostic_count
	}
	for file, i in files {
		if state.stop {
			break
		}
		name, span, ok := package_clause_name(file)
		if !ok || name == "" {
			continue
		}
		if i == 0 {
			state.result.name = name
		}
		// Consistency is per directory: the first file of each directory
		// establishes the expected clause, mirroring the reference which
		// names the directory's package in its mismatch diagnostic.
		for other in files[:i] {
			if state.stop {
				break
			}
			if package_dir_of(other.path) != package_dir_of(file.path) {
				continue
			}
			other_name, _, other_ok := package_clause_name(other)
			if !other_ok || other_name == "" {
				continue
			}
			if name != other_name {
				package_emit(&state, span, "PKG001", "Different package name in this file.", "Give every file in the directory the same package clause.")
			}
			break
		}
	}
	for f in 0..<len(files) {
		if state.stop {
			break
		}
		start := state.import_count
		package_collect_file(&state, f)
		package_check_duplicates(&state, start, state.import_count)
	}
	if !state.stop {
		package_build_edges(&state, path_scratch)
	}
	if !state.stop {
		package_check_cycles(&state)
	}
	state.result.imports = state.import_count
	state.result.edges = state.edge_count
	return state.result
}
