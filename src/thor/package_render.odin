package thor

import "core:mem"

import "../diagnostic"
import "../driver"
import "../source"

@(private="package", require_results)
graph_json :: proc(findings: []driver.Package_Finding, allocator: mem.Allocator) -> ([]u8, bool) {
	if len(findings) == 0 {return nil, true}
	buffer := Json_Buffer{allocator = allocator}
	json_write(&buffer, "{\n\t\"error_count\": ")
	json_number(&buffer, u64(len(findings)))
	json_write(&buffer, ",\n\t\"errors\": [\n")
	for finding, i in findings {
		if i > 0 {json_write(&buffer, ",\n")}
		if finding.snapshot == nil {
			json_write(&buffer, "\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": null,\n\t\t\t\"msgs\": [\n\t\t\t\t")
			json_string(&buffer, finding.message.message, false)
			json_write(&buffer, "\n\t\t\t]\n\t\t}")
		} else {
			json_finding(&buffer, finding.message, finding.snapshot, finding.eof_point)
		}
	}
	json_write(&buffer, "\n\t]\n}\n")
	if buffer.failed {
		if buffer.data != nil {delete(buffer.data, allocator)}
		return nil, false
	}
	return buffer.data[:buffer.length], true
}

@(private="package", require_results)
graph_text_output :: proc(findings: []driver.Package_Finding, allocator: mem.Allocator) -> ([]u8, bool) {
	buffer := Json_Buffer{allocator = allocator}
	for finding in findings {
		if finding.snapshot == nil {
			json_write(&buffer, finding.message.message)
			json_write(&buffer, " \n")
			continue
		}
		view, view_error := source.view(finding.snapshot)
		position, position_error := source.locate(finding.snapshot, finding.message.primary.start)
		line, line_error := source.line_span(finding.snapshot, position.line)
		if view_error != .None || position_error != .None || line_error != .None {
			buffer.failed = true
			break
		}
		json_write(&buffer, view.name)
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
		json_write(&buffer, text[leading:end])
		json_write(&buffer, " \n\t")
		column := int(position.column) - 1 - leading
		for _ in 0..<max(column, 0) {json_write(&buffer, " ")}
		json_write(&buffer, "^")
		width := int(finding.message.primary.end - finding.message.primary.start)
		if width > 1 {
			for _ in 0..<width - 2 {json_write(&buffer, "~")}
			json_write(&buffer, "^")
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

@(private="package", require_results)
package_semantic_output :: proc(findings: []driver.Package_Finding, allocator: mem.Allocator) -> ([]u8, bool) {
	need := 0
	for finding in findings {
		snapshots := [1]source.Snapshot{finding.snapshot}
		size, err := diagnostic.measure_text(finding.message, snapshots[:])
		if err != .None {return nil, false}
		need += size
	}
	output := make([]u8, need, allocator)
	if need > 0 && output == nil {return nil, false}
	at := 0
	for finding in findings {
		snapshots := [1]source.Snapshot{finding.snapshot}
		written, err := diagnostic.render_text(finding.message, snapshots[:], output[at:])
		if err != .None {
			delete(output, allocator)
			return nil, false
		}
		at += written
	}
	return output, true
}
