package diagnostic

import "../source"

Severity :: enum {
	Error,
	Warning,
	Info,
}

Label :: struct {
	span: source.Span,
	message: string,
}

Message :: struct {
	code: string,
	severity: Severity,
	primary: source.Span,
	message: string,
	labels: []Label,
	notes: []string,
	help: string,
}
