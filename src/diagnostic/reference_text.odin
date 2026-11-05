package diagnostic

import "../source"
import "core:unicode/utf8"

@(require_results)
reference_offset :: proc(text: string, message: Message) -> u64 {
	if message.code == "PAR150" {return message.primary.end}
	offset := message.primary.start
	if (message.code == "LEX001" || message.code == "LEX003" || message.code == "LEX004" ||
	    message.code == "LEX005" || message.code == "LEX006" || message.code == "LEX007" ||
	    message.code == "LEX008" || message.code == "LEX011") && offset < u64(len(text)) {
		_, width := utf8.decode_rune(text[int(offset):])
		offset += u64(width)
	}
	return offset
}

@(require_results)
reference_position :: proc(snapshot: source.Snapshot, message: Message) -> (source.Position, source.Error) {
	span_error := source.validate_span(snapshot, message.primary)
	if span_error != .None {return {}, span_error}
	start, start_error := source.locate(snapshot, message.primary.start)
	if start_error != .None {return {}, start_error}
	if message.code != "PAR150" {
		start.column = reference_column(message, start.column)
		return start, .None
	}
	end, end_error := source.locate(snapshot, message.primary.end)
	if end_error != .None {return {}, end_error}
	if start.line == end.line {
		end.column = start.column + end.byte_column - start.byte_column
	} else {
		end.column = end.byte_column
	}
	return end, .None
}

@(require_results)
reference_column :: proc(message: Message, column: u64) -> u64 {
	if message.code == "LEX001" || message.code == "LEX002" || message.code == "LEX003" {
		return max(column, 2) - 1
	}
	if message.code == "PAR148" && message.primary.start > 0 {return column - 1}
	return column
}

@(private="package")
reference_name :: proc(writer: ^Writer, name: string) {
	for i in 0..<len(name) {
		write_text(writer, "/" if name[i] == '\\' else name[i:i + 1])
	}
}

@(private="package")
reference_grapheme_width :: proc(text: string) -> int {
	r, _ := utf8.decode_rune(text)
	return utf8.normalized_east_asian_width(r)
}

@(private="package")
reference_excerpt :: proc(writer: ^Writer, text: string, byte_offset, span_bytes: int, multiline, caret_only: bool) {
	count, total_width := 0, 0
	it := utf8.decode_grapheme_iterator_make(text)
	for cluster, _ in utf8.decode_grapheme_iterate(&it) {
		count += 1
		total_width += reference_grapheme_width(cluster)
	}
	target := count
	target_width := 0
	width := 0
	index := 0
	it = utf8.decode_grapheme_iterator_make(text)
	for cluster, grapheme in utf8.decode_grapheme_iterate(&it) {
		if grapheme.byte_index == byte_offset {
			target, target_width = index, width
			break
		}
		width += reference_grapheme_width(cluster)
		index += 1
	}
	if target == count {target_width = total_width}

	open_byte, close_byte := 0, len(text)
	open_index := 0
	right_width := 0
	if total_width > 64 {
		index, width = 0, 0
		it = utf8.decode_grapheme_iterator_make(text)
		for cluster, grapheme in utf8.decode_grapheme_iterate(&it) {
			if index > 0 && index < target && target_width - width >= 8 {
				open_byte, open_index = grapheme.byte_index, index
			}
			if index >= target {
				right_width += reference_grapheme_width(cluster)
				if right_width >= 56 {
					close_byte = grapheme.byte_index
					break
				}
			}
			width += reference_grapheme_width(cluster)
			index += 1
		}
		if right_width < 56 {
			index, width = 0, 0
			it = utf8.decode_grapheme_iterator_make(text)
			for cluster, grapheme in utf8.decode_grapheme_iterate(&it) {
				if index > 0 && index < open_index && target_width - width + right_width >= 64 {
					open_byte = grapheme.byte_index
				}
				width += reference_grapheme_width(cluster)
				index += 1
			}
		}
	}
	if !caret_only {
		if open_byte > 0 {write_text(writer, "... ")}
		write_text(writer, text[open_byte:close_byte])
		if close_byte < len(text) || multiline {write_text(writer, " ...")}
		write_text(writer, " \n\t")
	}

	padding, span_width := 0, 0
	trailing := multiline
	index = 0
	it = utf8.decode_grapheme_iterator_make(text)
	for cluster, grapheme in utf8.decode_grapheme_iterate(&it) {
		if index < target && grapheme.byte_index >= open_byte {
			padding += reference_grapheme_width(cluster)
		} else if index >= target {
			if multiline {
				span_width += reference_grapheme_width(cluster)
			} else if grapheme.byte_index < byte_offset + span_bytes {
				if grapheme.byte_index >= close_byte {
					trailing = true
					break
				}
				span_width += reference_grapheme_width(cluster)
			}
		}
		index += 1
	}
	if open_byte > 0 {padding += 4}
	for _ in 0..<padding {write_text(writer, " ")}
	write_text(writer, "^")
	if span_width > 1 {
		for _ in 0..<span_width - 2 {write_text(writer, "~")}
		write_text(writer, "~ ..." if trailing else "^")
	}
	write_text(writer, " \n")
}

