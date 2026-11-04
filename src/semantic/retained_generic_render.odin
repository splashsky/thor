package semantic

import "../target"
import "core:mem"

@(private="package", require_results)
retained_generic_render_instance :: proc(artifact: Artifact, id: Type_ID, description: target.Description, scratch: mem.Allocator, depth: int) -> (string, bool, bool) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return "", false, false}
	for record in data.generic_instances {
		if record.kind != .Record || record.type != id {continue}
		if record.state != .Complete || record.owner == 0 || u64(record.owner) > u64(len(data.symbols)) ||
		   u64(record.first) + u64(record.count) > u64(len(data.generic_arguments)) || depth > 32 {
			return "", true, false
		}
		name := member_name(data, data.symbols[int(record.owner) - 1])
		if name == "" || name == "_" {return "", true, false}
		parts := make([]string, int(record.count), scratch)
		if record.count != 0 && parts == nil {return "", true, false}
		need := len(name) + 2
		for i in 0..<int(record.count) {
			argument := data.generic_arguments[int(record.first) + i]
			if argument.name_len == 0 || u64(argument.name_off) + u64(argument.name_len) > u64(len(data.pool)) {
				return "", true, false
			}
			if argument.mode == .Type {
				text, ok := render_member_depth(artifact, argument.type, description, scratch, depth + 1)
				if !ok {return "", true, false}
				parts[i] = text
			} else if argument.mode == .Constant {
				value, error := retained_generic_exact(data, argument)
				if error != .None || value.kind != .Integer || value.components[0].kind != .Integer ||
				   value.components[0].text == "" {return "", true, false}
				parts[i] = value.components[0].text
			} else {
				return "", true, false
			}
			part_name := pool_text(data, argument.name_off, argument.name_len)
			if len(part_name) > max(int) - need - 4 {return "", true, false}
			need += len(part_name) + 4
			if len(parts[i]) > max(int) - need {return "", true, false}
			need += len(parts[i])
		}
		out := make([]u8, need, scratch)
		if out == nil {return "", true, false}
		at := copy(out, name)
		at += copy(out[at:], "(")
		for i in 0..<int(record.count) {
			argument := data.generic_arguments[int(record.first) + i]
			if i != 0 {at += copy(out[at:], ", ")}
			at += copy(out[at:], "$")
			at += copy(out[at:], pool_text(data, argument.name_off, argument.name_len))
			at += copy(out[at:], "=")
			at += copy(out[at:], parts[i])
		}
		at += copy(out[at:], ")")
		return string(out[:at]), true, true
	}
	return "", false, true
}
