package semantic

import "../diagnostic"
import "core:testing"

@(test)
retained_diagnostics_copy_records_and_keep_order :: proc(t: ^testing.T) {
	messages: [2]diagnostic.Message
	labels: [1]diagnostic.Label
	notes: [1]string
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
	spelling := [5]u8{'f', 'i', 'r', 's', 't'}
	borrowed_labels := [1]diagnostic.Label{{{1, 0, 1}, string(spelling[:])}}
	borrowed_notes := [1]string{string(spelling[:])}
	first := diagnostic.Message{"SEM025", .Error, {1, 2, 3}, string(spelling[:]), borrowed_labels[:], borrowed_notes[:], ""}
	testing.expect_value(t, retained_record_diagnostic(&sink, first), Error.None)
	testing.expect_value(t, retained_record_diagnostic(&sink, diagnostic.Message{"SEM025", .Warning, {1, 3, 4}, "second", nil, nil, ""}), Error.None)
	spelling[0] = 'x'
	borrowed_labels[0].span.start = 10
	borrowed_notes[0] = "changed"
	testing.expect_value(t, sink.message_count, 2)
	testing.expect_value(t, messages[0].message, "first")
	testing.expect_value(t, messages[0].labels[0].message, "first")
	testing.expect_value(t, messages[0].labels[0].span.start, u64(0))
	testing.expect_value(t, messages[0].notes[0], "first")
	testing.expect_value(t, messages[1].message, "second")
	testing.expect_value(t, messages[1].severity, diagnostic.Severity.Warning)
}

@(test)
retained_diagnostics_exhaustion_preserves_recorded_prefix :: proc(t: ^testing.T) {
	messages: [2]diagnostic.Message
	labels: [1]diagnostic.Label
	notes: [1]string
	text: [64]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = text[:]}
	first := diagnostic.Message{"SEM025", .Error, {1, 0, 1}, "first", nil, nil, ""}
	testing.expect_value(t, retained_record_diagnostic(&sink, first), Error.None)
	before := sink
	for limit in 0..<4 {
		trial := before
		switch limit {
		case 0: trial.messages = trial.messages[:1]
		case 1: trial.labels = trial.labels[:0]
		case 2: trial.notes = trial.notes[:0]
		case 3: trial.text = trial.text[:trial.text_count]
		}
		borrowed_labels := [1]diagnostic.Label{{{1, 1, 2}, "label"}}
		borrowed_notes := [1]string{"note"}
		finding := diagnostic.Message{"SEM025", .Error, {1, 1, 2}, "second", borrowed_labels[:], borrowed_notes[:], ""}
		testing.expect_value(t, retained_record_diagnostic(&trial, finding), Error.Exhausted)
		testing.expect_value(t, trial.message_count, before.message_count)
		testing.expect_value(t, trial.label_count, before.label_count)
		testing.expect_value(t, trial.note_count, before.note_count)
		testing.expect_value(t, trial.text_count, before.text_count)
		testing.expect_value(t, messages[0].message, "first")
	}
	testing.expect_value(t, retained_record_diagnostic(&sink, diagnostic.Message{}), Error.Invalid_Value)
}
