package semantic

import "../diagnostic"
import "core:mem"

@(private="package")
Retained_Diagnostic_Storage :: struct {
	backing: mem.Allocator,
	blocks: [dynamic][]u8,
}

@(private="package")
retained_diagnostic_storage_allocator :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	storage := (^Retained_Diagnostic_Storage)(data)
	#partial switch mode {
	case .Alloc, .Alloc_Non_Zeroed:
		if len(storage.blocks) == max(int) || reserve(&storage.blocks, len(storage.blocks) + 1) != nil {
			return nil, .Out_Of_Memory
		}
		block, error := storage.backing.procedure(storage.backing.data, mode, size, alignment, old_memory, old_size, loc)
		if error != nil || len(block) != size {
			if block != nil {_ = mem.free_bytes(block, storage.backing)}
			return nil, error if error != nil else .Out_Of_Memory
		}
		append(&storage.blocks, block)
		return block, nil
	case .Free:
		return nil, nil
	case:
		return nil, .Mode_Not_Implemented
	}
}

@(private="package")
retained_diagnostic_storage_destroy :: proc(storage: ^Retained_Diagnostic_Storage) {
	for i := len(storage.blocks) - 1; i >= 0; i -= 1 {_ = mem.free_bytes(storage.blocks[i], storage.backing)}
	if storage.blocks != nil {delete(storage.blocks)}
	storage^ = {}
}

@(private="package", require_results)
retained_diagnostic_capacity :: proc(current, required, initial: int) -> int {
	capacity := max(current, initial)
	for capacity < required {
		if capacity > max(int) / 2 {return required}
		capacity *= 2
	}
	return capacity
}

@(private="package", require_results)
retained_diagnostic_reserve :: proc(sink: ^Retained_Diagnostic_Sink, messages, labels, notes, text: int) -> Error {
	if sink == nil || messages < 0 || labels < 0 || notes < 0 || text < 0 ||
	   sink.message_count < 0 || sink.message_count > len(sink.messages) ||
	   sink.label_count < 0 || sink.label_count > len(sink.labels) ||
	   sink.note_count < 0 || sink.note_count > len(sink.notes) ||
	   sink.text_count < 0 || sink.text_count > len(sink.text) {return .Invalid_Value}
	if messages > max(int) - sink.message_count || labels > max(int) - sink.label_count ||
	   notes > max(int) - sink.note_count || text > max(int) - sink.text_count {return .Exhausted}
	message_size := sink.message_count + messages
	label_size := sink.label_count + labels
	note_size := sink.note_count + notes
	text_size := sink.text_count + text
	if message_size <= len(sink.messages) && label_size <= len(sink.labels) &&
	   note_size <= len(sink.notes) && text_size <= len(sink.text) {return .None}
	if sink.growth_allocator.procedure == nil {return .Exhausted}
	next_messages, next_labels := sink.messages, sink.labels
	next_notes, next_text := sink.notes, sink.text
	if message_size > len(next_messages) {
		size := retained_diagnostic_capacity(len(next_messages), message_size, 8)
		if size > max(int) / size_of(diagnostic.Message) {return .Too_Large}
		next_messages = make([]diagnostic.Message, size, sink.growth_allocator)
		if len(next_messages) != size {return .Allocation_Failed}
		copy(next_messages, sink.messages[:sink.message_count])
	}
	if label_size > len(next_labels) {
		size := retained_diagnostic_capacity(len(next_labels), label_size, 8)
		if size > max(int) / size_of(diagnostic.Label) {return .Too_Large}
		next_labels = make([]diagnostic.Label, size, sink.growth_allocator)
		if len(next_labels) != size {return .Allocation_Failed}
		copy(next_labels, sink.labels[:sink.label_count])
	}
	if note_size > len(next_notes) {
		size := retained_diagnostic_capacity(len(next_notes), note_size, 8)
		if size > max(int) / size_of(string) {return .Too_Large}
		next_notes = make([]string, size, sink.growth_allocator)
		if len(next_notes) != size {return .Allocation_Failed}
		copy(next_notes, sink.notes[:sink.note_count])
	}
	if text_size > len(next_text) {
		size := retained_diagnostic_capacity(len(next_text), text_size, 256)
		next_text = make([]u8, size, sink.growth_allocator)
		if len(next_text) != size {return .Allocation_Failed}
		copy(next_text, sink.text[:sink.text_count])
	}
	sink.messages, sink.labels, sink.notes, sink.text = next_messages, next_labels, next_notes, next_text
	return .None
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
	text_size := 0
	for value in ([?]string{message.code, message.message, message.help}) {
		if len(value) > max(int) - text_size {return .Exhausted}
		text_size += len(value)
	}
	for label in message.labels {
		if len(label.message) > max(int) - text_size {return .Exhausted}
		text_size += len(label.message)
	}
	for note in message.notes {
		if len(note) > max(int) - text_size {return .Exhausted}
		text_size += len(note)
	}
	if error := retained_diagnostic_reserve(sink, 1, len(message.labels), len(message.notes), text_size); error != .None {return error}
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
