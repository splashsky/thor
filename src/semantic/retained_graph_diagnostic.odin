package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_program_release_held :: proc(sink: ^Retained_Diagnostic_Sink, held: []diagnostic.Message) -> Error {
	if sink == nil || sink.error_limit < 0 || sink.error_count < 0 {return .Invalid_Value}
	if sink.budget_stopped {return .Diagnostic_Limit}
	trial := sink^
	trial.error_limit = 0
	trial.error_count = 0
	held_errors, retained_errors := 0, 0
	for message in held {
		if !diagnostic.validate(message) {return .Invalid_Value}
		is_error := message.severity == .Error || message.severity == .Warning && sink.warnings_as_errors
		if is_error {
			if held_errors == max(int) {return .Too_Large}
			held_errors += 1
			if sink.error_limit > 0 && (sink.error_count >= sink.error_limit ||
			   retained_errors >= sink.error_limit - sink.error_count) {
				continue
			}
			retained_errors += 1
		}
		if error := retained_record_diagnostic(&trial, message); error != .None {return error}
	}
	if held_errors > max(int) - sink.error_count {return .Too_Large}
	total := sink.error_count + held_errors
	limit := sink.error_limit
	trial.error_limit, trial.error_count = limit, total
	trial.budget_stopped = limit > 0 && total > limit
	sink^ = trial
	if trial.budget_stopped {return .Diagnostic_Limit}
	return .None
}

@(private="package")
Retained_Program_Position :: struct {
	file: source.File_ID,
	offset: u64,
	line, column: u64,
	path: string,
}

@(private="package", require_results)
retained_program_position :: proc(message: diagnostic.Message, files: []Retained_Declaration_File) -> (Retained_Program_Position, Error) {
	for file in files {
		if file.file != message.primary.file {continue}
		view, view_error := source.view(file.snapshot)
		position, position_error := diagnostic.reference_position(file.snapshot, message)
		if view_error != .None || position_error != .None {return {}, .Invalid_Value}
		return {file.file, diagnostic.reference_offset(view.text, message), position.line, position.column, view.name}, .None
	}
	return {}, .Invalid_Value
}

@(private="package", require_results)
retained_program_position_before :: proc(left, right: Retained_Program_Position) -> bool {
	if left.offset != right.offset {return left.offset < right.offset}
	if left.line != right.line {return left.line < right.line}
	if left.column != right.column {return left.column < right.column}
	return left.path < right.path
}

@(private="package", require_results)
retained_program_sort_findings :: proc(sink: ^Retained_Diagnostic_Sink, files: []Retained_Declaration_File) -> Error {
	if sink == nil || sink.message_count < 0 || sink.message_count > len(sink.messages) ||
	   sink.note_count < 0 || sink.note_count > len(sink.notes) {return .Invalid_Value}
	for message in sink.messages[:sink.message_count] {
		if _, error := retained_program_position(message, files); error != .None {return error}
	}
	for i in 1..<sink.message_count {
		for j := i; j > 0; j -= 1 {
			left, left_error := retained_program_position(sink.messages[j], files)
			right, right_error := retained_program_position(sink.messages[j - 1], files)
			if left_error != .None || right_error != .None {return .Invalid_Value}
			if !retained_program_position_before(left, right) {break}
			sink.messages[j], sink.messages[j - 1] = sink.messages[j - 1], sink.messages[j]
		}
	}
	write := 0
	for i in 0..<sink.message_count {
		current := sink.messages[i]
		same := false
		if write > 0 {
			left, left_error := retained_program_position(sink.messages[write - 1], files)
			right, right_error := retained_program_position(current, files)
			if left_error != .None || right_error != .None {return .Invalid_Value}
			same = left.file == right.file && left.offset == right.offset &&
			       left.line == right.line && left.column == right.column
		}
		if same {
			previous := &sink.messages[write - 1]
			if len(current.notes) != 0 {
				if len(previous.notes) > len(sink.notes) - sink.note_count ||
				   len(current.notes) > len(sink.notes) - sink.note_count - len(previous.notes) {
					return .Exhausted
				}
				start := sink.note_count
				for note in previous.notes {
					sink.notes[sink.note_count] = note
					sink.note_count += 1
				}
				for note in current.notes {
					duplicate := false
					for old in sink.notes[start:sink.note_count] {
						if old == note {duplicate = true; break}
					}
					if !duplicate {
						sink.notes[sink.note_count] = note
						sink.note_count += 1
					}
				}
				previous.notes = sink.notes[start:sink.note_count]
			}
			continue
		}
		sink.messages[write] = current
		write += 1
	}
	sink.message_count = write
	return .None
}

@(private="package", require_results)
retained_program_recorded :: proc(stage: Retained_Program_Stage, kind: syntax.Kind, sink: ^Retained_Diagnostic_Sink, files: []Retained_Declaration_File) -> (Retained_Program_Result, Error) {
	if sink == nil || sink.message_count == 0 {return {}, .Invalid_Value}
	if error := retained_program_sort_findings(sink, files); error != .None {return {}, error}
	return {stage = stage, first = sink.messages[0].primary, first_kind = kind}, .Uncovered_Construct
}