@(private="package")
write_reference_text :: proc(writer: ^Writer, message: Message, snapshot: source.Snapshot, eof_point, semantic_mode, unix_positions: bool) -> Render_Error {
	if !validate(message) {return .Invalid_Message}
	if semantic_mode && message.code != "PAR090" && message.code != "PAR091" &&
	   message.code != "SEM060" && message.code != "SEM061" &&
	   message.code != "SEM062" && message.code != "SEM063" &&
	   message.code != "SEM_NAMED_ASSIGNMENT" &&
	   message.code != "SEM_SCALAR_CAST" &&
	   message.code != "SEM_RECORD_ARGUMENT" &&
	   message.code != "SEM_SINGLE_ENUM_SWITCH" {
		if unix_positions {return .Invalid_Message}
		snapshots := [1]source.Snapshot{snapshot}
		return write_message(writer, message, snapshots[:])
	}
	if snapshot == nil {
		write_text(writer, message.message)
		write_text(writer, " \n")
		return writer.error
	}
	view, view_error := source.view(snapshot)
	position, position_error := reference_position(snapshot, message)
	end_position, end_error := source.locate(snapshot, message.primary.end)
	if message.code == "PAR150" {end_position = position}
	if view_error != .None || position_error != .None || end_error != .None || view.file != message.primary.file {
		return .Invalid_Source
	}
	reference_name(writer, view.name)
	write_text(writer, ":" if unix_positions else "(")
	write_number(writer, position.line)
	write_text(writer, ":")
	write_number(writer, position.column - 1 if eof_point else position.column)
	write_text(writer, ": " if unix_positions else ") ")
	if message.code == "SEM060" || message.code == "SEM061" ||
	   message.code == "SEM062" || message.code == "SEM063" ||
	   message.code == "SEM_NAMED_ASSIGNMENT" || message.code == "SEM_SCALAR_CAST" ||
	   message.code == "SEM_RECORD_ARGUMENT" {
		switch message.severity {
		case .Error: write_text(writer, "Error: ")
		case .Warning: write_text(writer, "Warning: ")
		case .Info: write_text(writer, "Info: ")
		}
		start := 0
		for i := 0; i <= len(message.message); i += 1 {
			if i < len(message.message) && message.message[i] != '\n' {continue}
			write_text(writer, message.message[start:i])
			write_text(writer, " \n")
			start = i + 1
		}
	} else {
		write_text(writer, message.message)
		write_text(writer, " \n")
	}
	if message.code == "SEM_SINGLE_ENUM_SWITCH" {return writer.error}
	if (message.code == "PAR090" || message.code == "PAR091") && message.severity == .Warning {
		if message.code == "PAR090" && message.help != "" {
			write_text(writer, message.help)
			write_text(writer, " \n")
		}
		return writer.error
	}
	if message.code == "PKGDEPRECATED" && message.severity == .Warning {return writer.error}
	line, line_error := source.line_span(snapshot, position.line)
	if line_error != .None {return .Invalid_Source}
	text := view.text[line.start:line.end]
	empty_line := len(text) == 0
	leading := 0
	for leading < len(text) && (text[leading] == ' ' || text[leading] == '\t') {leading += 1}
	end := len(text)
	for end > leading && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r') {end -= 1}
	text = text[leading:end]
	offset := reference_offset(view.text, message)
	byte_offset := clamp(int(offset) - int(line.start) - leading, 0, len(text))
	span_bytes := int(message.primary.end - message.primary.start)
	if message.code == "PAR150" {span_bytes = 0}
	write_text(writer, "\t")
	if empty_line && (eof_point || message.code == "LEX008") {
		write_text(writer, "( empty line ) \n")
	} else {
		reference_excerpt(writer, text, byte_offset, span_bytes, end_position.line > position.line, false)
	}
	for note, i in message.notes {
		if message.code == "SEM060" && note == " " {
			write_text(writer, " \n")
			continue
		}
		prefix := "'where' clause evaluated to false:\n"
		caller_suffix := " at caller location"
		if message.code == "SEM060" && i > 0 &&
		   len(message.message) >= len(prefix) && message.message[:len(prefix)] == prefix &&
		   note == message.message[len(prefix):] &&
		   len(message.notes[i - 1]) >= len(caller_suffix) &&
		   message.notes[i - 1][len(message.notes[i - 1]) - len(caller_suffix):] == caller_suffix {
			write_text(writer, "\t")
			reference_excerpt(writer, text, byte_offset, span_bytes, end_position.line > position.line, true)
			continue
		}
		write_text(writer, note)
		write_text(writer, " \n")
	}
	if message.code == "PAR090" && message.help != "" {
		write_text(writer, message.help)
		write_text(writer, " \n")
	}
	return writer.error
}

@(require_results)
measure_reference_text :: proc(message: Message, snapshot: source.Snapshot, eof_point, semantic_mode: bool, unix_positions := false) -> (int, Render_Error) {
	writer: Writer
	error := write_reference_text(&writer, message, snapshot, eof_point, semantic_mode, unix_positions)
	if error != .None {return 0, error}
	return writer.count, .None
}

@(require_results)
render_reference_text :: proc(message: Message, snapshot: source.Snapshot, eof_point, semantic_mode: bool, output: []u8, unix_positions := false) -> (int, Render_Error) {
	required, error := measure_reference_text(message, snapshot, eof_point, semantic_mode, unix_positions)
	if error != .None {return 0, error}
	if len(output) < required {return required, .Insufficient_Buffer}
	writer := Writer{output = output}
	error = write_reference_text(&writer, message, snapshot, eof_point, semantic_mode, unix_positions)
	return writer.count, error
}
