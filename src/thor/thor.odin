package thor

import "core:mem"

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../driver"
import "../diagnostic"

// Exit codes are stable: clean checks pass, findings and tool
// failures fail, unusable arguments are usage errors.
EXIT_CLEAN   :: 0
EXIT_FAILURE :: 1
EXIT_USAGE   :: 2

// Largest accepted source file in bytes. Larger files fail as
// tool errors, never as language findings.
MAX_FILE_BYTES :: 1 << 20

// Largest accepted finding count per run. Deeper trouble fails
// as a tool error once the buffer is exhausted.
MAX_FINDINGS :: 2048

// Usage line written on argument errors.
USAGE :: "usage: thor check <file>\n"

// Parsed command line. `command` is always "check" and `path`
// names the source file when parsing succeeds.
Arguments :: struct {
	command: string,
	path:    string,
}

// How command-line parsing failed.
Argument_Error :: enum {
	None,
	Missing_Command,
	Unknown_Command,
	Missing_Path,
	Extra_Arguments,
}

// Parses `os.args` including the program name. Only
// `thor check <file>` is accepted; anything else explains
// itself through the returned error.
@(private="package", require_results)
parse_arguments :: proc(args: []string) -> (parsed: Arguments, error: Argument_Error) {
	if len(args) < 2 {
		return {}, .Missing_Command
	}
	if args[1] != "check" {
		return {}, .Unknown_Command
	}
	if len(args) < 3 {
		return {}, .Missing_Path
	}
	if len(args) > 3 {
		return {}, .Extra_Arguments
	}
	return Arguments{command = "check", path = args[2]}, .None
}

// Owned result of checking one source text. `messages` holds
// `finding_count` findings in stage order (lexical, input,
// outline, discharge) followed by scratch. `tool_failure`
// names the failing stage when the pipeline itself broke
// ("snapshot", "allocate", "workspace", "lex", "normalize",
// "outline", "discharge") and is empty otherwise. The bundle
// is valid until `check_free`.
Check_Bundle :: struct {
	snapshot:      source.Snapshot,
	messages:      []diagnostic.Message,
	finding_count: int,
	has_errors:    bool,
	complete:      bool,
	tool_failure:  string,
	allocator:     mem.Allocator,
}

// Releases a bundle: the snapshot, the findings, and every
// scratch buffer the pipeline allocated.
@(private="package")
check_free :: proc(bundle: ^Check_Bundle) {
	if bundle.snapshot != nil {
		source.destroy_snapshot(&bundle.snapshot)
	}
	if bundle.messages != nil {
		delete(bundle.messages, bundle.allocator)
	}
	bundle^ = {}
}

