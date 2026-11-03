package driver

import "../diagnostic"
import "../source"

// Import search-path resolution maps assembled import spellings to directory
// identities without touching the filesystem. Relative spellings resolve
// against the importing package's canonical root; `collection:rest`
// spellings resolve against the configured collection directory. Existence
// is never claimed here: the driver proves it later by discovering the
// resolved directory, which reports the reference's missing-path failure.
// The rules below come from reference probes against
// `dev-2026-10-nightly:84bc3fc`, with the reference message recorded for
// each failure: absolute paths fail as `Invalid import path: '<full>'`,
// empty/colon/absolute rests fail as `Invalid import path: '<rest>'`, and
// unconfigured collections fail as `Unknown library collection: '<name>'`.
// A bare `C:foo` therefore takes the collection route, exactly as observed.
// Default import names derive from the last path segment, never from the
// target's package clause. Visibility stays out of resolution: `@(private)`
// is enforced where selectors are checked, not where imports resolve.

Search_Collection :: struct {
	name: string,
	dir:  string,
}

Search_Kind :: enum {
	Invalid,
	Missing_Collection,
	Unknown_Collection,
	Relative,
	Collection,
}

Search_Resolution :: struct {
	import_index: int,
	kind:         Search_Kind,
	identity:     string,
	name:         string,
	invalid_path: string,
}

Search_Summary :: struct {
	resolved:          int,
	unresolved:        int,
	diagnostics:       int,
	has_errors:        bool,
	capacity_exceeded: bool,
}

@(private="package")
Search_State :: struct {
	imports:          []Package_Import,
	import_count:     int,
	messages:         []diagnostic.Message,
	message_count:    int,
	resolutions:      []Search_Resolution,
	resolution_count: int,
	pool:             []u8,
	pool_used:        int,
	summary:          Search_Summary,
	stop:             bool,
}

// Resolves every assembled import in order. `root` is the importing
// package's canonical identity shared by all its files; it must be
// non-empty, and an empty root fails every relative import closed with a
// finding rather than resolving silently. Resolutions borrow the caller
// pool for identities and borrow alias or identity bytes for names, so
// cleanup is caller buffer reuse. Findings join the shared package message
// stream with the import's own span.
resolve_imports :: proc(
	imports: []Package_Import,
	import_count: int,
	root: string,
	collections: []Search_Collection,
	resolutions: []Search_Resolution,
	messages: []diagnostic.Message,
	pool: []u8,
) -> Search_Summary {
	state := Search_State{
		imports      = imports,
		import_count = import_count,
		messages     = messages,
		resolutions  = resolutions,
		pool         = pool,
	}
	count := import_count
	if count > len(imports) {
		count = len(imports)
	}
	if count > len(resolutions) {
		count = len(resolutions)
		state.stop = true
		state.summary.capacity_exceeded = true
	}
	for i in 0..<count {
		if state.stop {
			break
		}
		search_resolve_one(&state, root, collections, i)
	}
	return state.summary
}

@(private="package")
search_resolve_one :: proc(state: ^Search_State, root: string, collections: []Search_Collection, index: int) {
	imp := state.imports[index]
	slot := &state.resolutions[state.resolution_count]
	slot.import_index = index
	slot.invalid_path = imp.path
	if imp.path == "" || search_is_absolute(imp.path) {
		slot.kind = .Invalid
		search_emit(state, imp.path_span, "PKG009", "This import path is absolute.", "Use a relative path or a 'collection:rest' path.")
		state.resolution_count += 1
		state.summary.unresolved += 1
		return
	}
	base := root
	rest := imp.path
	kind := Search_Kind.Relative
	if head, tail, has_collection := search_split_collection(imp.path); has_collection {
		if head == "" {
			slot.kind = .Missing_Collection
			search_emit(state, imp.path_span, "PKG008", "Expected a collection name.", "Write a collection name before ':'.")
			state.resolution_count += 1
			state.summary.unresolved += 1
			return
		}
		if !search_rest_valid(tail) {
			slot.kind = .Invalid
			slot.invalid_path = tail
			search_emit(state, imp.path_span, "PKG009", "This collection rest is not a relative path.", "Write the rest as a relative path without ':' or a leading separator.")
			state.resolution_count += 1
			state.summary.unresolved += 1
			return
		}
		collection, found := search_find_collection(collections, head)
		if !found {
			slot.kind = .Unknown_Collection
			search_emit(state, imp.path_span, "PKG008", "This import names an unconfigured collection.", "Configure a directory for this collection before resolving imports.")
			state.resolution_count += 1
			state.summary.unresolved += 1
			return
		}
		if collection.dir == "" {
			slot.kind = .Invalid
			search_emit(state, imp.path_span, "PKG009", "This collection has no directory.", "Configure a directory for this collection before resolving imports.")
			state.resolution_count += 1
			state.summary.unresolved += 1
			return
		}
		base = collection.dir
		rest = tail
		kind = .Collection
	} else if !search_rest_valid(rest) {
		slot.kind = .Invalid
		search_emit(state, imp.path_span, "PKG009", "This import path contains invalid characters.", "Use a valid relative import path.")
		state.resolution_count += 1
		state.summary.unresolved += 1
		return
	}
	if !search_is_clean_base(base) {
		slot.kind = .Invalid
		search_emit(state, imp.path_span, "PKG009", "This import has no absolute base to resolve against.", "Resolve imports against discovered absolute directories.")
		state.resolution_count += 1
		state.summary.unresolved += 1
		return
	}
	rest = search_nul_prefix(rest)
	identity, cleaned := search_join_clean(state.pool[state.pool_used:], base, rest)
	if !cleaned {
		slot.kind = .Invalid
		search_emit(state, imp.path_span, "PKG009", "This import escapes the filesystem root.", "Keep relative imports inside the filesystem.")
		state.resolution_count += 1
		state.summary.unresolved += 1
		return
	}
	state.pool_used += len(identity)
	slot.kind = kind
	slot.identity = identity
	if imp.has_alias {
		slot.name = imp.alias
	} else {
		slot.name = search_last_segment(identity)
	}
	state.resolution_count += 1
	state.summary.resolved += 1
}

