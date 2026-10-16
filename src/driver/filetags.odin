package driver

import "../source"
import "../syntax"
import "../diagnostic"

// File and build-tag selection evaluates `#+build` constraints against an
// injected target configuration without touching the filesystem. One tag
// line holds comma-separated words that OR together; every line must hold.
// Words prefixed with `!` negate, empty words are skipped, and a line
// without words holds. A word holds when it names the configured operating
// system or architecture, except `ignore`, which never holds. Words outside
// the measured set and the configured names are hard errors, mirroring the
// reference; malformed lines are hard errors too. Files without build lines
// are selected, excluded files vanish silently, and non-build tags never
// select. The known word set below was measured from the reference nightly
// named in the package-input notes and must be re-measured when the
// reference vocabulary changes.

Build_Config :: struct {
	os:   string,
	arch: string,
}

File_Selection :: struct {
	selected:    bool,
	build_lines: int,
	failed_line: int,
}

Selection_Result :: struct {
	files:             int,
	selected:          int,
	excluded:          int,
	diagnostics:       int,
	has_errors:        bool,
	capacity_exceeded: bool,
}

@(private="package")
Selection_State :: struct {
	config:     Build_Config,
	selections: []File_Selection,
	messages:   []diagnostic.Message,
	result:     Selection_Result,
	message_count: int,
	stop:       bool,
}

@(private="package", require_results)
build_word_known :: proc(config: Build_Config, word: string) -> bool {
	known := [?]string{
		"windows", "linux", "darwin", "freebsd", "openbsd", "netbsd",
		"amd64", "arm64", "i386", "wasm32", "riscv64",
		"freestanding", "ignore", "js", "wasi",
	}
	for candidate in known {
		if word == candidate {
			return true
		}
	}
	return word == config.os || word == config.arch
}

@(private="package")
selection_emit :: proc(state: ^Selection_State, primary: source.Span, code, message, help: string) {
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
tag_text_range :: proc(file: Package_File, node: syntax.Node) -> (string, source.Span, bool) {
	if int(node.tokens.end) - int(node.tokens.start) != 1 {
		return "", {}, false
	}
	token_index := int(node.tokens.start)
	if token_index >= len(file.tokens) {
		return "", {}, false
	}
	origin := int(file.tokens[token_index].origin)
	if origin >= len(file.raw) {
		return "", {}, false
	}
	view, view_error := source.view(file.snapshot)
	if view_error != .None {
		return "", {}, false
	}
	span := file.raw[origin].span
	if span.end > u64(len(view.text)) {
		return "", {}, false
	}
	return view.text[span.start:span.end], span, true
}

// Splits one tag body into its name and constraint text. The body starts
// just after the '#+' prefix.
@(private="package", require_results)
tag_split :: proc(body: string) -> (name, rest: string) {
	for i in 0..<len(body) {
		if body[i] == ' ' || body[i] == '\t' || body[i] == '\r' {
			return body[:i], body[i + 1:]
		}
	}
	return body, ""
}

@(private="package", require_results)
tag_word_span :: proc(tag_span: source.Span, offset, length: int) -> source.Span {
	start := tag_span.start + u64(offset)
	return source.Span{tag_span.file, start, start + u64(length)}
}

@(private="package", require_results)
tag_trim :: proc(text: string) -> string {
	start := 0
	for start < len(text) && (text[start] == ' ' || text[start] == '\t' || text[start] == '\r') {
		start += 1
	}
	end := len(text)
	for end > start && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r') {
		end -= 1
	}
	return text[start:end]
}

