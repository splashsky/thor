package diagnostic

import "../source"
import "core:unicode/utf8"

@(private="package")
Writer :: struct {
	output: []u8,
	count: int,
	error: Render_Error,
}

@(private="package")
write_text :: proc "contextless" (writer: ^Writer, text: string) {
	if writer.error != .None {
		return
	}
	if len(text) > max(int) - writer.count {
		writer.error = .Output_Too_Large
		return
	}
	if len(writer.output) > 0 {
		copy(writer.output[writer.count:], text)
	}
	writer.count += len(text)
}

@(private="package")
write_number :: proc "contextless" (writer: ^Writer, number: u64) {
	buffer: [20]u8
	i := len(buffer)
	value := number
	for {
		i -= 1
		buffer[i] = '0' + u8(value % 10)
		value /= 10
		if value == 0 {
			break
		}
	}
	write_text(writer, string(buffer[i:]))
}

@(private="package")
write_escaped :: proc "contextless" (writer: ^Writer, text: string) {
	hex := "0123456789ABCDEF"
	for i := 0; i < len(text); {
		r, width := utf8.decode_rune(text[i:])
		unsafe := r < 0x20 || r >= 0x7f && r <= 0x9f ||
		          r == 0x061c || r == 0x200e || r == 0x200f ||
		          r >= 0x2028 && r <= 0x202e || r >= 0x2066 && r <= 0x2069 ||
		          r == utf8.RUNE_ERROR && width == 1
		if unsafe {
			for j in 0..<width {
				b := text[i + j]
				escaped := [4]u8{'\\', 'x', hex[b >> 4], hex[b & 15]}
				write_text(writer, string(escaped[:]))
			}
		} else {
			write_text(writer, text[i:i + width])
		}
		i += width
	}
}

@(private="package", require_results)
write_location :: proc "contextless" (writer: ^Writer, span: source.Span, snapshots: []source.Snapshot, point_at_end := false) -> Render_Error {
	found: source.Snapshot
	for snapshot in snapshots {
		view, error := source.view(snapshot)
		if error != .None {
			return .Invalid_Source
		}
		if view.file == span.file {
			if found != nil {
				return .Invalid_Source
			}
			found = snapshot
		}
	}
	if found == nil || source.validate_span(found, span) != .None {
		return .Invalid_Source
	}
	position, position_error := source.locate(found, span.end if point_at_end else span.start)
	_, start_error := source.locate(found, span.start)
	_, end_error := source.locate(found, span.end)
	if position_error != .None || start_error != .None || end_error != .None {
		return .Invalid_Source
	}
	view, _ := source.view(found)
	write_escaped(writer, view.name)
	write_text(writer, "(")
	write_number(writer, position.line)
	write_text(writer, ":")
	write_number(writer, position.column)
	write_text(writer, ")")
	return .None
}

@(private="package", require_results)
write_message :: proc "contextless" (writer: ^Writer, message: Message, snapshots: []source.Snapshot) -> Render_Error {
	if !validate(message) {
		return .Invalid_Message
	}
	if message.primary.file != 0 {
		location_error := write_location(writer, message.primary, snapshots, message.code == "PAR150")
		if location_error != .None {
			return location_error
		}
		write_text(writer, ": ")
	}
	switch message.severity {
	case .Error:   write_text(writer, "error")
	case .Warning: write_text(writer, "warning")
	case .Info:    write_text(writer, "info")
	}
	write_text(writer, " [")
	write_text(writer, message.code)
	write_text(writer, "]: ")
	write_escaped(writer, message.message)
	write_text(writer, "\n")
	for label in message.labels {
		write_text(writer, "  ")
		location_error := write_location(writer, label.span, snapshots)
		if location_error != .None {
			return location_error
		}
		// Location-only labels (empty text) render as a bare
		// location, matching the reference's `\tat` lines.
		if len(label.message) > 0 {
			write_text(writer, ": ")
			write_escaped(writer, label.message)
		}
		write_text(writer, "\n")
	}
	for note in message.notes {
		write_text(writer, "  note: ")
		write_escaped(writer, note)
		write_text(writer, "\n")
	}
	if len(message.help) > 0 {
		write_text(writer, "  help: ")
		write_escaped(writer, message.help)
		write_text(writer, "\n")
	}
	return writer.error
}

@(require_results)
measure_text :: proc "contextless" (message: Message, snapshots: []source.Snapshot) -> (int, Render_Error) {
	writer: Writer
	error := write_message(&writer, message, snapshots)
	if error != .None {
		return 0, error
	}
	return writer.count, .None
}

@(require_results)
render_text :: proc "contextless" (message: Message, snapshots: []source.Snapshot, output: []u8) -> (int, Render_Error) {
	required, error := measure_text(message, snapshots)
	if error != .None {
		return 0, error
	}
	if len(output) < required {
		return required, .Insufficient_Buffer
	}
	writer := Writer{output = output}
	error = write_message(&writer, message, snapshots)
	return writer.count, error
}
