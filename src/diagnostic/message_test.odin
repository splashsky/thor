package diagnostic

import "../source"
import "core:mem"
import "core:testing"

@(test)
budget_counts_errors_before_stopping_and_retains_warnings :: proc(t: ^testing.T) {
	budget := Budget{limit = 2}
	testing.expect(t, budget_accept(&budget, .Warning))
	testing.expect(t, budget_accept(&budget, .Error))
	testing.expect(t, budget_accept(&budget, .Error))
	testing.expect(t, budget_accept(&budget, .Warning))
	testing.expect(t, !budget_accept(&budget, .Error))
	testing.expect(t, !budget_accept(&budget, .Warning))
	testing.expect_value(t, budget.errors, 2)
	testing.expect(t, budget.stopped)
}

@(test)
render_locations_labels_notes_and_help :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(2, "input", "a\r\nλ\t🙂\nz", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	other, other_error := source.create_snapshot(1, "other", "declaration", context.allocator)
	if !testing.expect_value(t, other_error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&other)
	snapshots := [?]source.Snapshot{snapshot, other}
	labels := [?]Label{{source.Span{1, 0, 1}, "first declared here"}}
	notes := [?]string{"Types must match."}
	message := Message{
		code = "E100",
		severity = .Error,
		primary = source.Span{2, 5, 6},
		message = "Expected a number.",
		labels = labels[:],
		notes = notes[:],
		help = "Use a numeric value.",
	}
	expected := "input(2:2): error [E100]: Expected a number.\n  other(1:1): first declared here\n  note: Types must match.\n  help: Use a numeric value.\n"
	buffer: [512]u8
	required, measure_error := measure_text(message, snapshots[:])
	written, render_error := render_text(message, snapshots[:], buffer[:])
	testing.expect_value(t, measure_error, Render_Error.None)
	testing.expect_value(t, render_error, Render_Error.None)
	testing.expect_value(t, required, len(expected))
	testing.expect_value(t, written, required)
	testing.expect_value(t, string(buffer[:written]), expected)
}

@(test)
location_only_labels_render_bare :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "x := 1\nx := 2\n", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	snapshots := [?]source.Snapshot{snapshot}
	labels := [?]Label{{source.Span{1, 0, 1}, ""}}
	message := Message{
		code = "SEM001",
		severity = .Error,
		primary = source.Span{1, 7, 8},
		message = "Redeclaration of 'x' in this scope",
		labels = labels[:],
	}
	testing.expect(t, validate(message), "location-only labels are valid")
	expected := "input(2:1): error [SEM001]: Redeclaration of 'x' in this scope\n  input(1:1)\n"
	buffer: [512]u8
	required, measure_error := measure_text(message, snapshots[:])
	written, render_error := render_text(message, snapshots[:], buffer[:])
	testing.expect_value(t, measure_error, Render_Error.None)
	testing.expect_value(t, render_error, Render_Error.None)
	testing.expect_value(t, required, len(expected))
	testing.expect_value(t, written, required)
	testing.expect_value(t, string(buffer[:written]), expected)
}

@(test)
driver_findings_preserve_severity :: proc(t: ^testing.T) {
	severities := [?]Severity{.Error, .Warning, .Info}
	expected := [?]string{
		"error [D100]: Check the input.\n",
		"warning [D100]: Check the input.\n",
		"info [D100]: Check the input.\n",
	}
	for severity, i in severities {
		message := Message{code = "D100", severity = severity, message = "Check the input."}
		buffer: [128]u8
		written, error := render_text(message, nil, buffer[:])
		testing.expect_value(t, error, Render_Error.None)
		testing.expect_value(t, string(buffer[:written]), expected[i])
	}
}

@(test)
small_buffers_return_required_size_without_writes :: proc(t: ^testing.T) {
	message := Message{code = "E100", message = "Use a valid value."}
	buffer: [8]u8
	for &b in buffer {
		b = 0xa5
	}
	required, measure_error := measure_text(message, nil)
	written, error := render_text(message, nil, buffer[:])
	testing.expect_value(t, measure_error, Render_Error.None)
	testing.expect_value(t, error, Render_Error.Insufficient_Buffer)
	testing.expect_value(t, written, required)
	for b in buffer {
		testing.expect_value(t, b, u8(0xa5))
	}
	large: [128]u8
	for &b in large {
		b = 0xa5
	}
	count, success := render_text(message, nil, large[:])
	testing.expect_value(t, success, Render_Error.None)
	testing.expect_value(t, count, required)
	for b in large[count:] {
		testing.expect_value(t, b, u8(0xa5))
	}
}