// Evaluates one comma-separated build line. Empty elements are skipped,
// matching the reference's tolerance for doubled and trailing commas.
// Elements containing whitespace missed their comma, and a detached '!'
// names nothing: both are hard errors that fail the line closed.
@(private="package")
selection_eval_line :: proc(state: ^Selection_State, tag_span: source.Span, body_offset: int, line: string) -> bool {
	holds := false
	seen := false
	i := 0
	for i <= len(line) {
		j := i
		for j < len(line) && line[j] != ',' {
			j += 1
		}
		raw := line[i:j]
		lead := 0
		for lead < len(raw) && (raw[lead] == ' ' || raw[lead] == '\t' || raw[lead] == '\r') {
			lead += 1
		}
		element := tag_trim(raw)
		base := body_offset + i + lead
		i = j + 1
		if element == "" {
			continue
		}
		seen = true
		for k in 0..<len(element) {
			if element[k] == ' ' || element[k] == '\t' || element[k] == '\r' {
				selection_emit(state, tag_word_span(tag_span, base, len(element)), "PKG007", "Build tag words must be separated by commas.", "Join alternatives with ',' instead of spaces.")
				return false
			}
		}
		negated := false
		word := element
		word_offset := base
		if len(word) > 0 && word[0] == '!' {
			negated = true
			word = word[1:]
			word_offset += 1
			if word == "" {
				selection_emit(state, tag_word_span(tag_span, base, len(element)), "PKG007", "Expected a build platform after '!'.", "Write the platform name directly after '!'.")
				return false
			}
		}
		if !build_word_known(state.config, word) {
			selection_emit(state, tag_word_span(tag_span, word_offset, len(word)), "PKG006", "Invalid build tag platform.", "Use a target operating system, architecture, 'freestanding', or 'ignore'.")
			return false
		}
		// `ignore` never holds, even negated: the reference excludes
		// `#+build !ignore` while still including `ignore, windows`.
		value := false
		if word != "ignore" {
			value = word == state.config.os || word == state.config.arch
			if negated {
				value = !value
			}
		}
		holds = holds || value
	}
	return holds || !seen
}

// Selects one file across its build lines, recording the first failing
// line. Files without build lines are selected; excluded files produce no
// diagnostic, matching the reference's silent exclusion.
@(private="package")
selection_eval_file :: proc(state: ^Selection_State, file: Package_File, index: int) {
	selection := &state.selections[index]
	selection.selected = true
	selection.failed_line = -1
	nodes := file.nodes[:file.outline.node_count]
	for node in nodes {
		if state.stop {
			return
		}
		if node.kind != .File_Tag {
			continue
		}
		text, span, ok := tag_text_range(file, node)
		if !ok {
			continue
		}
		body := text
		if len(body) >= 2 && body[:2] == "#+" {
			body = body[2:]
		}
		name, rest := tag_split(body)
		name_offset := len(text) - len(body)
		if name == "" {
			selection_emit(state, span, "PKG007", "This file tag has no name.", "Write a tag name after '#+', such as 'build'.")
			selection.selected = false
			return
		}
		if name != "build" {
			continue
		}
		line_index := selection.build_lines
		selection.build_lines += 1
		if !selection_eval_line(state, span, name_offset + len(name) + 1, rest) {
			selection.selected = false
			if selection.failed_line < 0 {
				selection.failed_line = line_index
			}
			return
		}
	}
}

// Selects caller-supplied files against an injected target configuration.
// Names and tag text borrow snapshot bytes; selections and findings use
// caller arrays whose exhaustion fails the composition without hiding
// collected findings. No allocation, no I/O, and no semantic decisions.
@(require_results)
select_package_files :: proc(files: []Package_File, config: Build_Config, selections: []File_Selection, messages: []diagnostic.Message) -> Selection_Result {
	state := Selection_State{config = config, selections = selections, messages = messages}
	state.result.files = len(files)
	for file, i in files {
		if state.stop {
			break
		}
		if i >= len(selections) {
			state.stop = true
			state.result.capacity_exceeded = true
			break
		}
		if file.upstream_has_errors || file.outline.has_errors {
			state.result.has_errors = true
		}
		selection_eval_file(&state, file, i)
		if state.selections[i].selected {
			state.result.selected += 1
		} else {
			state.result.excluded += 1
		}
	}
	return state.result
}
