package thor

import "core:testing"

import "../driver"

@(test)
checker_flags_validate_and_preserve_values :: proc(t: ^testing.T) {
	parsed, error := parse_arguments([]string{"thor", "check", "input", "--no-entry-point", "-define:FEATURE=not_a_literal", "-custom-attribute:first, second", "--integer-division-by-zero:SeLf"})
	defer destroy_arguments(&parsed)
	testing.expect_value(t, error, Argument_Error.None)
	testing.expect(t, parsed.options.no_entry_point && parsed.options.custom_attributes_present)
	testing.expect_value(t, parsed.options.integer_division_by_zero, driver.Integer_Division_By_Zero.Self)
	if testing.expect_value(t, len(parsed.definitions), 1) {
		testing.expect_value(t, parsed.definitions[0].name, "FEATURE")
		testing.expect_value(t, parsed.definitions[0].value, "not_a_literal")
	}
	if testing.expect_value(t, len(parsed.custom_attributes), 2) {
		testing.expect_value(t, parsed.custom_attributes[0], "first")
		testing.expect_value(t, parsed.custom_attributes[1], "second")
	}
}

@(test)
checker_flags_never_authorize_an_unchecked_success :: proc(t: ^testing.T) {
	definitions := [?]driver.Definition{{"FEATURE", "true"}}
	options := [?]driver.Check_Options{
		{no_entry_point = true},
		{no_rtti = true},
		{definitions = definitions[:]},
		{custom_attributes_present = true},
		{integer_division_by_zero = .Zero},
		{strict_style = true},
		{vet = {.Unused_Variables}},
	}

	@(test)
	vet_group_selects_reference_bits :: proc(t: ^testing.T) {
		parsed, error := parse_arguments([]string{"thor", "check", "input", "--vet", "-vet-style", "-vet-semicolon", "-vet-tabs"})
		defer destroy_arguments(&parsed)
		testing.expect_value(t, error, Argument_Error.None)
		testing.expect(t, .Unused_Variables in parsed.options.vet && .Deprecated in parsed.options.vet)
		testing.expect(t, .Style in parsed.options.vet && .Semicolon in parsed.options.vet && .Tabs in parsed.options.vet)
		testing.expect(t, .Unused_Procedures not_in parsed.options.vet && .Using_Parameter not_in parsed.options.vet)
	}
	os, arch := host_build_words()
	for option in options {
		clean := driver.compose_source("input.odin", "package main\nmain :: proc() {}\n", context.allocator, driver.Build_Config{os, arch}, options = option)
		testing.expect_value(t, clean.tool_failure, "check-options")
		driver.destroy_source_result(&clean)
		broken := driver.compose_source("input.odin", "package main\nbroken :: ;\n", context.allocator, driver.Build_Config{os, arch}, options = option)
		testing.expect(t, broken.tool_failure == "" && broken.has_errors && broken.parse_phase)
		driver.destroy_source_result(&broken)
	}
}
