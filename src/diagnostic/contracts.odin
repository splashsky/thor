package diagnostic

import "../source"

Severity :: enum {
	Error,
	Warning,
	Info,
}

Budget :: struct {
	limit: int,
	errors: int,
	stopped: bool,
}

@(require_results)
budget_accept :: proc(budget: ^Budget, severity: Severity) -> bool {
	if budget == nil {return true}
	if budget.stopped {return false}
	if severity == .Error {
		if budget.errors >= budget.limit {
			budget.stopped = true
			return false
		}
		budget.errors += 1
	}
	return true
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
