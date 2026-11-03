package parser

import "core:mem"

import "../diagnostic"
import "../source"

Import_Path_Error :: enum {None, Invalid, Missing_Collection}

@(private="package", require_results)
import_path_space :: proc "contextless" (byte: u8) -> bool {
	return byte == ' ' || byte == '\t' || byte == '\n' || byte == '\r'
}

@(private="package", require_results)
import_path_absolute :: proc "contextless" (path: string) -> bool {
	return len(path) > 0 && path[0] == '/' ||
	       len(path) > 2 && (path[0] >= 'a' && path[0] <= 'z' || path[0] >= 'A' && path[0] <= 'Z') &&
	       path[1] == ':' && (path[2] == '/' || path[2] == '\\')
}

@(private="package", require_results)
import_path_valid :: proc "contextless" (path: string) -> bool {
	if len(path) == 0 {return false}
	i := 0
	for i < len(path) {
		b := path[i]
		if b < 0x80 {
			switch b {
			case '"', '\'', '`', '\t', '\r', '\n', '\v', '\f', '\\',
			     '!', '$', '%', '^', '&', '*', '(', ')', '=', '[', ']', '{', '}',
			     ';', ':', '#', '|', ',', '<', '>', '?':
				return false
			}
			i += 1
			continue
		}
		width := 0
		if b >= 0xc2 && b <= 0xdf {width = 2}
		if b >= 0xe0 && b <= 0xef {width = 3}
		if b >= 0xf0 && b <= 0xf4 {width = 4}
		if width == 0 || width > len(path) - i {return false}
		for j in 1..<width {
			if path[i + j] < 0x80 || path[i + j] > 0xbf {return false}
		}
		if width == 3 && (b == 0xe0 && path[i + 1] < 0xa0 || b == 0xed && path[i + 1] >= 0xa0) {return false}
		if width == 4 && (b == 0xf0 && path[i + 1] < 0x90 || b == 0xf4 && path[i + 1] >= 0x90) {return false}
		if i > 0 && width == 3 && b == 0xef && path[i + 1] == 0xbb && path[i + 2] == 0xbf {return false}
		i += width
	}
	return true
}

@(require_results)
normalize_import_path :: proc "contextless" (path: string) -> (normalized, invalid: string, error: Import_Path_Error) {
	start, end := 0, len(path)
	for start < end && import_path_space(path[start]) {start += 1}
	for end > start && import_path_space(path[end - 1]) {end -= 1}
	normalized = path[start:end]
	if import_path_absolute(normalized) {return normalized, normalized, .Invalid}
	colon := -1
	for byte, i in normalized {
		if byte == ':' {colon = i; break}
	}
	if colon == 0 {return normalized, "", .Missing_Collection}
	relative := normalized
	if colon > 0 {relative = normalized[colon + 1:]}
	if import_path_absolute(relative) || !import_path_valid(relative) {return normalized, relative, .Invalid}
	return normalized, "", .None
}

@(private="package")
descent_import_path :: proc(state: ^Descent, start, end, path_position: int, has_path, deferred: bool) {
	if state.decode_text == nil {return}
	path := ""
	decoded: []u8
	defer if decoded != nil {delete(decoded, state.allocator)}
	if has_path {
		origin := int(state.tokens[path_position].origin)
		count, ok := state.decode_text(state.snapshot, state.raw[origin], nil)
		if ok && count >= 0 {
			if count > 0 {
				allocation_error: mem.Allocator_Error
				decoded, allocation_error = make([]u8, count, state.allocator)
				if allocation_error != nil || len(decoded) != count {state.allocation_failed = true; return}
			}
			actual, decoded_ok := state.decode_text(state.snapshot, state.raw[origin], decoded)
			if decoded_ok && actual == count {path = string(decoded)} else {path = descent_spelling(state, path_position)}
		} else {
			path = descent_spelling(state, path_position)
		}
	} else {
		kind := state.tokens[path_position].kind
		if kind != .Integer && kind != .Float && kind != .Imaginary && kind != .Rune {
			token := state.tokens[path_position]
			point := source.Span{token.span.file, token.span.start, token.span.start}
			descent_message(state, point, []string{"Syntax Error: Invalid token literal"}, deferred = deferred)
		}
	}
	normalized, invalid, path_error := normalize_import_path(path)
	if path_error == .None {
		if !deferred && state.import_finding != nil {
			deprecated := false
			if len(normalized) > len("core:") && normalized[:len("core:")] == "core:" {
				relative := normalized[len("core:"):]
				for prefix in ([?]string{"runtime", "intrinsics", "builtin"}) {
					if len(relative) >= len(prefix) && relative[:len(prefix)] == prefix {deprecated = true; break}
				}
				if deprecated {
					span := state.tokens[start].span
					if state.options.vet_deprecated {span.end = state.tokens[path_position].span.end} else {span.end = span.start}
					prefix := "Syntax Error: import \"core:" if state.options.vet_deprecated else "Syntax Warning: import \"core:"
					parts := [?]string{prefix, relative, "\" has been deprecated in favour of \"base:", relative, "\""}
					severity := diagnostic.Severity.Error if state.options.vet_deprecated else diagnostic.Severity.Warning
					descent_message(state, span, parts[:], severity)
					if state.last_published {state.messages[state.message_count - 1].code = "PKGDEPRECATED"}
					if state.options.vet_deprecated {return}
				}
			}
			finding, found, failed := state.import_finding(state.import_context, normalized, state.tokens[start].span, state.tokens[path_position].span)
			if failed {state.allocation_failed = true; return}
			if found {
				parts := [?]string{finding.message}
				descent_message(state, finding.primary, parts[:])
				if state.last_published {state.messages[state.message_count - 1].code = finding.code}
			}
		}
		return
	}
	span := state.tokens[start].span
	if end > start {span.end = state.tokens[end - 1].span.end}
	if !has_path {
		token := state.tokens[path_position]
		span.end = token.span.end
		if token.synthetic {
			view, error := source.view(state.snapshot)
			if error == .None && token.span.start < u64(len(view.text)) && view.text[int(token.span.start)] == '\n' {
				span.end = token.span.start + 1
			} else {
				span.end = span.start
			}
		}
	}
	if path_error == .Missing_Collection {
		parts := [?]string{"Syntax Error: Expected a collection name"}
		descent_message(state, span, parts[:], deferred = deferred)
	} else {
		for i in 0..<len(invalid) {
			if invalid[i] == 0 {invalid = invalid[:i]; break}
		}
		parts := [?]string{"Syntax Error: Invalid import path: '", invalid, "'"}
		descent_message(state, span, parts[:], deferred = deferred)
	}
}
