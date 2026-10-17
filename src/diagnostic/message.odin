package diagnostic

@(require_results)
validate :: proc "contextless" (message: Message) -> bool {
	if len(message.code) == 0 || len(message.message) == 0 || message.primary.start > message.primary.end {
		return false
	}
	if message.primary.file == 0 && (message.primary.start != 0 || message.primary.end != 0) {
		return false
	}
	switch message.severity {
	case .Error, .Warning, .Info:
	case:
		return false
	}
	for i in 0..<len(message.code) {
		c := message.code[i]
		if !(c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c >= '0' && c <= '9' || c == '_' || c == '-' || c == '.') {
			return false
		}
	}
	for label in message.labels {
		// Label text may be empty: the reference renders
		// location-only labels (such as a redeclaration's previous
		// site) as a bare location with no trailing text.
		if label.span.file == 0 || label.span.start > label.span.end {
			return false
		}
	}
	for note in message.notes {
		if len(note) == 0 {
			return false
		}
	}
	return true
}

@(require_results)
compare :: proc "contextless" (a, b: Entry) -> int {
	if a.message.primary.file != b.message.primary.file {
		return -1 if a.message.primary.file < b.message.primary.file else 1
	}
	if a.message.primary.start != b.message.primary.start {
		return -1 if a.message.primary.start < b.message.primary.start else 1
	}
	if a.message.severity != b.message.severity {
		return -1 if a.message.severity < b.message.severity else 1
	}
	if a.message.code != b.message.code {
		return -1 if a.message.code < b.message.code else 1
	}
	if a.sequence != b.sequence {
		return -1 if a.sequence < b.sequence else 1
	}
	return 0
}
