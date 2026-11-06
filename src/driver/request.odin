package driver

import "../diagnostic"
import "../target"

// Request validation checks injected build identity and target policy
// before any checking, loading, or lowering. Failures are classified so
// later stages can report precisely: source failures name unusable inputs,
// configuration failures name incomplete injected policy, and I/O,
// cancellation, and internal failures belong to the stages that perform,
// interrupt, or break work. Validation itself performs none of those, so it
// can only return source or configuration failures; the remaining classes
// exist so every stage shares one taxonomy. Empty versions stay legal —
// unavailable metadata must never become a guessed constant. Deterministic
// cleanup is trivial: validation allocates nothing and borrows everything,
// so there is nothing to release on any path.

Request_Failure :: enum {
	None,
	Configuration,
	Source,
	IO,
	Cancelled,
	Internal,
}

Request_Validation :: struct {
	failure:           Request_Failure,
	diagnostics:       int,
	capacity_exceeded: bool,
}

@(private="package")
request_emit :: proc(messages: []diagnostic.Message, count: ^int, stop: ^bool, exceeded: ^bool, code, message, help: string) {
	if stop^ {
		return
	}
	if count^ >= len(messages) {
		stop^ = true
		exceeded^ = true
		return
	}
	messages[count^] = diagnostic.Message{code = code, severity = .Error, message = message, help = help}
	count^ += 1
}

@(private="package", require_results)
request_valid_suffix :: proc(suffix: string) -> bool {
	if len(suffix) < 2 || suffix[0] != '.' {
		return false
	}
	for i in 1..<len(suffix) {
		c := suffix[i]
		if c != '_' && (c < '0' || c > '9') && (c < 'a' || c > 'z') && (c < 'A' || c > 'Z') {
			return false
		}
	}
	return true
}

// Validates one driver request. Identity names and the source suffix must
// be present and well-formed, the target description must be complete with
// the configured layout, and the input set must be nonempty with usable,
// distinct paths. Output policy belongs to later commands.
@(require_results)
validate_request :: proc(request: Request, messages: []diagnostic.Message) -> Request_Validation {
	validation := Request_Validation{}
	count := 0
	stop := false
	exceeded := false
	if request.metadata.language_name == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ001", "The language display name is missing.", "Inject the language name through build identity.")
		validation.failure = .Configuration
	}
	if request.metadata.compiler_name == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ001", "The compiler display name is missing.", "Inject the compiler name through build identity.")
		validation.failure = .Configuration
	}
	if !request_valid_suffix(request.metadata.source_suffix) {
		request_emit(messages, &count, &stop, &exceeded, "REQ001", "The source suffix is missing or malformed.", "Inject a suffix such as '.odin' through build identity.")
		validation.failure = .Configuration
	}
	if request.target.architecture == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target architecture is missing.", "Inject a complete target description before checking.")
		validation.failure = .Configuration
	}
	if request.target.operating_system == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target operating system is missing.", "Inject a complete target description before checking.")
		validation.failure = .Configuration
	}
	if request.target.abi == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target ABI is missing.", "Inject a complete target description before checking.")
		validation.failure = .Configuration
	}
	if request.target.object_format == "" {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target object format is missing.", "Inject a complete target description before checking.")
		validation.failure = .Configuration
	}
	if request.target.pointer_bits == 0 || request.target.pointer_bits % 8 != 0 {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target pointer width is not a positive byte multiple.", "Inject the measured pointer width in bits through target data.")
		validation.failure = .Configuration
	}
	production_target := request.target
	production_target.feature_overrides = ""
	production_target.feature_defaults_known, production_target.feature_defaults = false, ""
	if request.target.architecture != "" && request.target.operating_system != "" && request.target.abi != "" && request.target.object_format != "" && request.target.pointer_bits != 0 && request.target.pointer_bits % 8 == 0 && (!target.valid_description(request.target) || production_target != target.windows_amd64()) {
		request_emit(messages, &count, &stop, &exceeded, "REQ002", "The target description is incomplete or inconsistent.", "Inject a complete configured target description.")
		validation.failure = .Configuration
	}
	source_failure :: proc(validation: ^Request_Validation) {
		if validation.failure == .None {
			validation.failure = .Source
		}
	}
	if len(request.inputs) == 0 {
		request_emit(messages, &count, &stop, &exceeded, "REQ003", "The input set is empty.", "Pass at least one package path to check or build.")
		source_failure(&validation)
	}
	for input, i in request.inputs {
		if stop {
			break
		}
		if input == "" {
			request_emit(messages, &count, &stop, &exceeded, "REQ003", "An input path is empty.", "Pass usable package paths to check or build.")
			source_failure(&validation)
			continue
		}
		for other in request.inputs[:i] {
			if other == input {
				request_emit(messages, &count, &stop, &exceeded, "REQ003", "An input path is listed twice.", "List each package path once.")
				source_failure(&validation)
				break
			}
		}
	}
	validation.diagnostics = count
	validation.capacity_exceeded = exceeded
	return validation
}
