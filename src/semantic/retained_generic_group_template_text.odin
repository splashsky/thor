package semantic

import "core:mem"

@(private="package", require_results)
retained_generic_group_template_text :: proc(input: Retained_Check_Input, template: Retained_Generic_Group_Template, scratch: mem.Allocator) -> (string, Error) {
	_ = input
	need := len("proc()")
	for i in 0..<template.count {
		if template.any_int[i] {
			if need > max(int) - len("#any_int ") {return "", .Too_Large}
			need += len("#any_int ")
		}
		if template.polymorphic_names[i] != "" {
			need += 1
		}
		if len(template.names[i]) > max(int) - need - 4 {return "", .Too_Large}
		need += len(template.names[i]) + 4
		if len(template.type_spelling[i]) > max(int) - need {return "", .Too_Large}
		need += len(template.type_spelling[i])
		if template.type_parentheses[i] > (max(int) - need) / 2 {return "", .Too_Large}
		need += 2 * template.type_parentheses[i]
	}
	if template.has_result {
		if len(template.result_spelling) > max(int) - need - 4 {return "", .Too_Large}
		need += len(template.result_spelling) + 4
		for i in 0..<template.result_prefix_count {
			prefix_size := 1 if template.result_prefixes[i] == .Pointer_Type else 3 if template.result_prefixes[i] == .Multi_Pointer_Type else 2
			if need > max(int) - prefix_size {return "", .Too_Large}
			need += prefix_size
			if template.result_prefix_parentheses[i] > (max(int) - need) / 2 {return "", .Too_Large}
			need += 2 * template.result_prefix_parentheses[i]
		}
		if template.result_leaf_parentheses > (max(int) - need) / 2 {return "", .Too_Large}
		need += 2 * template.result_leaf_parentheses
		if template.result_parentheses > 0 {
			if template.result_parentheses > (max(int) - need - 2) / 2 {return "", .Too_Large}
			need += 2 * template.result_parentheses + 2
		}
	}
	buffer := make([]u8, need, scratch)
	if buffer == nil {return "", .Allocation_Failed}
	at := copy(buffer, "proc(")
	for i in 0..<template.count {
		if i != 0 {at += copy(buffer[at:], ", ")}
		if template.any_int[i] {at += copy(buffer[at:], "#any_int ")}
		at += copy(buffer[at:], template.names[i])
		at += copy(buffer[at:], ": ")
		for _ in 0..<template.type_parentheses[i] {at += copy(buffer[at:], "(")}
		if template.polymorphic_names[i] != "" {at += copy(buffer[at:], "$")}
		at += copy(buffer[at:], template.type_spelling[i])
		for _ in 0..<template.type_parentheses[i] {at += copy(buffer[at:], ")")}
	}
	at += copy(buffer[at:], ")")
	if template.has_result {
		at += copy(buffer[at:], " -> ")
		if template.result_parentheses > 0 {
			at += copy(buffer[at:], "(: ")
			for _ in 1..<template.result_parentheses {at += copy(buffer[at:], "(")}
		}
		for i in 0..<template.result_prefix_count {
			for _ in 0..<template.result_prefix_parentheses[i] {at += copy(buffer[at:], "(")}
			prefix := "^" if template.result_prefixes[i] == .Pointer_Type else "[^]" if template.result_prefixes[i] == .Multi_Pointer_Type else "[]"
			at += copy(buffer[at:], prefix)
		}
		for _ in 0..<template.result_leaf_parentheses {at += copy(buffer[at:], "(")}
		at += copy(buffer[at:], template.result_spelling)
		for _ in 0..<template.result_leaf_parentheses {at += copy(buffer[at:], ")")}
		for i := template.result_prefix_count - 1; i >= 0; i -= 1 {
			for _ in 0..<template.result_prefix_parentheses[i] {at += copy(buffer[at:], ")")}
		}
		if template.result_parentheses > 0 {
			for _ in 0..<template.result_parentheses {at += copy(buffer[at:], ")")}
		}
	}
	return string(buffer[:at]), .None
}