// Checks one source text through snapshot, scan, normalize,
// outline, and discharge. Finding buffers are sliced forward
// per stage, so every stage's diagnostics survive in order.
// Stages that cannot run leave `tool_failure` set.
@(private="package", require_results)
check_text :: proc(name, text: string, allocator: mem.Allocator) -> Check_Bundle {
	bundle := Check_Bundle{allocator = allocator}
	snapshot, snapshot_error := source.create_snapshot(1, name, text, allocator)
	if snapshot_error != .None {
		bundle.tool_failure = "snapshot"
		return bundle
	}
	bundle.snapshot = snapshot
	messages := make([]diagnostic.Message, MAX_FINDINGS, allocator)
	if messages == nil {
		bundle.tool_failure = "allocate"
		return bundle
	}
	bundle.messages = messages
	token_cap := len(text) + 1
	raw := make([]lexer.Token, token_cap, allocator)
	input := make([]parser.Input_Token, token_cap, allocator)
	nodes := make([]syntax.Node, token_cap*2, allocator)
	scratch := make([]syntax.Token_Index, token_cap, allocator)
	outcomes := make([]driver.Unit_Outcome, token_cap, allocator)
	stack := make([]driver.Unit_Pending, 1024, allocator)
	digits := make([]u8, token_cap, allocator)
	literals := make([]u8, token_cap, allocator)
	if raw == nil || input == nil || nodes == nil || scratch == nil || outcomes == nil || stack == nil || digits == nil || literals == nil {
		if raw != nil {
			delete(raw, allocator)
		}
		if input != nil {
			delete(input, allocator)
		}
		if nodes != nil {
			delete(nodes, allocator)
		}
		if scratch != nil {
			delete(scratch, allocator)
		}
		if outcomes != nil {
			delete(outcomes, allocator)
		}
		if stack != nil {
			delete(stack, allocator)
		}
		if digits != nil {
			delete(digits, allocator)
		}
		if literals != nil {
			delete(literals, allocator)
		}
		bundle.tool_failure = "allocate"
		return bundle
	}
	defer delete(raw, allocator)
	defer delete(input, allocator)
	defer delete(nodes, allocator)
	defer delete(scratch, allocator)
	defer delete(outcomes, allocator)
	defer delete(stack, allocator)
	defer delete(digits, allocator)
	defer delete(literals, allocator)
	lexical, lexical_error := lexer.scan(snapshot, raw, messages)
	if lexical_error != .None {
		bundle.tool_failure = "lex"
		return bundle
	}
	// Discharge seeds its own diagnostic total with the outline
	// count, so the discharge slice starts after every earlier
	// stage while the total adds only the discharge result.
	base := lexical.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "lex"
		return bundle
	}
	normalized, normalize_error := parser.normalize_input(snapshot, raw[:lexical.token_count], input, messages[base:])
	if normalize_error != .None {
		bundle.tool_failure = "normalize"
		return bundle
	}
	base += normalized.diagnostic_count
	if base > len(messages) {
		bundle.tool_failure = "normalize"
		return bundle
	}
	workspace, workspace_error := parser.create_expression_workspace(normalized.token_count, allocator)
	if workspace_error != .None {
		bundle.tool_failure = "workspace"
		return bundle
	}
	defer parser.destroy_expression_workspace(&workspace)
	discharge_base := base
	outlined, outline_error := parser.outline(snapshot, input[:normalized.token_count], scratch, lexical.has_errors || normalized.has_errors, nodes, messages[base:])
	if outline_error != .None {
		bundle.tool_failure = "outline"
		return bundle
	}
	discharge_base += outlined.diagnostic_count
	if discharge_base > len(messages) {
		bundle.tool_failure = "outline"
		return bundle
	}
	result := driver.discharge_unit(snapshot, input[:normalized.token_count], raw[:lexical.token_count], nodes[:outlined.node_count], outlined, lexical.has_errors || normalized.has_errors, workspace, nodes, messages[discharge_base:], outcomes, stack, digits, literals)
	if result.diagnostics > len(messages) - discharge_base {
		bundle.tool_failure = "discharge"
		return bundle
	}
	bundle.finding_count = base + result.diagnostics
	bundle.has_errors = result.has_errors
	bundle.complete = result.complete
	return bundle
}

// Exit code for a bundle: clean and complete passes, findings,
// open gates, and tool failures fail.
@(private="package", require_results)
exit_for :: proc(bundle: ^Check_Bundle) -> int {
	if bundle.tool_failure != "" {
		return EXIT_FAILURE
	}
	if bundle.has_errors || !bundle.complete {
		return EXIT_FAILURE
	}
	return EXIT_CLEAN
}

// Renders every finding with its source location. The returned
// bytes are owned by the caller, exactly `len` long, and valid
// until deleted with the same allocator.
@(private="package", require_results)
render_findings :: proc(bundle: ^Check_Bundle, allocator: mem.Allocator) -> (output: []u8, ok: bool) {
	snapshots := [1]source.Snapshot{bundle.snapshot}
	need := 0
	for message in bundle.messages[:bundle.finding_count] {
		size, measure_error := diagnostic.measure_text(message, snapshots[:])
		if measure_error != .None {
			return nil, false
		}
		need += size
	}
	output = make([]u8, need, allocator)
	if need > 0 && output == nil {
		return nil, false
	}
	at := 0
	for message in bundle.messages[:bundle.finding_count] {
		written, render_error := diagnostic.render_text(message, snapshots[:], output[at:])
		if render_error != .None {
			delete(output, allocator)
			return nil, false
		}
		at += written
	}
	return output, true
}
