package thor

import "core:mem"

import "../diagnostic"
import "../driver"

@(private="package", require_results)
render_json_output :: proc(findings: []driver.Package_Finding, allocator: mem.Allocator) -> ([]u8, bool) {
	if len(findings) == 0 {return nil, true}
	records := make([]diagnostic.Reference_Record, len(findings), allocator)
	if records == nil {return nil, false}
	defer delete(records, allocator)
	for finding, i in findings {
		records[i] = {finding.message, finding.snapshot, finding.eof_point}
	}
	size, error := diagnostic.measure_reference_json(records)
	if error != .None {return nil, false}
	output := make([]u8, size, allocator)
	if size > 0 && output == nil {return nil, false}
	written, render_error := diagnostic.render_reference_json(records, output)
	if render_error != .None {
		if output != nil {delete(output, allocator)}
		return nil, false
	}
	return output[:written], true
}

@(private="package", require_results)
render_text_output :: proc(findings: []driver.Package_Finding, semantic_mode: bool, allocator: mem.Allocator) -> ([]u8, bool) {
	buffer := Output_Buffer{allocator = allocator}
	for finding in findings {
		size, err := diagnostic.measure_reference_text(finding.message, finding.snapshot, finding.eof_point, semantic_mode)
		if err != .None {buffer.failed = true; break}
		item := make([]u8, size, allocator)
		if size > 0 && item == nil {buffer.failed = true; break}
		written, render_error := diagnostic.render_reference_text(finding.message, finding.snapshot, finding.eof_point, semantic_mode, item)
		if render_error != .None {
			if item != nil {delete(item, allocator)}
			buffer.failed = true
			break
		}
		append_output(&buffer, string(item[:written]))
		if item != nil {delete(item, allocator)}
	}
	if buffer.failed {
		if buffer.data != nil {delete(buffer.data, allocator)}
		return nil, false
	}
	return buffer.data[:buffer.length], true
}
