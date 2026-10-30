package driver

import "core:testing"

@(test)
empty_array_default_goal_does_not_escape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: [2]int = {}) {}\nA :: [2]int{}\nmain :: proc() { f() }\n")
	if !ok { return }
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {
		testing.expect_value(t, c.messages[0].message, "'[2]int{}' is not a compile-time known constant")
	}
}

// Array, slice, and map composite entry checking: entries
// convert, counts and designators report, and type names in
// variable declarations report the assign-a-type shape.

@(test)
composite_array_entry_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, \"s\"}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(51))
}

@(test)
composite_array_few_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Expected 3 values for this array literal, got 2")
}

@(test)
composite_array_extra_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3, 4}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Index 3 is out of bounds (>= 3) for array literal")
}

@(test)
composite_array_designator_bound_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{5 = 1}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Index 5 is out of bounds (0..<3) for array literal")
}

@(test)
composite_array_designator_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nI :: 1\nmain :: proc() {\na := [3]int{I = 5, I = 6}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Duplicate field index 1 for array literal")
}

@(test)
composite_array_designator_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := 0\na := [3]int{x = 1}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Expected a constant integer as an array field")
}

@(test)
composite_array_clean_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_map_key_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "#+feature dynamic-literals\npackage main\nmain :: proc() {\nm := map[string]int{1 = 2}\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
}

@(test)
composite_map_value_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "#+feature dynamic-literals\npackage main\nmain :: proc() {\nm := map[string]int{\"a\" = \"s\"}\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
composite_map_positional_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "#+feature dynamic-literals\npackage main\nmain :: proc() {\nm := map[string]int{\"a\"}\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Only 'field = value' elements are allowed in a map literal")
}

@(test)
composite_map_clean_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "#+feature dynamic-literals\npackage main\nmain :: proc() {\nm := map[string]int{\"a\" = 1}\n_ = m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_array_splice_converts_past_count :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntwo :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\na := [1]int{two(7)}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'two(7)' of type 'bool' to 'int' in an array literal")
}

@(test)
composite_slice_designator_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nI :: 1\nmain :: proc() {\ns := []int{I = 5, I = 6}\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Duplicate field index 1 for slice literal")
}

@(test)
composite_array_poisoned_continues :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{x, \"s\", 3}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
composite_array_oob_designator_repeats_bounds :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{5 = 1, 5 = 2}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Index 5 is out of bounds (0..<3) for array literal")
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Index 5 is out of bounds (0..<3) for array literal")
}

@(test)
composite_array_keyed_poisoned_continues :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{x = 1, \"s\"}\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Mixture of 'field = value' and value elements in a literal is not allowed")
}

@(test)
call_type_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nf :: proc(v: S) {}\nmain :: proc() {\nf(S)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'S', a type, to a procedure argument")
	testing.expect_value(t, c.messages[0].primary.start, u64(72))
	testing.expect_value(t, c.messages[0].primary.end, u64(73))
}

@(test)
declare_type_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nx := S\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type 'S' to variable 'x'")
	testing.expect_value(t, c.messages[0].primary.start, u64(56))
	testing.expect_value(t, c.messages[0].primary.end, u64(57))
}

@(test)
declare_type_value_annotated_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nx: S = S\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type 'S' to variable 'x'")
}

@(test)
declare_type_alias_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nA :: S\nv := A{x = 1}\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
blank_type_value_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\n_ = S\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_array_inferred_iterates :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\nfor x, y, z in a {\n_, _, _ = x, y, z\n}\n}\n")
	if !ok {
		return
	}
	// A clean inferred array carries its type, so the header
	// reports arity and binds what fits.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a maximum of 2 identifiers, got 3")
	testing.expect_value(t, c.messages[1].code, "SEM025")
}

@(test)
composite_array_inferred_indexes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\nx := a[5]\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
}

@(test)
composite_array_poisoned_stays_quiet :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, nosuch, 3}\nx := a[0]\n_ = x\n}\n")
	if !ok {
		return
	}
	// The entry finding already reported, so uses of the
	// poisoned literal stay quiet.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}
