package driver

import "../source"
import "core:testing"

@(test)
discharge_preserves_diagnostics_from_distinct_regions :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nA :: struct #field_align(2) {x: u8}\nB :: struct #field_align(2) {y: u8}\nmain :: proc() {}\n"
	if !make_unit(t, text, &fixture) {return}
	testing.expect(t, fixture.result.complete)
	testing.expect(t, fixture.result.api_ok)
	testing.expect_value(t, fixture.result.diagnostics, 2)
	testing.expect_value(t, fixture.messages[0].code, "PAR091")
	testing.expect_value(t, fixture.messages[0].primary.start, u64(26))
	testing.expect_value(t, fixture.messages[1].code, "PAR091")
	testing.expect_value(t, fixture.messages[1].primary.start, u64(62))
}

@(test)
discharge_short_diagnostic_buffer_fails_closed :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nA :: struct #field_align(2) {x: u8}\nB :: struct #field_align(2) {y: u8}\n"
	if !make_unit(t, text, &fixture, message_cap = 1) {return}
	testing.expect(t, !fixture.result.complete)
	testing.expect(t, !fixture.result.api_ok)
	testing.expect(t, fixture.result.capacity_exceeded)
	testing.expect_value(t, fixture.result.diagnostics, 1)
	testing.expect_value(t, fixture.messages[0].code, "PAR091")
}

@(test)
discharge_orders_mixed_errors_and_warnings :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package main\nA :: struct #field_align(2) {x: u8}\nbad :: 1 + ;\nB :: struct #field_align(2) {y: u8}\n"
	if !make_unit(t, text, &fixture) {return}
	testing.expect(t, fixture.result.has_errors)
	testing.expect(t, fixture.result.api_ok)
	testing.expect_value(t, fixture.result.diagnostics, 3)
	testing.expect_value(t, fixture.messages[0].code, "PAR091")
	testing.expect_value(t, fixture.messages[1].code, "PAR013")
	testing.expect_value(t, fixture.messages[2].code, "PAR091")
}
