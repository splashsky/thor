package diagnostic

import "../source"

Reference_Record :: struct {
	message: Message,
	snapshot: source.Snapshot,
	eof_point: bool,
}

@(private="package")
json_escape :: proc(writer: ^Writer, text: string, slashes: bool) {
	hex := "0123456789abcdef"
	for byte in transmute([]u8)text {
		if slashes && byte == '\\' {
			write_text(writer, "/")
			continue
		}
		switch byte {
		case '"': write_text(writer, "\\\"")
		case '\\': write_text(writer, "\\\\")
		case '\n': write_text(writer, "\\n")
		case '\r': write_text(writer, "\\r")
		case '\t': write_text(writer, "\\t")
		case 8: write_text(writer, "\\b")
		case 12: write_text(writer, "\\f")
		case:
			if byte < 32 {
				escaped := [6]u8{'\\', 'u', '0', '0', hex[byte >> 4], hex[byte & 15]}
				write_text(writer, string(escaped[:]))
			} else {
				one := [1]u8{byte}
				write_text(writer, string(one[:]))
			}
		}
	}
}

@(private="package")
json_string :: proc(writer: ^Writer, text: string, slashes: bool) {
	write_text(writer, "\"")
	json_escape(writer, text, slashes)
	write_text(writer, "\"")
}

@(private="package")
json_primary_lines :: proc(writer: ^Writer, text: string) -> bool {
	start := 0
	for i := 0; i <= len(text); i += 1 {
		if i < len(text) && text[i] != '\n' {continue}
		if i == start {return true}
		end := i
		for end > start && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == 0) {end -= 1}
		if start > 0 {write_text(writer, ",\n\t\t\t\t")}
		json_string(writer, text[start:end], false)
		if i == len(text) {return false}
		start = i + 1
	}
	return false
}

@(private="package")
write_reference_json_finding :: proc(writer: ^Writer, record: Reference_Record) -> Render_Error {
	message, snapshot := record.message, record.snapshot
	if !validate(message) {return .Invalid_Message}
	word := ""
	switch message.severity {
	case .Error: word = "error"
	case .Warning: word = "warning"
	case .Info: word = "info"
	}
	write_text(writer, "\t\t{\n\t\t\t\"type\": ")
	json_string(writer, word, false)
	if snapshot == nil {
		write_text(writer, ",\n\t\t\t\"pos\": null,\n\t\t\t\"msgs\": [\n\t\t\t\t")
		json_string(writer, message.message, false)
		write_text(writer, "\n\t\t\t]\n\t\t}")
		return writer.error
	}
	view, view_error := source.view(snapshot)
	start, start_error := reference_position(snapshot, message)
	end, end_error := source.locate(snapshot, message.primary.end)
	if message.code == "PAR150" {
		end = start
	} else {
		end.column = reference_column(message, end.column)
	}
	if view_error != .None || start_error != .None || end_error != .None || message.primary.file != view.file {
		return .Invalid_Source
	}
	if record.eof_point {start.column -= 1; end.column -= 1}
	write_text(writer, ",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": ")
	json_string(writer, view.name, true)
	write_text(writer, ",\n\t\t\t\t\"offset\": ")
	write_number(writer, reference_offset(view.text, message))
	write_text(writer, ",\n\t\t\t\t\"line\": ")
	write_number(writer, start.line)
	write_text(writer, ",\n\t\t\t\t\"column\": ")
	write_number(writer, start.column)
	write_text(writer, ",\n\t\t\t\t\"end_column\": ")
	end_column := start.column
	if message.code == "PAR150" {
		end_column = start.column
	} else if end.line == start.line {
		end_column += message.primary.end - message.primary.start
	} else {
		end_column = max(end_column, end.column)
	}
	write_number(writer, end_column)
	write_text(writer, "\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t")
	if json_primary_lines(writer, message.message) {
		write_text(writer, "\n\t\t\t]\n\t\t}")
		return writer.error
	}
	for label in message.labels {
		if label.span.file != view.file {return .Invalid_Source}
		location, location_error := source.locate(snapshot, label.span.start)
		if location_error != .None {return .Invalid_Source}
		write_text(writer, ",\n\t\t\t\t\"\\t")
		if len(label.message) > 0 {
			json_escape(writer, label.message, false)
			write_text(writer, " at ")
		} else {
			write_text(writer, "at ")
		}
		json_escape(writer, view.name, true)
		write_text(writer, "(")
		write_number(writer, location.line)
		write_text(writer, ":")
		write_number(writer, location.column)
		write_text(writer, ")\"")
	}
	for note in message.notes {
		write_text(writer, ",\n\t\t\t\t")
		if message.code == "SEM060" && note == " " {
			json_string(writer, "", false)
		} else {
			json_string(writer, note, false)
		}
	}
	prefix := "\tSuggestion: #"
	if len(message.help) >= len(prefix) && message.help[:len(prefix)] == prefix {
		write_text(writer, ",\n\t\t\t\t")
		json_string(writer, message.help, false)
	}
	write_text(writer, "\n\t\t\t]\n\t\t}")
	return writer.error
}

@(private="package")
write_reference_json :: proc(writer: ^Writer, records: []Reference_Record) -> Render_Error {
	if len(records) == 0 {return .None}
	write_text(writer, "{\n\t\"error_count\": ")
	write_number(writer, u64(len(records)))
	write_text(writer, ",\n\t\"errors\": [\n")
	for record, i in records {
		if i > 0 {write_text(writer, ",\n")}
		error := write_reference_json_finding(writer, record)
		if error != .None {return error}
	}
	write_text(writer, "\n\t]\n}\n")
	return writer.error
}

@(require_results)
measure_reference_json :: proc(records: []Reference_Record) -> (int, Render_Error) {
	writer: Writer
	error := write_reference_json(&writer, records)
	if error != .None {return 0, error}
	return writer.count, .None
}

@(require_results)
render_reference_json :: proc(records: []Reference_Record, output: []u8) -> (int, Render_Error) {
	required, error := measure_reference_json(records)
	if error != .None {return 0, error}
	if len(output) < required {return required, .Insufficient_Buffer}
	writer := Writer{output = output}
	error = write_reference_json(&writer, records)
	return writer.count, error
}
