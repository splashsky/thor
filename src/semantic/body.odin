package semantic

import "../diagnostic"
import "../source"

// Procedure-body return completion (see body-checking.md). The driver
// classifies each statement; this stage folds the control-flow tree
// into one completion predicate matching the reference: sequential
// bodies complete when any statement completes, `if` needs an else
// with both sides completing and never folds constants, `when` folds
// on the driver's constant, only unconditional loops inherit their
// body's completion, and switches need a default with every case
// completing. `panic` and no-return calls diverge, `fallthrough`
// transfers into the next case, and named results exempt the body.

// Folded `when` condition answered by the driver, which already
// reported non-constant conditions through check_when.
Body_When :: enum {
	Unknown, // Non-constant; behaves like `if`.
	True, // Only the then branch counts.
	False, // Only the else branch counts.
}

// One control-flow shape classified by the driver.
Body_Kind :: enum {
	Plain, // Any statement that falls through to the next one.
	Return, // `return` with any arity.
	Diverge, // `panic` and calls to no-return procedures.
	Fallthrough, // Transfers into the next case, which decides.
	If, // Needs an else with both sides completing.
	When, // Folds on the driver's constant.
	Loop, // Only unconditional loops inherit completion.
	Switch, // Needs a default with every case completing.
}

// One `switch` clause body, including the default clause when the
// driver sets has_default on the statement.
Body_Case :: struct {
	body: []Body_Stmt,
}

// One classified statement. Branch bodies borrow the driver's
// statement storage for the duration of the call and are never
// retained.
Body_Stmt :: struct {
	kind:        Body_Kind,
	then_body:   []Body_Stmt,
	else_body:   []Body_Stmt,
	taken:        Body_When,
	loop_body:   []Body_Stmt,
	infinite:    bool,
	cases:       []Body_Case,
	has_default: bool,
}

// Answers whether a statement sequence always returns or diverges
// before falling off the end: only the final statement decides,
// since earlier completions fall into the code that follows them.
// Pure: no diagnostics, no state.
body_completes :: proc(stmts: []Body_Stmt) -> bool {
	if len(stmts) == 0 {
		return false
	}
	return stmt_completes(stmts[len(stmts) - 1])
}

@(private="package")
stmt_completes :: proc(stmt: Body_Stmt) -> bool {
	switch stmt.kind {
	case .Return, .Diverge, .Fallthrough:
		return true
	case .If:
		return body_completes(stmt.then_body) && body_completes(stmt.else_body)
	case .When:
		switch stmt.taken {
		case .True:
			return body_completes(stmt.then_body)
		case .False:
			return body_completes(stmt.else_body)
		case .Unknown:
			return body_completes(stmt.then_body) && body_completes(stmt.else_body)
		}
	case .Loop:
		return stmt.infinite && body_completes(stmt.loop_body)
	case .Switch:
		if !stmt.has_default {
			return false
		}
		for clause in stmt.cases {
			if !body_completes(clause.body) {
				return false
			}
		}
		return true
	case .Plain:
		return false
	}
	return false
}

// Checks a procedure body for return completion: procedures with
// results must return or diverge on every path, including when
// every result binds a name. The span points at the closing brace.
// Missing-return violations report SEM023. Checking borrows the
// driver's statement tree for the call and retains nothing.
@(require_results)
check_proc_body :: proc(name: string, stmts: []Body_Stmt, result_count: int, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if result_count <= 0 {
		return drained(&state)
	}
	if body_completes(stmts) {
		return drained(&state)
	}
	emit_missing_return(&state, span, name)
	return drained(&state)
}

// SEM023 emitters: procedure-body violations.
@(private="package")
emit_missing_return :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Missing return statement at the end of the procedure '", name, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM023", .Error, span, message, nil, nil, "Add a return on every path."})
}