@(test)
invalid_messages_and_locations_leave_output_untouched :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "λ", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	snapshots := [?]source.Snapshot{snapshot}
	bad_labels := [?]Label{{{}, "Missing source."}}
	bad_notes := [?]string{""}
	invalid_severity := 99
	invalid_messages := [?]Message{
		{message = "No code."},
		{code = "E100"},
		{code = "E\n100", message = "Invalid code."},
		{code = "E100", message = "Invalid driver span.", primary = source.Span{0, 1, 1}},
		{code = "E100", message = "Invalid severity.", severity = Severity(invalid_severity)},
		{code = "E100", message = "Invalid label.", labels = bad_labels[:]},
		{code = "E100", message = "Invalid note.", notes = bad_notes[:]},
	}
	buffer := [?]u8{11, 22, 33, 44}
	for message in invalid_messages {
		written, render_error := render_text(message, snapshots[:], buffer[:])
		testing.expect_value(t, written, 0)
		testing.expect_value(t, render_error, Render_Error.Invalid_Message)
	}
	for span in ([?]source.Span{{2, 0, 0}, {1, 0, 3}, {1, 1, 2}}) {
		message := Message{code = "E100", message = "Check this value.", primary = span}
		written, render_error := render_text(message, snapshots[:], buffer[:])
		testing.expect_value(t, written, 0)
		testing.expect_value(t, render_error, Render_Error.Invalid_Source)
	}
	labels := [?]Label{{source.Span{2, 0, 0}, "Related value."}}
	message := Message{code = "E100", message = "Check this value.", labels = labels[:]}
	_, label_error := render_text(message, snapshots[:], buffer[:])
	testing.expect_value(t, label_error, Render_Error.Invalid_Source)
	testing.expect_value(t, buffer, ([4]u8{11, 22, 33, 44}))
	duplicates := [?]source.Snapshot{snapshot, snapshot}
	message.primary = source.Span{1, 0, 2}
	_, duplicate_error := measure_text(message, duplicates[:])
	testing.expect_value(t, duplicate_error, Render_Error.Invalid_Source)
}

@(test)
control_bytes_and_invalid_encoding_cannot_inject_output :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input\n", "x", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {
		return
	}
	defer source.destroy_snapshot(&snapshot)
	snapshots := [?]source.Snapshot{snapshot}
	message := Message{code = "E100", primary = source.Span{1, 0, 1}, message = "\x1b[31mline\nλ\xff\u202e"}
	buffer: [256]u8
	written, render_error := render_text(message, snapshots[:], buffer[:])
	testing.expect_value(t, render_error, Render_Error.None)
	testing.expect_value(t, string(buffer[:written]), "input\\x0A(1:1): error [E100]: \\x1B[31mline\\x0Aλ\\xFF\\xE2\\x80\\xAE\n")
}

@(test)
rendering_never_uses_the_context_allocator :: proc(t: ^testing.T) {
	message := Message{code = "E100", message = "Use a valid value."}
	buffer: [128]u8
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required, measure_error := measure_text(message, nil)
	written, render_error := render_text(message, nil, buffer[:])
	context.allocator = previous
	testing.expect_value(t, measure_error, Render_Error.None)
	testing.expect_value(t, render_error, Render_Error.None)
	testing.expect_value(t, required, written)
}

@(test)
ordering_uses_source_then_location_severity_code_and_sequence :: proc(t: ^testing.T) {
	base := Entry{message = Message{code = "E200", severity = .Warning, primary = source.Span{7, 10, 12}, message = "Check the value."}, sequence = 4}
	earlier := [?]Entry{base, base, base, base, base}
	earlier[0].message.primary.file = 6
	earlier[1].message.primary.start = 9
	earlier[2].message.severity = .Error
	earlier[3].message.code = "E100"
	earlier[4].sequence = 3
	for entry in earlier {
		testing.expect_value(t, compare(entry, base), -1)
		testing.expect_value(t, compare(base, entry), 1)
		testing.expect_value(t, compare(entry, entry), 0)
	}
	testing.expect_value(t, compare(base, base), 0)
}
