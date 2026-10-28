package driver

// Reads leading file feature words from the immutable source and token stream.
@(private="package", require_results)
check_file_feature :: proc(state: ^Check_State, feature: string) -> bool {
	for node in state.outline[:state.node_count] {
		if node.kind != .File_Tag { continue }
		if int(node.tokens.end) - int(node.tokens.start) != 1 { continue }
		index := int(node.tokens.start)
		if index < 0 || index >= len(state.tokens) { continue }
		origin := int(state.tokens[index].origin)
		if origin < 0 || origin >= len(state.raw) { continue }
		span := state.raw[origin].span
		if span.end > u64(len(state.text)) || span.start > span.end { continue }
		text := state.text[span.start:span.end]
		if len(text) < 2 || text[:2] != "#+" { continue }
		name, rest := tag_split(text[2:])
		if name != "feature" { continue }
		for len(rest) > 0 {
			rest = tag_trim(rest)
			if len(rest) == 0 { break }
			word, tail := tag_split(rest)
			if word == feature { return true }
			rest = tail
		}
	}
	return false
}
