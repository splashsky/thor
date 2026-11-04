package semantic

import "core:mem"

@(private="package", require_results)
retained_generic_group_template_text :: proc(input: Retained_Check_Input, template: Retained_Generic_Group_Template, scratch: mem.Allocator) -> (string, Error) {
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	types: [16]string
	need := len("proc()")
	for i in 0..<template.count {
		if template.any_int[i] {
			if need > max(int) - len("#any_int ") {return "", .Too_Large}
			need += len("#any_int ")
		}
		if template.polymorphic_names[i] != "" {
			types[i] = template.polymorphic_names[i]
			need += 1
		} else {
			ok: bool
			types[i], ok = render_member_type(artifact, template.parameters[i], input.description, scratch)
			if !ok {return "", .Uncovered_Construct}
		}
		if len(template.names[i]) > max(int) - need - 4 {return "", .Too_Large}
		need += len(template.names[i]) + 4
		if len(types[i]) > max(int) - need {return "", .Too_Large}
		need += len(types[i])
	}
	result := ""
	if template.has_result {
		if template.result_polymorphic != "" {
			result = template.result_polymorphic
		} else {
			ok: bool
			result, ok = render_member_type(artifact, template.result, input.description, scratch)
			if !ok {return "", .Uncovered_Construct}
		}
		if len(result) > max(int) - need - 4 {return "", .Too_Large}
		need += len(result) + 4
	}
	buffer := make([]u8, need, scratch)
	if buffer == nil {return "", .Allocation_Failed}
	at := copy(buffer, "proc(")
	for i in 0..<template.count {
		if i != 0 {at += copy(buffer[at:], ", ")}
		if template.any_int[i] {at += copy(buffer[at:], "#any_int ")}
		at += copy(buffer[at:], template.names[i])
		at += copy(buffer[at:], ": ")
		if template.polymorphic_names[i] != "" {at += copy(buffer[at:], "$")}
		at += copy(buffer[at:], types[i])
	}
	at += copy(buffer[at:], ")")
	if template.has_result {
		at += copy(buffer[at:], " -> ")
		at += copy(buffer[at:], result)
	}
	return string(buffer[:at]), .None
}
