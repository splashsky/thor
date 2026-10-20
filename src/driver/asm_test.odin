package driver

import "../source"
import "core:testing"

// Inline assembly keeps the full-unit gate closed. Templates retain an
// explicit `Asm_Template` node with a token-only body region, and groups
// retain `Asm_Group` nodes; both count as tracked opaque handoffs because
// mnemonic and encoding validation belongs to checking against the explicit
// target description. Nothing `asm` reaches semantic input. See
// `docs/internal/asm-boundary.md` for reference probes.

@(test)
asm_declaration_discharges_body_as_a_tracked_handoff :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nmy_asm :: asm() {\n}\nmain :: proc() {\nmy_asm()\n}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect(t, !fixture.result.complete)
	testing.expect(t, fixture.result.regions_opaque >= 1)
	testing.expect_value(t, unit_entry_count(&fixture, .Asm_Body), 1)
	testing.expect_value(t, fixture.result.regions_discharged, fixture.result.regions_found)
}

@(test)
asm_signatures_discharge_without_validating_targets :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nmy_asm :: asm(x: i32) -> i32 {\n}\nmain :: proc() {\nmy_asm(1)\n}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect(t, !fixture.result.complete)
	testing.expect(t, fixture.result.regions_opaque >= 1)
	testing.expect_value(t, unit_entry_count(&fixture, .Asm_Body), 1)
}

@(test)
asm_statement_groups_keep_the_gate_closed :: proc(t: ^testing.T) {
	fixture: Unit_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_unit(t, "package main\nmain :: proc() {\nasm {\nx\n}\n}\n", &fixture) {
		return
	}
	testing.expect(t, !fixture.result.has_errors)
	testing.expect(t, !fixture.result.complete)
	testing.expect(t, fixture.result.regions_opaque >= 1)
}
