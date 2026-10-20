package semantic

import "../diagnostic"
import "core:testing"

@(private="package")
body_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
body_return :: Body_Stmt{kind = .Return}

@(test)
bodies_require_return_on_falloff :: proc(t: ^testing.T) {
	diagnostics: body_case
	empty: [0]Body_Stmt
	found, check_error := check_proc_body("a", empty[:], 1, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM023")
	testing.expect_value(t, diagnostics.messages[0].message, "Missing return statement at the end of the procedure 'a'")
	returned := [?]Body_Stmt{body_return}
	clean: body_case
	clean_found, clean_error := check_proc_body("a", returned[:], 1, {}, clean.messages[:], clean.labels[:], clean.text[:])
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	named: body_case
	named_found, named_error := check_proc_body("k", empty[:], 1, {}, named.messages[:], named.labels[:], named.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named.messages[0].code, "SEM023")
	void: body_case
	void_found, void_error := check_proc_body("main", empty[:], 0, {}, void.messages[:], void.labels[:], void.text[:])
	testing.expect_value(t, void_error, Error.None)
	testing.expect_value(t, void_found, 0)
}

@(test)
bodies_fold_branches :: proc(t: ^testing.T) {
	then := [?]Body_Stmt{body_return}
	otherwise := [?]Body_Stmt{body_return}
	both := [?]Body_Stmt{{kind = .If, then_body = then[:], else_body = otherwise[:]}}
	testing.expect(t, body_completes(both[:]))
	one_sided := [?]Body_Stmt{{kind = .If, then_body = then[:]}}
	testing.expect(t, !body_completes(one_sided[:]))
	conditional := [?]Body_Stmt{{kind = .Loop, loop_body = then[:]}}
	testing.expect(t, !body_completes(conditional[:]))
	forever := [?]Body_Stmt{{kind = .Loop, loop_body = then[:], infinite = true}}
	testing.expect(t, body_completes(forever[:]))
	broken := [?]Body_Stmt{{kind = .Plain}}
	spinning := [?]Body_Stmt{{kind = .Loop, loop_body = broken[:], infinite = true}}
	testing.expect(t, !body_completes(spinning[:]))
	diverged := [?]Body_Stmt{{kind = .Diverge}}
	testing.expect(t, body_completes(diverged[:]))
}

@(test)
bodies_fold_switches :: proc(t: ^testing.T) {
	returned := [?]Body_Stmt{body_return}
	clauses := [?]Body_Case{{body = returned[:]}, {body = returned[:]}}
	covered := [?]Body_Stmt{{kind = .Switch, cases = clauses[:], has_default = true}}
	testing.expect(t, body_completes(covered[:]))
	open := [?]Body_Stmt{{kind = .Switch, cases = clauses[:]}}
	testing.expect(t, !body_completes(open[:]))
	empty := [?]Body_Stmt{}
	gapped := [?]Body_Case{{body = returned[:]}, {body = empty[:]}}
	hollow := [?]Body_Stmt{{kind = .Switch, cases = gapped[:], has_default = true}}
	testing.expect(t, !body_completes(hollow[:]))
	through := [?]Body_Stmt{{kind = .Fallthrough}}
	chained := [?]Body_Case{{body = through[:]}, {body = returned[:]}}
	linked := [?]Body_Stmt{{kind = .Switch, cases = chained[:], has_default = true}}
	testing.expect(t, body_completes(linked[:]))
}

@(test)
bodies_fold_when_on_constants :: proc(t: ^testing.T) {
	then := [?]Body_Stmt{body_return}
	taken := [?]Body_Stmt{{kind = .When, taken = .True, then_body = then[:]}}
	testing.expect(t, body_completes(taken[:]))
	skipped := [?]Body_Stmt{{kind = .When, taken = .False, then_body = then[:]}}
	testing.expect(t, !body_completes(skipped[:]))
	otherwise := [?]Body_Stmt{body_return}
	live_else := [?]Body_Stmt{{kind = .When, taken = .Unknown, then_body = then[:], else_body = otherwise[:]}}
	testing.expect(t, body_completes(live_else[:]))
	folded := [?]Body_Stmt{{kind = .When, taken = .False, then_body = then[:], else_body = otherwise[:]}}
	testing.expect(t, body_completes(folded[:]))
	live := [?]Body_Stmt{{kind = .When, taken = .Unknown, then_body = then[:]}}
	testing.expect(t, !body_completes(live[:]))
	diagnostics: body_case
	found, check_error := check_proc_body("j", live[:], 1, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM023")
}
