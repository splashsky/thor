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

Entry :: struct {
	message: Message,
	sequence: u64,
}

Render_Error :: enum {
	None,
	Invalid_Message,
	Invalid_Source,
	Insufficient_Buffer,
	Output_Too_Large,
}
