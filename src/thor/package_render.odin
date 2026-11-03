package thor

import "core:mem"

import "../diagnostic"
import "../driver"
import "../source"

@(private="package", require_results)
render_json_output :: proc(findings: []driver.Package_Finding, allocator: mem.Allocator) -> ([]u8, bool) {
	if len(findings) == 0 {return nil, true}
	buffer := Json_Buffer{allocator = allocator}
	json_write(&buffer, "{\n\t\"error_count\": ")
	json_number(&buffer, u64(len(findings)))
	json_write(&buffer, ",\n\t\"errors\": [\n")
	for finding, i in findings {
		if i > 0 {json_write(&buffer, ",\n")}
		json_finding(&buffer, finding.message, finding.snapshot, finding.eof_point)
	}
	json_write(&buffer, "\n\t]\n}\n")
	if buffer.failed {
		if buffer.data != nil {delete(buffer.data, allocator)}
		return nil, false
	}
	return buffer.data[:buffer.length], true
}

@(private="package", require_results)
render_text_output :: proc(findings: []driver.Package_Finding, semantic_mode: bool, allocator: mem.Allocator) -> ([]u8, bool) {
	buffer := Json_Buffer{allocator = allocator}
	for finding in findings {
		if finding.message.code == "PAR090" || finding.message.code == "PAR091" {
			view, view_error := source.view(finding.snapshot)
			position, position_error := source.locate(finding.snapshot, finding.message.primary.start)
			if view_error != .None || position_error != .None {buffer.failed = true; break}
			for i in 0..<len(view.name) {json_write(&buffer, "/" if view.name[i] == '\\' else view.name[i:i + 1])}
			json_write(&buffer, "(")
			json_number(&buffer, position.line)
			json_write(&buffer, ":")
			json_number(&buffer, position.column)
			json_write(&buffer, ") ")
			json_write(&buffer, finding.message.message)
			json_write(&buffer, " \n")
			if finding.message.code == "PAR090" && finding.message.help != "" {
				json_write(&buffer, finding.message.help)
				json_write(&buffer, " \n")
			}
			continue
		}
		if semantic_mode {
			snapshots := [1]source.Snapshot{finding.snapshot}
			size, err := diagnostic.measure_text(finding.message, snapshots[:])
			if err != .None {buffer.failed = true; break}
			item := make([]u8, size, allocator)
			if size > 0 && item == nil {buffer.failed = true; break}
			written, render_error := diagnostic.render_text(finding.message, snapshots[:], item)
			if render_error != .None {
				if item != nil {delete(item, allocator)}
				buffer.failed = true
				break
			}
			json_write(&buffer, string(item[:written]))
			if item != nil {delete(item, allocator)}
			continue
		}
		if finding.snapshot == nil {
			json_write(&buffer, finding.message.message)
			json_write(&buffer, " \n")
			continue
		}
		view, view_error := source.view(finding.snapshot)
		position, position_error := source.locate(finding.snapshot, finding.message.primary.start)
		end_position, end_error := source.locate(finding.snapshot, finding.message.primary.end)
		if finding.message.code == "PAR148" && finding.message.primary.start > 0 {
			position, position_error = source.locate(finding.snapshot, finding.message.primary.start - 1)
			end_position, end_error = position, position_error
		}
		line, line_error := source.line_span(finding.snapshot, position.line)
		if view_error != .None || position_error != .None || end_error != .None || line_error != .None {
			buffer.failed = true
			break
		}
		for i in 0..<len(view.name) {
			json_write(&buffer, "/" if view.name[i] == '\\' else view.name[i:i + 1])
		}
		json_write(&buffer, "(")
		json_number(&buffer, position.line)
		json_write(&buffer, ":")
		json_number(&buffer, position.column - 1 if finding.eof_point else position.column)
		json_write(&buffer, ") ")
		json_write(&buffer, finding.message.message)
		json_write(&buffer, " \n\t")
		text := view.text[line.start:line.end]
		if finding.eof_point && len(text) == 0 {
			json_write(&buffer, "( empty line ) \n")
			for note in finding.message.notes {
				json_write(&buffer, note)
				json_write(&buffer, " \n")
			}
			continue
		}
		leading := 0
		for leading < len(text) && (text[leading] == ' ' || text[leading] == '\t') {leading += 1}
		end := len(text)
		for end > leading && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r') {end -= 1}
		text = text[leading:end]
		column := int(position.column) - 1 - leading
		runes := 0
		for _ in text {runes += 1}
		column = min(column, runes)
		span_column := max(column, 0)
		multiline := end_position.line > position.line
		start_rune, end_rune := 0, runes
		if runes > 64 {
			end_rune = min(runes, max(column, 0) + 55)
			width := 63 if end_rune < runes else 64
			start_rune = max(0, end_rune - width)
		}
		start_byte, end_byte := 0, len(text)
		rune_index := 0
		for _, byte_index in text {
			if rune_index == start_rune {start_byte = byte_index}
			if rune_index == end_rune {end_byte = byte_index; break}
			rune_index += 1
		}
		if start_rune > 0 {json_write(&buffer, "... ")}
		json_write(&buffer, text[start_byte:end_byte])
		if end_rune < runes || multiline {json_write(&buffer, " ...")}
		json_write(&buffer, " \n\t")
		column = column - start_rune + (4 if start_rune > 0 else 0)
		for _ in 0..<max(column, 0) {json_write(&buffer, " ")}
		json_write(&buffer, "^")
		width := int(finding.message.primary.end - finding.message.primary.start)
		trailing := multiline
		if multiline {
			width = max(0, runes - span_column)
		} else if width > end_rune - span_column {
			width = max(0, end_rune - span_column)
			trailing = end_rune < runes
		}
		if width > 1 {
			for _ in 0..<width - 2 {json_write(&buffer, "~")}
			json_write(&buffer, "~ ..." if trailing else "^")
		}
		json_write(&buffer, " \n")
		for note in finding.message.notes {
			json_write(&buffer, note)
			json_write(&buffer, " \n")
		}
	}
	if buffer.failed {
		if buffer.data != nil {delete(buffer.data, allocator)}
		return nil, false
	}
	return buffer.data[:buffer.length], true
}