@(private="package", require_results)
search_nul_prefix :: proc(text: string) -> string {
	for byte, i in text {
		if byte == 0 {return text[:i]}
	}
	return text
}

@(private="package")
search_emit :: proc(state: ^Search_State, primary: source.Span, code, message, help: string) {
	if state.stop {
		return
	}
	if state.message_count >= len(state.messages) {
		state.stop = true
		state.summary.capacity_exceeded = true
		return
	}
	state.messages[state.message_count] = diagnostic.Message{code = code, severity = .Error, primary = primary, message = message, help = help}
	state.message_count += 1
	state.summary.diagnostics += 1
	state.summary.has_errors = true
}

@(private="package", require_results)
search_is_absolute :: proc(path: string) -> bool {
	if len(path) == 0 {
		return false
	}
	if path[0] == '/' || path[0] == '\\' {
		return true
	}
	if len(path) >= 3 && search_is_letter(path[0]) && path[1] == ':' && (path[2] == '/' || path[2] == '\\') {
		return true
	}
	return false
}

@(private="package", require_results)
search_is_letter :: proc(c: u8) -> bool {
	return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
}

// Bases are canonical discovered identities: forward separators with a
// leading `/` or a drive-qualified `X:/` prefix. Anything else is a
// misconfigured base, never something resolution repairs.
@(private="package", require_results)
search_is_clean_base :: proc(base: string) -> bool {
	if len(base) == 0 {
		return false
	}
	if base[0] == '/' {
		return true
	}
	if len(base) >= 3 && search_is_letter(base[0]) && base[1] == ':' && base[2] == '/' {
		return true
	}
	return false
}

@(private="package", require_results)
search_split_collection :: proc(path: string) -> (head, tail: string, ok: bool) {
	for i in 0..<len(path) {
		if path[i] == ':' {
			return path[:i], path[i + 1:], true
		}
	}
	return "", "", false
}

@(private="package", require_results)
search_rest_valid :: proc(rest: string) -> bool {
	if len(rest) == 0 || search_is_absolute(rest) {
		return false
	}
	for i in 0..<len(rest) {
		switch rest[i] {
		case ':', '\\', '\t', '\n', '\v', '\f', '\r',
		     '!', '"', '#', '$', '%', '&', '\'', '(', ')', '*', ',', ';',
		     '<', '=', '>', '?', '[', ']', '^', '`', '{', '|', '}':
			return false
		}
	}
	return true
}

@(private="package", require_results)
search_find_collection :: proc(collections: []Search_Collection, name: string) -> (Search_Collection, bool) {
	for collection in collections {
		if collection.name == name {
			return collection, true
		}
	}
	return {}, false
}

@(private="package", require_results)
search_last_segment :: proc(identity: string) -> string {
	start := 0
	for i in 0..<len(identity) {
		if identity[i] == '/' {
			start = i + 1
		}
	}
	return identity[start:]
}

// Joins an absolute base with a relative rest and cleans `.`/`..`
// lexically into the caller scratch, collapsing duplicate separators and
// dropping any trailing separator. Climbing past the filesystem root fails
// closed. Backslashes are opaque bytes, never separators: separator policy
// inside spellings is unprobed reference behavior and stays out of
// resolution.
@(private="package", require_results)
search_join_clean :: proc(scratch: []u8, base, rest: string) -> (string, bool) {
	if len(base) + 1 + len(rest) > len(scratch) {
		return "", false
	}
	copy(scratch, base)
	at := len(base)
	scratch[at] = '/'
	at += 1
	copy(scratch[at:], rest)
	at += len(rest)
	anchor := 1
	if len(base) >= 3 && search_is_letter(base[0]) && base[1] == ':' && base[2] == '/' {
		anchor = 3
	}
	out := anchor
	i := anchor
	for i <= at {
		j := i
		for j < at && scratch[j] != '/' {
			j += 1
		}
		length := j - i
		if length == 0 || (length == 1 && scratch[i] == '.') {
			// Skip.
		} else if length == 2 && scratch[i] == '.' && scratch[i + 1] == '.' {
			if out == anchor {
				return "", false
			}
			k := out - 1
			for k > anchor && scratch[k - 1] != '/' {
				k -= 1
			}
			out = k - 1 if k > anchor else anchor
		} else {
			if out != anchor {
				scratch[out] = '/'
				out += 1
			}
			copy(scratch[out:], scratch[i:j])
			out += length
		}
		i = j + 1
	}
	return string(scratch[:out]), true
}
