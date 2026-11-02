package driver

import "../source"
import "../syntax"
import "../diagnostic"

// File and build-tag selection evaluates `#+build` constraints against an
// injected target configuration without touching the filesystem. One tag
// line holds comma-separated alternatives whose space-separated words must
// all hold; every line must hold. Words prefixed with `!` negate, and a line
// without words holds. A word holds when it names the configured operating
// system or architecture, except `ignore`, which never holds. Words outside
// the measured set and the configured names are hard errors, mirroring the
// reference; malformed lines are hard errors too. Files without build lines
// are selected, excluded files vanish silently, and non-build tags never
// select, except tags beginning with `ignore`, which exclude the file.
// The known word set below was measured from the reference nightly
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

@(private="package", require_results)
filename_target_kind :: proc(word: string) -> int {
	switch word {
	case "windows", "linux", "darwin", "freebsd", "openbsd", "netbsd", "freestanding", "js", "wasi", "orca":
		return 1
	case "amd64", "i386", "arm32", "arm64", "wasm32", "wasm64p32", "riscv64":
		return 2
	}
	return 0
}

@(require_results)
select_source_filename :: proc(name, suffix: string, config: Build_Config) -> bool {
	if suffix == "" || !has_suffix(name, suffix) {
		return false
	}
	if len(name) > len(suffix) && name[0] == '.' {
		return false
	}
	base := name[:len(name) - len(suffix)]
	last := -1
	for i in 0..<len(base) {
		if base[i] == '_' {last = i}
	}
	if last < 0 {return true}
	word := base[last + 1:]
	kind := filename_target_kind(word)
	if kind == 0 {return true}
	if kind == 1 && word != config.os || kind == 2 && word != config.arch {
		return false
	}
	previous := -1
	for i in 0..<last {
		if base[i] == '_' {previous = i}
	}
	if previous < 0 {return true}
	word = base[previous + 1:last]
	previous_kind := filename_target_kind(word)
	if previous_kind == kind {return true}
	if previous_kind == 1 {return word == config.os}
	if previous_kind == 2 {return word == config.arch}
	return true
}

@(private="package")
Selection_State :: struct {
	config:     Build_Config,
	selections: []File_Selection,
	messages:   []diagnostic.Message,
	text_pool:  []u8,
	text_used:  int,
	result:     Selection_Result,
	message_count: int,
	stop:       bool,
}

@(private="package", require_results)
tag_has_prefix :: proc(text, prefix: string) -> bool {
	return len(text) >= len(prefix) && text[:len(prefix)] == prefix
}

@(private="package")
selection_emit_parts :: proc(state: ^Selection_State, primary: source.Span, code: string, parts: []string) {
	start := state.text_used
	for part in parts {
		if len(part) > len(state.text_pool) - state.text_used {
			state.stop = true
			state.result.capacity_exceeded = true
			return
		}
		copy(state.text_pool[state.text_used:], part)
		state.text_used += len(part)
	}
	selection_emit(state, primary, code, string(state.text_pool[start:state.text_used]), "")
}

@(private="package", require_results)
build_word_known :: proc(config: Build_Config, word: string) -> bool {
	known := [?]string{
		"windows", "linux", "darwin", "freebsd", "openbsd", "netbsd",
		"amd64", "arm32", "arm64", "i386", "wasm32", "wasm64p32", "riscv64",
		"freestanding", "ignore", "js", "wasi", "orca", "bedrock",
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

// Evaluates comma-separated alternatives, each containing at most one
// operating-system word and one architecture word.
@(private="package")
selection_eval_line :: proc(state: ^Selection_State, tag_span: source.Span, body_offset: int, line: string) -> bool {
	holds := false
	if tag_trim(line) == "" {return true}
	i := 0
	for i < len(line) {
		j := i
		for j < len(line) && line[j] != ',' {
			j += 1
		}
		raw := line[i:j]
		base := body_offset + i
		i = j + 1
		group_holds := true
		os_seen, arch_seen := false, false
		k := 0
		for k < len(raw) {
			for k < len(raw) && (raw[k] == ' ' || raw[k] == '\t' || raw[k] == '\r') {k += 1}
			if k == len(raw) {break}
			start := k
			for k < len(raw) && raw[k] != ' ' && raw[k] != '\t' && raw[k] != '\r' {k += 1}
			element := raw[start:k]
			word_offset := base + start
			negated := false
			word := element
			if word[0] == '!' {
				negated = true
				word = word[1:]
				word_offset += 1
				if word == "" {
					selection_emit(state, tag_word_span(tag_span, base + start, len(element)), "PKG007", "Expected a build platform after '!'.", "Write the platform name directly after '!'.")
					return false
				}
			}
			if !build_word_known(state.config, word) {
				selection_emit(state, tag_word_span(tag_span, word_offset, len(word)), "PKG006", "Invalid build tag platform.", "Use a target operating system, architecture, 'freestanding', or 'ignore'.")
				return false
			}
			if word == "ignore" {group_holds = false; continue}
			if word == "bedrock" {group_holds = negated; continue}
			kind := filename_target_kind(word)
			if kind == 1 && os_seen || kind == 2 && arch_seen {
				selection_emit(state, tag_word_span(tag_span, word_offset, len(word)), "PKG007", "Build tag words must be separated by commas.", "Join alternatives with ',' instead of spaces.")
				return false
			}
			if kind == 1 {os_seen = true}
			if kind == 2 {arch_seen = true}
			value := word == state.config.os || word == state.config.arch
			if negated {value = !value}
			group_holds = group_holds && value
		}
		holds = holds || group_holds
	}
	return holds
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
		if node.kind == .Package_Clause {break}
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
		body = tag_trim(body)
		if tag_has_prefix(body, "ignore") || tag_has_prefix(body, "test") {
			selection.selected = false
			return
		}
		if tag_has_prefix(body, "private") || tag_has_prefix(body, "vet") || tag_has_prefix(body, "feature") || body == "no-instrumentation" {
			continue
		}
		name, rest := tag_split(body)
		name_offset := len(text) - len(body)
		if name != "build" {
			point := source.Span{span.file, span.start, span.start}
			selection_emit_parts(state, point, "PKG008", []string{"Syntax Error: Unknown tag '", body, "'"})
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
select_package_files :: proc(files: []Package_File, config: Build_Config, selections: []File_Selection, messages: []diagnostic.Message, text_pool: []u8 = nil) -> Selection_Result {
	state := Selection_State{config = config, selections = selections, messages = messages, text_pool = text_pool}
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
