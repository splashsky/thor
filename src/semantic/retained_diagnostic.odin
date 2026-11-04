package semantic

import "../diagnostic"

@(private="package", require_results)
retained_diagnostic_fits :: proc(remaining: ^int, value: string) -> bool {
	if len(value) > remaining^ {return false}
	remaining^ -= len(value)
	return true
}

@(private="package")
retained_diagnostic_copy :: proc(sink: ^Retained_Diagnostic_Sink, value: string) -> string {
	start := sink.text_count
	sink.text_count += copy(sink.text[start:], value)
	return string(sink.text[start:sink.text_count])
}

@(private="package", require_results)
retained_diagnostic_prepare :: proc(sink: ^Retained_Diagnostic_Sink, severity: diagnostic.Severity) -> (diagnostic.Severity, Error) {
	if sink == nil || sink.error_limit < 0 || sink.error_count < 0 {return severity, .Invalid_Value}
	if sink.budget_stopped {return severity, .Diagnostic_Limit}
	actual := severity
	if actual == .Warning && sink.warnings_as_errors {actual = .Error}
	if actual == .Error {
		if sink.error_count == max(int) {return actual, .Too_Large}
		if sink.error_limit > 0 && sink.error_count >= sink.error_limit {
			sink.error_count += 1
			sink.budget_stopped = true
			return actual, .Diagnostic_Limit
		}
	}
	return actual, .None
}

@(private="package")
retained_diagnostic_committed :: proc(sink: ^Retained_Diagnostic_Sink, severity: diagnostic.Severity) {
	if severity == .Error {sink.error_count += 1}
}

@(private="package", require_results)
retained_record_diagnostic :: proc(sink: ^Retained_Diagnostic_Sink, message: diagnostic.Message) -> Error {
	if sink == nil || !diagnostic.validate(message) {return .Invalid_Value}
	if sink.message_count < 0 || sink.message_count > len(sink.messages) ||
	   sink.label_count < 0 || sink.label_count > len(sink.labels) ||
	   sink.note_count < 0 || sink.note_count > len(sink.notes) ||
	   sink.text_count < 0 || sink.text_count > len(sink.text) {
		return .Invalid_Value
	}
	severity, budget_error := retained_diagnostic_prepare(sink, message.severity)
	if budget_error != .None {return budget_error}
	if sink.message_count == len(sink.messages) ||
	   len(message.labels) > len(sink.labels) - sink.label_count ||
	   len(message.notes) > len(sink.notes) - sink.note_count {
		return .Exhausted
	}
	remaining := len(sink.text) - sink.text_count
	if !retained_diagnostic_fits(&remaining, message.code) ||
	   !retained_diagnostic_fits(&remaining, message.message) ||
	   !retained_diagnostic_fits(&remaining, message.help) {
		return .Exhausted
	}
	for label in message.labels {
		if !retained_diagnostic_fits(&remaining, label.message) {return .Exhausted}
	}
	for note in message.notes {
		if !retained_diagnostic_fits(&remaining, note) {return .Exhausted}
	}
	owned := message
	owned.severity = severity
	owned.code = retained_diagnostic_copy(sink, message.code)
	owned.message = retained_diagnostic_copy(sink, message.message)
	owned.help = retained_diagnostic_copy(sink, message.help)
	label_start := sink.label_count
	for label in message.labels {
		sink.labels[sink.label_count] = {label.span, retained_diagnostic_copy(sink, label.message)}
		sink.label_count += 1
	}
	owned.labels = sink.labels[label_start:sink.label_count]
	note_start := sink.note_count
	for note in message.notes {
		sink.notes[sink.note_count] = retained_diagnostic_copy(sink, note)
		sink.note_count += 1
	}
	owned.notes = sink.notes[note_start:sink.note_count]
	sink.messages[sink.message_count] = owned
	sink.message_count += 1
	retained_diagnostic_committed(sink, severity)
	return .None
}
