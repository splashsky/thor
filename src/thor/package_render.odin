package thor

import "core:mem"

import "../source"

@(private="package", require_results)
graph_finding_before :: proc(left, right: Graph_Finding) -> (bool, bool) {
	if left.snapshot == nil || right.snapshot == nil {
		return left.snapshot == nil && right.snapshot != nil, true
	}
	a, a_error := source.locate(left.snapshot, left.message.primary.start)
	b, b_error := source.locate(right.snapshot, right.message.primary.start)
	av, av_error := source.view(left.snapshot)
	bv, bv_error := source.view(right.snapshot)
	if a_error != .None || b_error != .None || av_error != .None || bv_error != .None {return false, false}
	if left.message.primary.start != right.message.primary.start {
		return left.message.primary.start < right.message.primary.start, true
	}
	if a.line != b.line {return a.line < b.line, true}
	if a.column != b.column {return a.column < b.column, true}
	return av.name < bv.name, true
}

@(private="package", require_results)
graph_sort_findings :: proc(graph: ^Package_Graph) -> bool {
	for i in 1..<graph.finding_count {
		for j := i; j > 0; j -= 1 {
			before, valid := graph_finding_before(graph.findings[j], graph.findings[j - 1])
			if !valid {return false}
			if !before {break}
			graph.findings[j], graph.findings[j - 1] = graph.findings[j - 1], graph.findings[j]
		}
	}
	return true
}

@(private="package", require_results)
graph_json :: proc(graph: ^Package_Graph, allocator: mem.Allocator) -> ([]u8, bool) {
	buffer := Json_Buffer{allocator = allocator}
	json_write(&buffer, "{\n\t\"error_count\": ")
	json_number(&buffer, u64(graph.finding_count))
	json_write(&buffer, ",\n\t\"errors\": [\n")
	for finding, i in graph.findings[:graph.finding_count] {
		if i > 0 {json_write(&buffer, ",\n")}
		if finding.snapshot == nil {
			json_write(&buffer, "\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": null,\n\t\t\t\"msgs\": [\n\t\t\t\t")
			json_string(&buffer, finding.message.message, false)
			json_write(&buffer, "\n\t\t\t]\n\t\t}")
		} else {
			json_finding(&buffer, finding.message, finding.snapshot)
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
graph_text_output :: proc(graph: ^Package_Graph, allocator: mem.Allocator) -> ([]u8, bool) {
	buffer := Json_Buffer{allocator = allocator}
	for finding in graph.findings[:graph.finding_count] {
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
		json_number(&buffer, position.column)
		json_write(&buffer, ") ")
		json_write(&buffer, finding.message.message)
		json_write(&buffer, " \n\t")
		text := view.text[line.start:line.end]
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
