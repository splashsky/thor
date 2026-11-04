package semantic

import "../syntax"

@(private="package", require_results)
retained_file_visibility :: proc(tree: syntax.Tree, text: string) -> (private, file_private, supported: bool, error: Error) {
	item, item_error := syntax.first_child(tree, 1)
	if item_error != .None {return false, false, false, .Invalid_Value}
	for item != 0 {
		node, node_error := syntax.node(tree, item)
		if node_error != .None {return false, false, false, .Invalid_Value}
		if node.kind == .File_Tag {
			if node.span.end < node.span.start || node.span.end > u64(len(text)) {return false, false, false, .Invalid_Value}
			tag := text[int(node.span.start):int(node.span.end)]
			if len(tag) < 2 || tag[:2] != "#+" {return false, false, false, .Invalid_Value}
			tag = retained_tag_trim(tag[2:])
			if len(tag) >= len("private") && tag[:len("private")] == "private" {
				for byte in tag {
					if byte >= 128 {return false, false, false, .None}
				}
				private = true
				if len(tag) > len("private ") && tag[:len("private ")] == "private " &&
				   retained_tag_trim(tag[len("private "):]) == "file" {
					file_private = true
				}
			}
		}
		item, item_error = syntax.next_sibling(tree, item)
		if item_error != .None {return false, false, false, .Invalid_Value}
	}
	return private, file_private, true, .None
}

@(private="package", require_results)
retained_tag_trim :: proc(text: string) -> string {
	start, end := 0, len(text)
	for start < end && (text[start] == ' ' || text[start] == '\t' || text[start] == '\r' || text[start] == '\n' || text[start] == '\v' || text[start] == '\f') {start += 1}
	for end > start && (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == '\n' || text[end - 1] == '\v' || text[end - 1] == '\f') {end -= 1}
	return text[start:end]
}
