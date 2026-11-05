package semantic

import "../diagnostic"
import "core:mem"

Retained_Diagnostic_Sink :: struct {
	messages: []diagnostic.Message,
	labels: []diagnostic.Label,
	notes: []string,
	text: []u8,
	message_count: int,
	label_count: int,
	note_count: int,
	text_count: int,
	error_limit: int,
	error_count: int,
	budget_stopped: bool,
	warnings_as_errors: bool,
	growth_allocator: mem.Allocator,
}
