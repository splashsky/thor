package driver

import "core:mem"

import "../source"
import "../parser"
import "../syntax"
import "../diagnostic"
import "../semantic"

// File-scope conditional selection and foreign-region declaration
// collection. File `when` chains select one branch's declarations
// using compile-time constant conditions; `foreign` blocks contribute
// their selected declarations once their library name resolves
// against a file `foreign import`. Untaken branches contribute
// nothing: same-name declarations across branches are legal, and
// uses of untaken names report the ordinary undeclared shape at the
// use. Anything unselectable (unparseable conditions, unknown
// configuration names, unresolvable members, malformed headers)
// keeps the established unchecked behavior: names stay absent and
// use sites report through the ordinary paths. Only taken-branch
// declarations join checking; non-declaration statements inside
// taken foreign branches stay unchecked like the reference.
//
// Configuration names (`ODIN_OS`, `ODIN_ARCH`, `ODIN_DEBUG`,
// `ODIN_ENDIAN`, plus the optimization, subsystem, build-mode,
// subtarget, error-style, boolean-flag, and string constants below)
// resolve as a lookup fallback, never as scope entries, so user
// declarations shadow them without duplicate errors. The values
// come from the injected target description; unknown or missing
// identity mints nothing and conditions over those names keep the
// undeclared path. Member tables below were measured from the
// reference nightly (OS/arch integer values via cross-target
// checks, full OS membership via switch exhaustiveness, enum
// spellings and selection behavior via `when` probes) and must be
// re-measured when the reference vocabulary changes. Constants
// the check flow cannot determine (installation paths and version
// identity, host microarchitecture, sanitizer flags needing bit-set
// constants, compiler-internal calling conventions) stay undeclared
// by design: a loud undeclared error beats silently checking the
// wrong branch.

// One minted configuration enum: its type, the member scope that
// answers `.Member` selectors, the selected member's constant, and
// every member constant in table order for selector resolution.
// Zero type means unminted (unknown identity); callers fail closed.
@(private="package")
Config_Enum :: struct {
	type:   semantic.Type_ID,
	scope:  semantic.Scope_ID,
	value:  semantic.Constant_ID,
	consts: [11]semantic.Constant_ID,
	count:  int,
}

// Minted configuration enums backing the lookup fallback. `debug`
// carries the boolean constant directly; the reference default for
// check flows is non-debug and no debug input is injected yet.
// Boolean flags below all mint the non-debug constant except
// `use_separate_modules`, which the reference enables for check
// flows (measured); flag-driven values ride with later `-flag`
// support. String constants carry untyped string values; the
// minimum OS version is an untyped integer.
@(private="package")
File_Config :: struct {
	os:      Config_Enum,
	arch:    Config_Enum,
	endian:  Config_Enum,
	debug:   semantic.Constant_ID,
	opt:     Config_Enum,
	subsys:  Config_Enum,
	build:   Config_Enum,
	subtarg: Config_Enum,
	errpos:  Config_Enum,
	disable_assert:         semantic.Constant_ID,
	default_to_nil_alloc:   semantic.Constant_ID,
	default_to_panic_alloc: semantic.Constant_ID,
	no_crt:                 semantic.Constant_ID,
	test_build:             semantic.Constant_ID,
	valgrind:               semantic.Constant_ID,
	no_bounds_check:        semantic.Constant_ID,
	no_type_assert:         semantic.Constant_ID,
	use_separate_modules:   semantic.Constant_ID,
	foreign_error_procs:    semantic.Constant_ID,
	no_rtti:                semantic.Constant_ID,
	bedrock:                semantic.Constant_ID,
	vendor:                 semantic.Constant_ID,
	os_string:              semantic.Constant_ID,
	arch_string:            semantic.Constant_ID,
	endian_string:          semantic.Constant_ID,
	subsys_string:          semantic.Constant_ID,
	min_os_version:         semantic.Constant_ID,
}

// Reference-measured OS members in value order with the lowercase
// build words that select them in the target description.
@(private="package")
CONFIG_OS_NAMES := [11]string{
	"Unknown", "Windows", "Darwin", "Linux", "FreeBSD", "OpenBSD",
	"NetBSD", "WASI", "JS", "Orca", "Freestanding",
}
@(private="package")
CONFIG_OS_WORDS := [11]string{
	"unknown", "windows", "darwin", "linux", "freebsd", "openbsd",
	"netbsd", "wasi", "js", "orca", "freestanding",
}
@(private="package")
CONFIG_OS_VALUES := [11]string{
	"0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10",
}

// Reference-measured architecture members in value order.
@(private="package")
CONFIG_ARCH_NAMES := [8]string{
	"Unknown", "amd64", "i386", "arm32", "arm64", "wasm32",
	"wasm64p32", "riscv64",
}
@(private="package")
CONFIG_ARCH_WORDS := [8]string{
	"unknown", "amd64", "i386", "arm32", "arm64", "wasm32",
	"wasm64p32", "riscv64",
}
@(private="package")
CONFIG_ARCH_VALUES := [8]string{
	"0", "1", "2", "3", "4", "5", "6", "7",
}

// Reference-measured endian members. Only little-endian is
// observable on available targets; big-endian rides the same table.
@(private="package")
CONFIG_ENDIAN_NAMES := [2]string{"Little", "Big"}
@(private="package")
CONFIG_ENDIAN_VALUES := [2]string{"0", "1"}

// Reference-measured optimization-mode members in value order.
// The reference default for check flows (no `-o` flag accepted
// yet) is Minimal; flag-driven selection rides with later
// `-flag` support.
@(private="package")
CONFIG_OPTIMIZATION_NAMES := [5]string{"None", "Minimal", "Size", "Speed", "Aggressive"}
@(private="package")
CONFIG_OPTIMIZATION_VALUES := [5]string{"-1", "0", "1", "2", "3"}

// Reference-measured Windows subsystem members in value order
// with their uppercase windows_subsystem_names spellings. The
// reference selects Console for Windows targets (measured);
// non-Windows targets keep the zero value.
@(private="package")
CONFIG_SUBSYSTEM_NAMES := [11]string{
	"Unknown", "Boot_Application", "Console", "EFI_Application",
	"EFI_Boot_Service_Driver", "EFI_Rom", "EFI_Runtime_Driver",
	"Native", "Posix", "Windows", "Windows_CE",
}
@(private="package")
CONFIG_SUBSYSTEM_VALUES := [11]string{
	"0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10",
}
@(private="package")
CONFIG_SUBSYSTEM_STRINGS := [11]string{
	"UNKNOWN", "BOOT_APPLICATION", "CONSOLE", "EFI_APPLICATION",
	"EFI_BOOT_SERVICE_DRIVER", "EFI_ROM", "EFI_RUNTIME_DRIVER",
	"NATIVE", "POSIX", "WINDOWS", "WINDOWSCE",
}

// Reference-measured build-mode members in value order. Check
// flows report Executable (measured).
@(private="package")
CONFIG_BUILD_MODE_NAMES := [6]string{"Executable", "Dynamic", "Static", "Object", "Assembly", "LLVM_IR"}
@(private="package")
CONFIG_BUILD_MODE_VALUES := [6]string{"0", "1", "2", "3", "4", "5"}

// Reference-measured platform-subtarget members in value order.
// Check flows report Default (measured; Android/iOS selection
// rides with later `-subtarget` support).
@(private="package")
CONFIG_SUBTARGET_NAMES := [5]string{"Default", "iPhone", "iPhoneSimulator", "Android", "Playdate"}
@(private="package")
CONFIG_SUBTARGET_VALUES := [5]string{"0", "1", "2", "3", "4"}

// Reference-measured error-position-style members in value order.
// Check flows report Default (measured).
@(private="package")
CONFIG_ERROR_POS_NAMES := [2]string{"Default", "Unix"}
@(private="package")
CONFIG_ERROR_POS_VALUES := [2]string{"0", "1"}

// Mints one configuration enum over a member scope with an integer
// base: one constant symbol per table member with the measured
// value text, answering the selected index. Any construction
// failure answers zero without findings so the caller fails closed.
@(private="package")
check_mint_config_enum :: proc(state: ^Check_State, scope: semantic.Scope_ID, names, values: []string, selected: int) -> Config_Enum {
	minted := Config_Enum{}
	if selected < 0 || selected >= len(names) || len(values) < len(names) {
		return minted
	}
	builtin := Resolver{artifact = state.artifact}
	integer, integer_ok := resolve_builtin(&builtin, "int")
	if !integer_ok || integer == 0 {
		return minted
	}
	point := source.Span{}
	if view, view_error := source.view(state.snapshot); view_error == .None {
		point = source.Span{view.file, 0, 0}
	}
	members, scope_error := semantic.artifact_scope(state.artifact, scope, .Block)
	if scope_error != .None || members == 0 {
		return minted
	}
	made, made_error := semantic.artifact_enum(state.artifact, members, integer)
	if made_error != .None || made == 0 {
		return minted
	}
	minted.type = made
	minted.scope = members
	for i in 0..<len(names) {
		symbol, symbol_error := semantic.artifact_symbol(state.artifact, names[i], members, .Constant, made, false, point)
		if symbol_error != .None || symbol == 0 {
			return Config_Enum{}
		}
		constant, constant_error := semantic.artifact_constant_integer(state.artifact, made, values[i])
		if constant_error != .None || constant == 0 {
			return Config_Enum{}
		}
		if i < len(minted.consts) {
			minted.consts[i] = constant
		}
		if i == selected {
			minted.value = constant
		}
	}
	minted.count = len(names)
	if minted.value == 0 {
		return Config_Enum{}
	}
	return minted
}

// Answers the source text of one span. Out-of-range spans fail,
// keeping token walks fail-closed without findings.
@(private="package", require_results)
check_span_text :: proc(state: ^Check_State, span: source.Span) -> (string, bool) {
	if u64(span.end) > u64(len(state.text)) || span.start > span.end {
		return "", false
	}
	return state.text[span.start:span.end], true
}

// Matches one lowercase build word against a word table, answering
// its member index or -1 for unknown identity.
@(private="package", require_results)
check_config_word :: proc(word: string, words: []string) -> int {
	for candidate, i in words {
		if word == candidate {
			return i
		}
	}
	return -1
}

// Mints the configuration enums for the injected description into
// the check state. Unknown or missing identity mints nothing; debug
// is always the non-debug boolean constant. Boolean flags mint
// their check-flow values (only `use_separate_modules` is set);
// strings mint untyped constants; the minimum OS version mints
// untyped zero. Fallible only through artifact construction, which
// answers zero enums fail-closed.
@(private="package")
check_mint_config :: proc(state: ^Check_State) {
	state.select.config = File_Config{}
	state.select.config.os = check_mint_config_enum(state, state.scope, CONFIG_OS_NAMES[:], CONFIG_OS_VALUES[:], check_config_word(state.description.operating_system, CONFIG_OS_WORDS[:]))
	state.select.config.arch = check_mint_config_enum(state, state.scope, CONFIG_ARCH_NAMES[:], CONFIG_ARCH_VALUES[:], check_config_word(state.description.architecture, CONFIG_ARCH_WORDS[:]))
	selected := -1
	if state.description.byte_order == .Little {
		selected = 0
	} else if state.description.byte_order == .Big {
		selected = 1
	}
	state.select.config.endian = check_mint_config_enum(state, state.scope, CONFIG_ENDIAN_NAMES[:], CONFIG_ENDIAN_VALUES[:], selected)
	if id, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, "false"); constant_error == .None && id != 0 {
		state.select.config.debug = id
	}
	state.select.config.opt = check_mint_config_enum(state, state.scope, CONFIG_OPTIMIZATION_NAMES[:], CONFIG_OPTIMIZATION_VALUES[:], 1)
	subsys := 0
	if state.description.operating_system == "windows" {
		subsys = 2
	}
	state.select.config.subsys = check_mint_config_enum(state, state.scope, CONFIG_SUBSYSTEM_NAMES[:], CONFIG_SUBSYSTEM_VALUES[:], subsys)
	state.select.config.build = check_mint_config_enum(state, state.scope, CONFIG_BUILD_MODE_NAMES[:], CONFIG_BUILD_MODE_VALUES[:], 0)
	state.select.config.subtarg = check_mint_config_enum(state, state.scope, CONFIG_SUBTARGET_NAMES[:], CONFIG_SUBTARGET_VALUES[:], 0)
	state.select.config.errpos = check_mint_config_enum(state, state.scope, CONFIG_ERROR_POS_NAMES[:], CONFIG_ERROR_POS_VALUES[:], 0)
	state.select.config.disable_assert = check_mint_config_bool(state, "false")
	state.select.config.default_to_nil_alloc = check_mint_config_bool(state, "false")
	state.select.config.default_to_panic_alloc = check_mint_config_bool(state, "false")
	state.select.config.no_crt = check_mint_config_bool(state, "false")
	state.select.config.test_build = check_mint_config_bool(state, "false")
	state.select.config.valgrind = check_mint_config_bool(state, "false")
	state.select.config.no_bounds_check = check_mint_config_bool(state, "false")
	state.select.config.no_type_assert = check_mint_config_bool(state, "false")
	state.select.config.use_separate_modules = check_mint_config_bool(state, "true")
	state.select.config.foreign_error_procs = check_mint_config_bool(state, "false")
	state.select.config.no_rtti = check_mint_config_bool(state, "false")
	state.select.config.bedrock = check_mint_config_bool(state, "false")
	state.select.config.vendor = check_mint_config_string(state, "odin")
	if os_word := check_config_selected_word(state.description.operating_system, CONFIG_OS_WORDS[:]); os_word != "" {
		state.select.config.os_string = check_mint_config_string(state, os_word)
	}
	if arch_word := check_config_selected_word(state.description.architecture, CONFIG_ARCH_WORDS[:]); arch_word != "" {
		state.select.config.arch_string = check_mint_config_string(state, arch_word)
	}
	if state.description.byte_order == .Little {
		state.select.config.endian_string = check_mint_config_string(state, "little")
	} else if state.description.byte_order == .Big {
		state.select.config.endian_string = check_mint_config_string(state, "big")
	}
	if subsys >= 0 && subsys < len(CONFIG_SUBSYSTEM_STRINGS) {
		state.select.config.subsys_string = check_mint_config_string(state, CONFIG_SUBSYSTEM_STRINGS[subsys])
	}
	if id, constant_error := semantic.artifact_constant_integer(state.artifact, 0, "0"); constant_error == .None {
		state.select.config.min_os_version = id
	}
}

// Mints one untyped boolean configuration constant, answering zero
// on artifact failure.
@(private="package", require_results)
check_mint_config_bool :: proc(state: ^Check_State, text: string) -> semantic.Constant_ID {
	if id, constant_error := semantic.artifact_constant_boolean(state.artifact, 0, text); constant_error == .None {
		return id
	}
	return 0
}

// Mints one untyped string configuration constant, answering zero
// on artifact failure.
@(private="package", require_results)
check_mint_config_string :: proc(state: ^Check_State, text: string) -> semantic.Constant_ID {
	if id, constant_error := semantic.artifact_constant_string(state.artifact, 0, text); constant_error == .None {
		return id
	}
	return 0
}

// Answers the matched build word itself, or empty when the
// description word matches nothing.
@(private="package", require_results)
check_config_selected_word :: proc(word: string, words: []string) -> string {
	if check_config_word(word, words) < 0 {
		return ""
	}
	return word
}

// Answers one configuration name as a constant value for the
// identifier fallback. Anything unminted or unknown answers false
// so lookup keeps the ordinary undeclared path.
@(private="package", require_results)
check_config_value :: proc(state: ^Check_State, text, spelling: string) -> (Check_Value, bool) {
	switch text {
	case "ODIN_OS":
		if state.select.config.os.type != 0 && state.select.config.os.value != 0 {
			return Check_Value{operand = {type = state.select.config.os.type, constant = state.select.config.os.value}, spelling = spelling, folded = check_folded(state, state.select.config.os.value), ok = true}, true
		}
	case "ODIN_ARCH":
		if state.select.config.arch.type != 0 && state.select.config.arch.value != 0 {
			return Check_Value{operand = {type = state.select.config.arch.type, constant = state.select.config.arch.value}, spelling = spelling, folded = check_folded(state, state.select.config.arch.value), ok = true}, true
		}
	case "ODIN_ENDIAN":
		if state.select.config.endian.type != 0 && state.select.config.endian.value != 0 {
			return Check_Value{operand = {type = state.select.config.endian.type, constant = state.select.config.endian.value}, spelling = spelling, folded = check_folded(state, state.select.config.endian.value), ok = true}, true
		}
	case "ODIN_DEBUG":
		if state.select.config.debug != 0 {
			return Check_Value{operand = {constant = state.select.config.debug}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_OPTIMIZATION_MODE":
		if state.select.config.opt.type != 0 && state.select.config.opt.value != 0 {
			return Check_Value{operand = {type = state.select.config.opt.type, constant = state.select.config.opt.value}, spelling = spelling, folded = check_folded(state, state.select.config.opt.value), ok = true}, true
		}
	case "ODIN_WINDOWS_SUBSYSTEM":
		if state.select.config.subsys.type != 0 && state.select.config.subsys.value != 0 {
			return Check_Value{operand = {type = state.select.config.subsys.type, constant = state.select.config.subsys.value}, spelling = spelling, folded = check_folded(state, state.select.config.subsys.value), ok = true}, true
		}
	case "ODIN_WINDOWS_SUBSYSTEM_STRING":
		if state.select.config.subsys_string != 0 {
			return Check_Value{operand = {constant = state.select.config.subsys_string}, spelling = spelling, folded = check_folded(state, state.select.config.subsys_string), ok = true}, true
		}
	case "ODIN_BUILD_MODE":
		if state.select.config.build.type != 0 && state.select.config.build.value != 0 {
			return Check_Value{operand = {type = state.select.config.build.type, constant = state.select.config.build.value}, spelling = spelling, folded = check_folded(state, state.select.config.build.value), ok = true}, true
		}
	case "ODIN_PLATFORM_SUBTARGET":
		if state.select.config.subtarg.type != 0 && state.select.config.subtarg.value != 0 {
			return Check_Value{operand = {type = state.select.config.subtarg.type, constant = state.select.config.subtarg.value}, spelling = spelling, folded = check_folded(state, state.select.config.subtarg.value), ok = true}, true
		}
	case "ODIN_ERROR_POS_STYLE":
		if state.select.config.errpos.type != 0 && state.select.config.errpos.value != 0 {
			return Check_Value{operand = {type = state.select.config.errpos.type, constant = state.select.config.errpos.value}, spelling = spelling, folded = check_folded(state, state.select.config.errpos.value), ok = true}, true
		}
	case "ODIN_DISABLE_ASSERT":
		if state.select.config.disable_assert != 0 {
			return Check_Value{operand = {constant = state.select.config.disable_assert}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_DEFAULT_TO_NIL_ALLOCATOR":
		if state.select.config.default_to_nil_alloc != 0 {
			return Check_Value{operand = {constant = state.select.config.default_to_nil_alloc}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_DEFAULT_TO_PANIC_ALLOCATOR":
		if state.select.config.default_to_panic_alloc != 0 {
			return Check_Value{operand = {constant = state.select.config.default_to_panic_alloc}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_NO_CRT":
		if state.select.config.no_crt != 0 {
			return Check_Value{operand = {constant = state.select.config.no_crt}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_TEST":
		if state.select.config.test_build != 0 {
			return Check_Value{operand = {constant = state.select.config.test_build}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_VALGRIND_SUPPORT":
		if state.select.config.valgrind != 0 {
			return Check_Value{operand = {constant = state.select.config.valgrind}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_NO_BOUNDS_CHECK":
		if state.select.config.no_bounds_check != 0 {
			return Check_Value{operand = {constant = state.select.config.no_bounds_check}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_NO_TYPE_ASSERT":
		if state.select.config.no_type_assert != 0 {
			return Check_Value{operand = {constant = state.select.config.no_type_assert}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_USE_SEPARATE_MODULES":
		if state.select.config.use_separate_modules != 0 {
			return Check_Value{operand = {constant = state.select.config.use_separate_modules}, spelling = spelling, folded = "true", ok = true}, true
		}
	case "ODIN_FOREIGN_ERROR_PROCEDURES":
		if state.select.config.foreign_error_procs != 0 {
			return Check_Value{operand = {constant = state.select.config.foreign_error_procs}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_NO_RTTI":
		if state.select.config.no_rtti != 0 {
			return Check_Value{operand = {constant = state.select.config.no_rtti}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_BEDROCK":
		if state.select.config.bedrock != 0 {
			return Check_Value{operand = {constant = state.select.config.bedrock}, spelling = spelling, folded = "false", ok = true}, true
		}
	case "ODIN_VENDOR":
		if state.select.config.vendor != 0 {
			return Check_Value{operand = {constant = state.select.config.vendor}, spelling = spelling, folded = check_folded(state, state.select.config.vendor), ok = true}, true
		}
	case "ODIN_OS_STRING":
		if state.select.config.os_string != 0 {
			return Check_Value{operand = {constant = state.select.config.os_string}, spelling = spelling, folded = check_folded(state, state.select.config.os_string), ok = true}, true
		}
	case "ODIN_ARCH_STRING":
		if state.select.config.arch_string != 0 {
			return Check_Value{operand = {constant = state.select.config.arch_string}, spelling = spelling, folded = check_folded(state, state.select.config.arch_string), ok = true}, true
		}
	case "ODIN_ENDIAN_STRING":
		if state.select.config.endian_string != 0 {
			return Check_Value{operand = {constant = state.select.config.endian_string}, spelling = spelling, folded = check_folded(state, state.select.config.endian_string), ok = true}, true
		}
	case "ODIN_MINIMUM_OS_VERSION":
		if state.select.config.min_os_version != 0 {
			return Check_Value{operand = {constant = state.select.config.min_os_version}, spelling = spelling, folded = check_folded(state, state.select.config.min_os_version), ok = true}, true
		}
	}
	return {}, false
}

// One `foreign import` awaiting path checks: its library name and
// the path slots to validate. Single-form paths hold one token;
// list forms hold the brace-inner range for comma splitting.
// `paths_done` marks completed validation so attempts never re-run.
@(private="package")
Foreign_Lib :: struct {
	name:        string,
	span:        source.Span,
	named:       bool,
	list:        bool,
	list_start:  int,
	list_end:    int,
	single:      syntax.Token_Range,
	has_single:  bool,
	stmt_span:   source.Span,
	paths_done:  bool,
}

// One foreign value shape for declaration checking. `Var` shares
// the ordinary zero-value path; signatures resolve their procedure
// type with no body walk; every other shape reports its reference
// wording and concludes.
@(private="package")
Foreign_Kind :: enum {
	None,
	Block_Header,
	Var,
	Proc_Sig,
	Proc_Body,
	Proc_Bare,
	Var_Default,
	Value_Literal,
	Value_Struct,
}

// File-scope selection state: pending `when` records over the
// outline or retained foreign parses, foreign imports and blocks,
// retained foreign-body buffers, and names that may still be
// selected (uses of absent pending names defer until selection
// settles instead of reporting early).
@(private="package")
Select_State :: struct {
	config:        File_Config,
	whens:         []When_Record,
	when_count:    int,
	libs:          []Foreign_Lib,
	lib_count:     int,
	lib_names_done: bool,
	import_syntax_error: bool,
	bufs:          [][]syntax.Node,
	buf_count:     int,
	pending:       []string,
	pending_count: int,
}

// One file-scope `when` awaiting selection: the tree holding it
// (the outline or a retained foreign-body parse) and its id.
// Resolved selections never retry, so diagnostics emit once.
@(private="package")
When_Record :: struct {
	nodes:    []syntax.Node,
	id:       syntax.Node_ID,
	outline:  bool,
	resolved: bool,
}

// Selection attempt outcome. Ready means the branch settled (taken
// or discarded with diagnostics); deferred means an untyped
// dependency may still resolve, so the attempt retries later.
@(private="package")
Select_Outcome :: enum {
	Ready,
	Deferred,
}

// Splits one `when` node into its condition, taken branch, and
// alternative, mirroring the body-level layout: the first
// block-like child after the condition is the taken branch, and
// the child after the `else` operator is the alternative (a nested
// `when` for chains). Anything else answers false.
@(private="package", require_results)
check_file_when_parts :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (condition, taken, alternative: syntax.Node_ID, ok: bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .When_Statement {
		return 0, 0, 0, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return 0, 0, 0, false
	}
	condition_set, taken_set, else_seen := false, false, false
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return 0, 0, 0, false
		}
		#partial switch child.kind {
		case .Condition:
			if condition_set {
				return 0, 0, 0, false
			}
			condition = kids[i]
			condition_set = true
		case .Block_Statement, .Do_Body:
			if !condition_set {
				return 0, 0, 0, false
			}
			if !taken_set {
				taken = kids[i]
				taken_set = true
			} else if else_seen && alternative == 0 {
				alternative = kids[i]
			} else {
				return 0, 0, 0, false
			}
		case .If_Statement, .When_Statement:
			if !condition_set || !taken_set || !else_seen || alternative != 0 {
				return 0, 0, 0, false
			}
			alternative = kids[i]
		case .Operator:
			if end, end_ok := check_span_text(state, child.span); end_ok && end == "else" {
				else_seen = true
			}
		case:
			return 0, 0, 0, false
		}
	}
	if !condition_set || !taken_set {
		return 0, 0, 0, false
	}
	return condition, taken, alternative, true
}

// Parses one condition token range into the shared scratch tree
// without touching pass state on failure: conditions with grammar
// findings stay the discharge pass's findings, and selection keeps
// the unchecked path.
@(private="package", require_results)
check_select_parse :: proc(state: ^Check_State, range: syntax.Token_Range) -> (syntax.Node_ID, bool) {
	if region, found := parsed_unit_region(state.parsed, .Expression, range); found {
		if region.diagnostics > 0 || len(region.nodes) > len(state.nodes) {return 0, false}
		state.active = region.nodes
		return region.root, true
	}
	scratch_messages: [8]diagnostic.Message
	parsed, parse_error := parser.parse_expression(state.snapshot, state.tokens, range, state.workspace, false, false, state.nodes, scratch_messages[:])
	if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 || parsed.expression == 0 {
		return 0, false
	}
	if parsed.node_count <= 0 || parsed.node_count > len(state.nodes) {
		return 0, false
	}
	state.active = state.nodes[:parsed.node_count]
	return parsed.expression, true
}

// Evaluates one parsed condition in the file scope with a caller
// scratch arena, answering the value and whether any finding was
// recorded during evaluation. Silent failures (unsupported shapes
// with no findings) leave the flag clear so selector folds and
// other structural retries can proceed.
@(private="package")
check_select_eval :: proc(state: ^Check_State, root: syntax.Node_ID, scratch: mem.Allocator) -> (value: Check_Value, grew: bool) {
	before := state.msg_used
	value = check_eval(state, root, scratch)
	if state.error != .None {
		return value, true
	}
	return value, state.msg_used != before
}

// Answers the lazily created boolean type for selector folds,
// mirroring the comparison path.
@(private="package", require_results)
check_select_bool :: proc(state: ^Check_State) -> (semantic.Type_ID, bool) {
	if state.bool_type != 0 {
		return state.bool_type, true
	}
	boolean, boolean_error := semantic.artifact_type(state.artifact, .Boolean)
	if boolean_error != .None || boolean == 0 {
		state.error = .Artifact_Failure
		return 0, false
	}
	state.bool_type = boolean
	return boolean, true
}

// Folds one `==`/`!=` side pairing a configuration enum constant
// with an implicit `.Member` selector through the shared comparison,
// which folds same-enum pairs. Anything else answers false without
// findings so the caller keeps the unchecked path.
@(private="package")
check_fold_selector_side :: proc(state: ^Check_State, op: semantic.Binary_Op, enum_value: Check_Value, selector: syntax.Node_ID, whole, enum_span: source.Span, enum_is_lhs: bool, spelling: string, scratch: mem.Allocator) -> (Check_Value, bool) {
	sel, sel_ok := check_at(state.active, selector)
	if !sel_ok || sel.kind != .Implicit_Selector_Expression {
		return {}, false
	}
	kids: [4]syntax.Node_ID
	count := check_children(state.active, selector, kids[:])
	name := ""
	for i in 0..<count {
		child, child_ok := check_at(state.active, kids[i])
		if !child_ok {
			return {}, false
		}
		if child.kind == .Name {
			if text, text_ok := check_node_text(state, child); text_ok {
				name = text
			}
		}
	}
	if name == "" {
		return {}, false
	}
	member, member_ok := check_config_member(state, enum_value.operand.type, name)
	if !member_ok || member == 0 {
		return {}, false
	}
	boolean, boolean_ok := check_select_bool(state)
	if !boolean_ok {
		return {}, false
	}
	rhs := Check_Value{operand = {type = enum_value.operand.type, constant = member}, spelling = name, folded = check_folded(state, member), ok = true}
	lhs_operand, rhs_operand := enum_value.operand, rhs.operand
	lhs_span, rhs_span := enum_span, sel.span
	lhs_spelling, rhs_spelling := enum_value.spelling, name
	if !enum_is_lhs {
		lhs_operand, rhs_operand = rhs_operand, lhs_operand
		lhs_span, rhs_span = rhs_span, lhs_span
		lhs_spelling, rhs_spelling = rhs_spelling, lhs_spelling
	}
	result, check_diagnostics, check_error := semantic.check_binary_wide(state.artifact, op, lhs_operand, rhs_operand, boolean, sel.span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if check_error == .Exhausted {
		state.error = .Capacity
		return {}, false
	}
	if check_diagnostics > 0 {
		check_drain(state, check_diagnostics)
		return {}, false
	}
	if state.error != .None {
		return {}, false
	}
	return Check_Value{operand = result, spelling = spelling, folded = spelling, ok = true}, true
}

// Folds one `==`/`!=` condition pairing a configuration enum
// constant with an implicit `.Member` on either side. Clean folds
// answer a boolean value; anything else answers deferred only when
// a side awaits typing, else a silent skip.
@(private="package")
check_fold_selector_compare :: proc(state: ^Check_State, root: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> (value: Check_Value, deferred: bool, ok: bool) {
	node, node_ok := check_at(state.active, root)
	if !node_ok || node.kind != .Binary_Expression {
		return {}, false, false
	}
	kids: [8]syntax.Node_ID
	count := check_operands(state, root, kids[:])
	if count != 2 {
		return {}, false, false
	}
	operator, op_ok := check_operator_child(state, root)
	if !op_ok {
		return {}, false, false
	}
	op_text, text_ok := check_node_text(state, operator)
	if !text_ok {
		return {}, false, false
	}
	binary, binary_ok := check_binary_op(op_text)
	if !binary_ok || (binary != .Eq && binary != .Ne) {
		return {}, false, false
	}
	whole, whole_ok := check_at(state.active, root)
	if !whole_ok {
		return {}, false, false
	}
	for attempt in 0..<2 {
		enum_id := kids[attempt]
		sel_id := kids[1 - attempt]
		sel, sel_ok := check_at(state.active, sel_id)
		if !sel_ok || sel.kind != .Implicit_Selector_Expression {
			continue
		}
		side_node, side_ok := check_at(state.active, enum_id)
		if !side_ok {
			continue
		}
		before := state.msg_used
		side := check_eval(state, enum_id, scratch)
		if state.error != .None {
			return {}, false, false
		}
		if side.deferred {
			return {}, true, false
		}
		if state.msg_used != before || !side.ok {
			return {}, false, false
		}
		if side.operand.constant == 0 || side.operand.type == 0 {
			continue
		}
		if folded, folded_ok := check_fold_selector_side(state, binary, side, sel_id, whole.span, side_node.span, attempt == 0, spelling, scratch); folded_ok {
			return folded, false, true
		}
	}
	return {}, false, false
}

// Selects one `when` node: evaluates its condition in the file
// scope, reports non-constant and non-boolean conditions through
// the shared checker, and answers the taken branch. Selections
// with untyped dependencies defer for a later attempt; anything
// unselectable settles as unknown without findings.
@(private="package")
check_select_condition :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> (taken: semantic.Body_When, outcome: Select_Outcome) {
	condition, _, _, parts_ok := check_file_when_parts(state, nodes, id)
	if !parts_ok {
		return .Unknown, .Ready
	}
	condition_node, condition_ok := check_at(nodes, condition)
	if !condition_ok || condition_node.kind != .Condition {
		return .Unknown, .Ready
	}
	// Outline conditions hold a token-only value region to parse;
	// foreign-body conditions hold the parsed expression directly.
	region_node, expr_node: syntax.Node_ID
	{
		kids: [4]syntax.Node_ID
		count := check_children(nodes, condition, kids[:])
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok {
				return .Unknown, .Ready
			}
			if child.kind == .Value_Region {
				region_node = kids[i]
				break
			}
			if child.kind != .Operator && expr_node == 0 {
				expr_node = kids[i]
			}
		}
	}
	root: syntax.Node_ID
	if region_node != 0 {
		region, region_ok := check_at(nodes, region_node)
		if !region_ok {
			return .Unknown, .Ready
		}
		parsed, parse_ok := check_select_parse(state, region.tokens)
		if !parse_ok {
			return .Unknown, .Ready
		}
		root = parsed
	} else if expr_node != 0 {
		state.active = nodes
		root = expr_node
	} else {
		return .Unknown, .Ready
	}
	if _, root_ok := check_at(state.active, root); !root_ok {
		return .Unknown, .Ready
	}
	value, grew := check_select_eval(state, root, scratch)
	if value.deferred {
		return .Unknown, .Deferred
	}
	if grew {
		return .Unknown, .Ready
	}
	// Implicit-selector comparisons fold in the shared evaluator,
	// so anything still failing here keeps the unchecked path.
	if !value.ok {
		return .Unknown, .Ready
	}
	when_diagnostics, when_error := semantic.check_when(state.artifact, value.operand, condition_node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if when_error == .Exhausted {
		state.error = .Capacity
		return .Unknown, .Ready
	}
	if when_diagnostics > 0 {
		check_drain(state, when_diagnostics)
		return .Unknown, .Ready
	}
	if state.error != .None {
		return .Unknown, .Ready
	}
	settled, taken_error := semantic.check_when_taken(state.artifact, value.operand, state.description)
	if taken_error != .None {
		return .Unknown, .Ready
	}
	if settled == .Unknown {
		return .Unknown, .Ready
	}
	return settled, .Ready
}

// Answers one configuration enum member constant by name for
// implicit-selector folding. Unknown members answer zero so the
// caller keeps the unchecked path.
@(private="package", require_results)
check_config_member :: proc(state: ^Check_State, enum_type: semantic.Type_ID, name: string) -> (semantic.Constant_ID, bool) {
	tables: [8]^Config_Enum
	tables[0] = &state.select.config.os
	tables[1] = &state.select.config.arch
	tables[2] = &state.select.config.endian
	tables[3] = &state.select.config.opt
	tables[4] = &state.select.config.subsys
	tables[5] = &state.select.config.build
	tables[6] = &state.select.config.subtarg
	tables[7] = &state.select.config.errpos
	names: [8][]string
	names[0] = CONFIG_OS_NAMES[:]
	names[1] = CONFIG_ARCH_NAMES[:]
	names[2] = CONFIG_ENDIAN_NAMES[:]
	names[3] = CONFIG_OPTIMIZATION_NAMES[:]
	names[4] = CONFIG_SUBSYSTEM_NAMES[:]
	names[5] = CONFIG_BUILD_MODE_NAMES[:]
	names[6] = CONFIG_SUBTARGET_NAMES[:]
	names[7] = CONFIG_ERROR_POS_NAMES[:]
	for i in 0..<len(tables) {
		if tables[i].type != enum_type {
			continue
		}
		for member, j in names[i] {
			if member == name && j < tables[i].count {
				constant := tables[i].consts[j]
				if constant != 0 {
					return constant, true
				}
				return 0, false
			}
		}
		return 0, false
	}
	return 0, false
}

// Bounds-checked token fetch over the normalized stream. Anything
// outside [0, end) fails so header walks stay fail-closed.
@(private="package", require_results)
check_foreign_token :: proc(state: ^Check_State, i, end: int) -> (parser.Input_Token, bool) {
	if i < 0 || i >= end || i >= len(state.tokens) {
		return {}, false
	}
	return state.tokens[i], true
}

// Answers the source text of the token at one index.
@(private="package", require_results)
check_foreign_word :: proc(state: ^Check_State, i: int) -> (string, bool) {
	if i < 0 || i >= len(state.tokens) {
		return "", false
	}
	return check_span_text(state, state.tokens[i].span)
}

// Matches one `{` at `open` against its closer within [open, end),
// answering the closer index. Only braces count: mismatched
// interiors keep positions for the other scanners instead of
// failing the whole header.
@(private="package", require_results)
check_foreign_match :: proc(state: ^Check_State, open, end: int) -> (int, bool) {
	depth := 0
	for i in open..<end {
		token, token_ok := check_foreign_token(state, i, end)
		if !token_ok {
			return 0, false
		}
		if token.kind == .Open_Brace {
			depth += 1
		} else if token.kind == .Close_Brace {
			depth -= 1
			if depth == 0 {
				return i, true
			}
		}
	}
	return 0, false
}

// Skips synthetic separators (line breaks the outline kept as
// tokens) from the index on.
@(private="package")
check_foreign_seps :: proc(state: ^Check_State, i, end: int) -> int {
	at := i
	for at < end {
		token, token_ok := check_foreign_token(state, at, end)
		if !token_ok || !(token.kind == .Semicolon && token.synthetic) {
			break
		}
		at += 1
	}
	return at
}

// Scans one file-level `foreign import` region consumed from a
// token range starting at `foreign`. Records the library name when
// written and the single path token or brace-list range. Anything
// malformed answers false with no findings: the discharge pass owns
// malformed-header diagnostics.
@(private="package")
check_scan_foreign_import :: proc(state: ^Check_State, start, end: int) -> (lib: Foreign_Lib, ok: bool) {
	first, first_ok := check_foreign_token(state, start, end)
	if !first_ok {
		return {}, false
	}
	i := start + 1
	token, token_ok := check_foreign_token(state, i, end)
	if !token_ok || token.kind != .Kw_Import {
		return {}, false
	}
	i = check_foreign_seps(state, i + 1, end)
	token, token_ok = check_foreign_token(state, i, end)
	if token_ok && token.kind == .Identifier {
		if word, word_ok := check_foreign_word(state, i); word_ok {
			lib.name = word
			lib.span = token.span
			lib.named = true
		} else {
			return {}, false
		}
		i += 1
	}
	token, token_ok = check_foreign_token(state, i, end)
	if token_ok && token.kind == .Open_Brace {
		match, match_ok := check_foreign_match(state, i, end)
		if !match_ok {
			return {}, false
		}
		close_tok, close_ok := check_foreign_token(state, match, end)
		if !close_ok {
			return {}, false
		}
		lib.list = true
		lib.list_start = i + 1
		lib.list_end = match
		lib.stmt_span = source.Span{first.span.file, first.span.start, close_tok.span.end}
		return lib, true
	}
	if !token_ok {
		return {}, false
	}
	// Single-form paths record their token range so the attempt
	// pass can validate them (empty paths are invalid). The
	// statement span covers the whole import for findings.
	lib.single = syntax.Token_Range{start = syntax.Token_Index(i), end = syntax.Token_Index(i + 1)}
	lib.has_single = true
	lib.stmt_span = source.Span{first.span.file, first.span.start, token.span.end}
	return lib, true
}

// Scans one file-level `foreign` block region consumed from a token
// range starting at `foreign`. Records the library name when
// written (blank counts as anonymous) and the body brace range.
// Anything malformed answers false with no findings.
@(private="package")
check_scan_foreign_block :: proc(state: ^Check_State, start, end: int) -> (lib: string, span: source.Span, named: bool, open, close: int, ok: bool) {
	i := check_foreign_seps(state, start + 1, end)
	token, token_ok := check_foreign_token(state, i, end)
	if token_ok && token.kind == .Identifier {
		if word, word_ok := check_foreign_word(state, i); word_ok {
			if word != "_" {
				lib = word
				named = true
			}
			span = token.span
		} else {
			return "", {}, false, 0, 0, false
		}
		i = check_foreign_seps(state, i + 1, end)
	}
	token, token_ok = check_foreign_token(state, i, end)
	if !token_ok || token.kind != .Open_Brace {
		return "", {}, false, 0, 0, false
	}
	match, match_ok := check_foreign_match(state, i, end)
	if !match_ok {
		return "", {}, false, 0, 0, false
	}
	return lib, span, named, i, match, true
}

// Splits one brace-inner path range at top-level commas, answering
// up to 64 path token ranges. Depth counts all three bracket
// shapes; strings lex as single tokens so commas inside paths never
// split. Separators other than commas stay inside their segment for
// the expression check to reject.
@(private="package")
check_split_foreign_paths :: proc(state: ^Check_State, start, end: int, out: []syntax.Token_Range) -> int {
	count := 0
	depth := 0
	segment := start
	i := start
	for i <= end {
		is_stop := i == end
		comma := false
		if !is_stop {
			token, token_ok := check_foreign_token(state, i, end + 1)
			if !token_ok {
				return count
			}
			#partial switch token.kind {
			case .Open_Paren, .Open_Bracket, .Open_Brace:
				depth += 1
			case .Close_Paren, .Close_Bracket, .Close_Brace:
				depth -= 1
			case .Comma:
				comma = depth == 0
			}
		}
		if is_stop || comma {
			if segment < i && count < len(out) {
				if lo, hi, trim_ok := check_trim_foreign_path(state, segment, i); trim_ok {
					out[count] = syntax.Token_Range{start = syntax.Token_Index(lo), end = syntax.Token_Index(hi)}
					count += 1
				}
			}
			segment = i + 1
		}
		i += 1
	}
	return count
}

// Trims synthetic line separators off one path segment. Empty
// segments answer false; explicit separators stay for the
// expression check to reject.
@(private="package", require_results)
check_trim_foreign_path :: proc(state: ^Check_State, start, end: int) -> (int, int, bool) {
	lo, hi := start, end
	for lo < hi {
		token, token_ok := check_foreign_token(state, lo, end)
		if !token_ok || !(token.kind == .Semicolon && token.synthetic) {
			break
		}
		lo += 1
	}
	for hi > lo {
		token, token_ok := check_foreign_token(state, hi - 1, end)
		if !token_ok || !(token.kind == .Semicolon && token.synthetic) {
			break
		}
		hi -= 1
	}
	if lo >= hi {
		return 0, 0, false
	}
	return lo, hi, true
}

// Composes a diagnostic message from fixed parts in the text pool,
// answering the joined string. Anything unpoolable answers false.
@(private="package")
check_pool_compose :: proc(state: ^Check_State, a, b, c: string) -> (string, bool) {
	total := len(a) + len(b) + len(c)
	if total <= 0 || total > len(state.pool) - state.pool_used {
		return "", false
	}
	at := state.pool_used
	copy(state.pool[at:], a)
	at += len(a)
	copy(state.pool[at:], b)
	at += len(b)
	copy(state.pool[at:], c)
	at += len(c)
	state.pool_used = at
	return string(state.pool[state.pool_used - total:state.pool_used]), true
}

// Evaluates one conditional path expression (`value when cond else
// alternative`, possibly chained): the condition evaluates through
// ordinary evaluation, and the taken side recurses structurally.
// Anything unresolvable answers deferred only when a side awaits
// typing, else a silent skip.
@(private="package")
check_conditional_path_value :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> (value: Check_Value, deferred: bool, ok: bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Conditional_Expression {
		return {}, false, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return {}, false, false
	}
	value_id, cond_id, alt_id: syntax.Node_ID
	when_op := false
	seen_value := false
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return {}, false, false
		}
		#partial switch child.kind {
		case .Operator:
			if text, text_ok := check_span_text(state, child.span); text_ok && text == "when" {
				when_op = true
			}
		case:
			if !seen_value {
				value_id = kids[i]
				seen_value = true
			} else if cond_id == 0 {
				cond_id = kids[i]
			} else if alt_id == 0 {
				alt_id = kids[i]
			} else {
				return {}, false, false
			}
		}
	}
	if !when_op || value_id == 0 || cond_id == 0 || alt_id == 0 {
		return {}, false, false
	}
	saved := state.active
	state.active = nodes
	before := state.msg_used
	cond := check_eval(state, cond_id, scratch)
	grew := state.msg_used != before
	state.active = saved
	if state.error != .None {
		return {}, false, false
	}
	if cond.deferred {
		return {}, true, false
	}
	if grew || !cond.ok {
		return {}, false, false
	}
	when_diagnostics, when_error := semantic.check_when(state.artifact, cond.operand, node.span, state.description, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if when_error == .Exhausted {
		state.error = .Capacity
		return {}, false, false
	}
	if when_diagnostics > 0 {
		check_drain(state, when_diagnostics)
		return {}, false, false
	}
	settled, taken_error := semantic.check_when_taken(state.artifact, cond.operand, state.description)
	if taken_error != .None || settled == .Unknown {
		return {}, false, false
	}
	side := value_id if settled == .True else alt_id
	side_node, side_ok := check_at(nodes, side)
	if !side_ok {
		return {}, false, false
	}
	if side_node.kind == .Conditional_Expression {
		return check_conditional_path_value(state, nodes, side, scratch)
	}
	state.active = nodes
	before = state.msg_used
	result := check_eval(state, side, scratch)
	grew = state.msg_used != before
	state.active = saved
	if state.error != .None {
		return {}, false, false
	}
	if result.deferred {
		return {}, true, false
	}
	if grew || !result.ok {
		return {}, false, false
	}
	return result, false, true
}

// Checks that one foreign import path is a constant string: plain
// values evaluate through ordinary evaluation (undeclared names
// report there), and `when` conditionals select structurally.
// Anything else reports the reference wording with the written
// spelling at the path span. Empty paths report at the import
// statement span instead, with the `Syntax Error:` prefix only in
// single form. Deferred values answer deferred for a later attempt.
@(private="package")
check_foreign_path :: proc(state: ^Check_State, range: syntax.Token_Range, empty_span: source.Span, single_form: bool, scratch: mem.Allocator) -> (done: bool, deferred: bool) {
	root, parse_ok := check_select_parse(state, range)
	if !parse_ok {
		return true, false
	}
	node, node_ok := check_at(state.active, root)
	if !node_ok {
		return true, false
	}
	if node.kind == .Conditional_Expression {
		before := state.msg_used
		path_value, path_wait, path_ok := check_conditional_path_value(state, state.active, root, scratch)
		if state.error != .None {
			return true, false
		}
		if path_wait {
			return false, true
		}
		if !path_ok {
			if state.msg_used != before {
				return true, false
			}
			return check_foreign_path_spelling(state, node)
		}
		return check_foreign_path_value(state, node, path_value, state.msg_used != before, empty_span, single_form)
	}
	before := state.msg_used
	value := check_eval(state, root, scratch)
	grew := state.msg_used != before
	if state.error != .None {
		return true, false
	}
	if value.deferred {
		return false, true
	}
	return check_foreign_path_value(state, node, value, grew, empty_span, single_form)
}

// Concludes one evaluated path: constant strings pass (empty ones
// report the invalid-path wording at the import statement span),
// untyped constants report their domain word, reported values stay
// silent, and anything else reports the written spelling.
// Deferred values never reach here.
@(private="package")
check_foreign_path_value :: proc(state: ^Check_State, node: syntax.Node, value: Check_Value, grew: bool, empty_span: source.Span, single_form: bool) -> (done: bool, deferred: bool) {
	if value.ok && !grew && value.operand.constant != 0 {
		if info, info_error := semantic.constant_info(state.artifact, value.operand.constant); info_error == .None {
			if info.kind == .String {
				// Empty library paths are invalid: the reference
				// locates the whole import statement, prefixing
				// `Syntax Error:` only in single form.
				if text, text_error := semantic.constant_text(state.artifact, value.operand.constant); text_error == .None {
					if len(text) == 0 {
						before := "Invalid import path: ''"
						if single_form {
							before = "Syntax Error: Invalid import path: ''"
							state.select.import_syntax_error = true
						}
						if message, message_ok := check_pool_compose(state, before, "", ""); message_ok {
							check_report(state, empty_span, "SEM025", message)
						}
					}
				} else {
					state.error = .Artifact_Failure
				}
				return true, false
			}
			if value.operand.type == 0 {
				if word, word_ok := check_untyped_word(info.kind); word_ok {
					if text, text_ok := check_pool_compose(state, "Expected a constant string value, got value of type '", word, "'"); text_ok {
						check_report(state, node.span, "SEM025", text)
					}
					return true, false
				}
			}
		}
	}
	if grew {
		return true, false
	}
	return check_foreign_path_spelling(state, node)
}

// Answers the reference domain word for one untyped constant kind,
// mirroring the call-argument rendering. Anything else answers
// false so the caller reports the written spelling.
@(private="package", require_results)
check_untyped_word :: proc(kind: semantic.Constant_Kind) -> (string, bool) {
	#partial switch kind {
	case .Integer:
		return "untyped integer", true
	case .Rational, .Float_Bits:
		return "untyped float", true
	case .Boolean:
		return "untyped bool", true
	}
	return "", false
}

// Reports the constant-string wording with the written path
// spelling. Uncomposable spellings keep today's silent path.
@(private="package")
check_foreign_path_spelling :: proc(state: ^Check_State, node: syntax.Node) -> (done: bool, deferred: bool) {
	spelling, spelling_ok := check_node_text(state, node)
	if !spelling_ok {
		return true, false
	}
	text, text_ok := check_pool_compose(state, "Expected a constant string value, got '", spelling, "'")
	if !text_ok {
		return true, false
	}
	check_report(state, node.span, "SEM025", text)
	return true, false
}

// Borrows a discharged file-scope foreign body when available; otherwise
// parses it into a pass-owned buffer. Both paths use one selection-buffer
// slot. Grammar findings remain owned by discharge; failures answer false.
@(private="package")
check_consume_foreign_body :: proc(state: ^Check_State, open, close: int, foreign_scope := parser.Foreign_Body_Scope.File) -> (nodes: []syntax.Node, body: syntax.Node_ID, ok: bool) {
	select := &state.select
	if select.buf_count >= len(select.bufs) {
		return nil, 0, false
	}
	range := syntax.Token_Range{start = syntax.Token_Index(open), end = syntax.Token_Index(close + 1)}
	scratch_messages: [64]diagnostic.Message
	capacity, workspace_valid := parser.expression_workspace_capacity(state.workspace)
	if region, found := parsed_unit_region(state.parsed, .Foreign_Body, range, foreign_scope); found && (foreign_scope == .File || (workspace_valid && range.start <= range.end && u64(range.end - range.start) <= u64(capacity))) {
		if region.diagnostics > len(scratch_messages) {return nil, 0, false}
		select.bufs[select.buf_count] = nil
		select.buf_count += 1
		return region.nodes, region.root, true
	}
	measured, measure_error := parser.measure_foreign_body(state.snapshot, state.tokens, range, state.workspace, false, .File)
	if measure_error != .None || measured.node_count <= 0 {
		return nil, 0, false
	}
	buf := make([]syntax.Node, measured.node_count, state.allocator)
	if buf == nil {
		return nil, 0, false
	}
	parsed, parse_error := parser.parse_foreign_body(state.snapshot, state.tokens, range, state.workspace, false, .File, buf, scratch_messages[:])
	if parse_error != .None || parsed.body == 0 {
		delete(buf, state.allocator)
		return nil, 0, false
	}
	if parsed.node_count <= 0 || parsed.node_count > len(buf) {
		delete(buf, state.allocator)
		return nil, 0, false
	}
	nodes = buf[:parsed.node_count]
	select.bufs[select.buf_count] = nodes
	select.buf_count += 1
	return nodes, parsed.body, true
}

// Classifies one foreign value declaration into a check declaration
// plus its foreign shape. Names, operator shapes, and value kinds
// come from the retained foreign parse; token ranges are absolute,
// so the declaration checks without the tree. Anything outside the
// reference-pinned shapes answers false with no findings.
@(private="package")
check_classify_foreign_value :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, allow_grouped := false) -> (decl: Check_Decl, kind: Foreign_Kind, ok: bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Foreign_Value_Declaration {
		return {}, .None, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {
		return {}, .None, false
	}
	name: string
	name_span: source.Span
	name_count := 0
	ops: [4]string
	op_count := 0
	type_child, value_child: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return {}, .None, false
		}
		#partial switch child.kind {
		case .Name_List:
			grand: [BODY_KIDS]syntax.Node_ID
			grand_count := check_children(nodes, kids[i], grand[:])
			if grand_count < 0 {return {}, .None, false}
			for j in 0..<grand_count {
				grand_node, grand_ok := check_at(nodes, grand[j])
				if !grand_ok || grand_node.kind != .Name {
					return {}, .None, false
				}
				if text, text_ok := check_node_text(state, grand_node); text_ok {
					if name == "" && text != "_" {name = text; name_span = grand_node.span}
					name_count += 1
				} else {
					return {}, .None, false
				}
			}
		case .Operator:
			if op_count >= len(ops) {
				return {}, .None, false
			}
			if text, text_ok := check_span_text(state, child.span); text_ok {
				ops[op_count] = text
				op_count += 1
			} else {
				return {}, .None, false
			}
		case .Expression_List:
			if value_child != 0 {
				return {}, .None, false
			}
			value_child = kids[i]
		case:
			if type_child != 0 || value_child != 0 {
				return {}, .None, false
			}
			type_child = kids[i]
		}
	}
	if name_count == 0 || (!allow_grouped && name_count != 1) {
		return {}, .None, false
	}
	if name_count > 1 && (op_count != 1 || ops[0] != ":" || value_child != 0 || type_child == 0) {return {}, .None, false}
	if name == "" {return {}, .None, false}
	decl.node = id
	decl.name = name
	decl.name_span = name_span
	decl.decl_span = node.span
	decl.value_span = node.span
	if op_count == 1 && ops[0] == ":" && value_child == 0 && type_child != 0 {
		type_node, type_ok := check_at(nodes, type_child)
		if !type_ok {
			return {}, .None, false
		}
		decl.has_type = true
		decl.type_range = type_node.tokens
		decl.form = .Zero
		return decl, .Var, true
	}
	if (op_count == 2 && ops[0] == ":" && ops[1] == "=") || (op_count == 1 && ops[0] == ":=") {
		return decl, .Var_Default, true
	}
	if op_count == 2 && ops[0] == ":" && ops[1] == ":" && value_child != 0 && type_child == 0 {
		items: [4]syntax.Node_ID
		item_count := check_children(nodes, value_child, items[:])
		if item_count != 1 {
			return {}, .None, false
		}
		item, item_ok := check_at(nodes, items[0])
		if !item_ok {
			return {}, .None, false
		}
		if item.kind == .Procedure_Type {
			return decl, .Proc_Bare, true
		}
		if item.kind == .Procedure_Expression {
			parts: [4]syntax.Node_ID
			part_count := check_children(nodes, items[0], parts[:])
			if part_count < 1 {
				return {}, .None, false
			}
			head, head_ok := check_at(nodes, parts[0])
			if !head_ok || head.kind != .Procedure_Type {
				return {}, .None, false
			}
			if part_count == 1 {
				return decl, .Proc_Bare, true
			}
			if part_count == 2 {
				tail, tail_ok := check_at(nodes, parts[1])
				if !tail_ok {
					return {}, .None, false
				}
				if tail.kind == .Operator {
					if text, text_ok := check_span_text(state, tail.span); text_ok && text == "---" {
						decl.has_type = false
						decl.type_range = head.tokens
						decl.form = .Constant
						return decl, .Proc_Sig, true
					}
					return {}, .None, false
				}
				decl.foreign_body = tail.span
				return decl, .Proc_Body, true
			}
			return {}, .None, false
		}
		if item.kind == .Literal_Expression {
			return decl, .Value_Literal, true
		}
		if item.kind == .Struct_Type {
			return decl, .Value_Struct, true
		}
		return {}, .None, false
	}
	return {}, .None, false
}

// Records one classified declaration with its symbol, mirroring the
// file-level collection: constants and procedures keep their kinds,
// everything else is a variable. Artifact failures answer false.
@(private="package")
check_record_shape :: proc(state: ^Check_State, shape: Check_Decl, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int) -> bool {
	if recorded^ < 0 || recorded^ >= len(decls) || recorded^ >= len(symbols) {
		return false
	}
	kind := semantic.Symbol_Kind.Variable
	if shape.form == .Constant {
		kind = .Constant
	}
	if shape.form != .Typed && int(shape.value_range.start) < len(state.tokens) && state.tokens[int(shape.value_range.start)].kind == .Kw_Proc {
		kind = .Procedure
	}
	point := source.Span{shape.name_span.file, shape.name_span.start, shape.name_span.start}
	symbol, symbol_error := semantic.artifact_symbol(state.artifact, shape.name, state.scope, kind, 0, false, point)
	if symbol_error != .None || symbol == 0 {
		return false
	}
	decls[recorded^] = shape
	symbols[recorded^] = symbol
	recorded^ += 1
	return true
}

// Registers one `when` for selection and every declaration name in
// its subtree as pending: uses of absent pending names defer until
// selection settles instead of reporting early.
@(private="package")
check_register_when :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, is_outline: bool) {
	select := &state.select
	if select.when_count >= len(select.whens) {
		return
	}
	select.whens[select.when_count] = When_Record{nodes = nodes, id = id, outline = is_outline}
	select.when_count += 1
	check_register_names(state, nodes, id)
}

// Registers one name node as pending unless blank.
@(private="package")
check_register_name_node :: proc(state: ^Check_State, node: syntax.Node) {
	if node.kind != .Name {
		return
	}
	if text, text_ok := check_node_text(state, node); text_ok && text != "" && text != "_" {
		check_register_pending(state, text)
	}
}

// Walks one subtree registering every declaration name as pending.
// Outline declarations hold bare names; foreign trees wrap them in
// name lists. Extra names only delay findings (the settled pass
// reports survivors), so every name registers.
@(private="package")
check_register_names :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) {
	node, node_ok := check_at(nodes, id)
	if !node_ok {
		return
	}
	if node.kind == .Value_Declaration || node.kind == .Foreign_Value_Declaration {
		kids: [8]syntax.Node_ID
		count := check_children(nodes, id, kids[:])
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok {
				continue
			}
			if child.kind == .Name {
				check_register_name_node(state, child)
			} else if child.kind == .Name_List {
				grand: [BODY_KIDS]syntax.Node_ID
				grand_count := check_children(nodes, kids[i], grand[:])
				for j in 0..<grand_count {
					grand_node, grand_ok := check_at(nodes, grand[j])
					if grand_ok {
						check_register_name_node(state, grand_node)
					}
				}
			}
		}
		return
	}
	kids: [16]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	for i in 0..<count {
		check_register_names(state, nodes, kids[i])
	}
}

// Appends one name to the pending set unless already present.
@(private="package")
check_register_pending :: proc(state: ^Check_State, name: string) {
	select := &state.select
	for i in 0..<select.pending_count {
		if select.pending[i] == name {
			return
		}
	}
	if select.pending_count >= len(select.pending) {
		return
	}
	select.pending[select.pending_count] = name
	select.pending_count += 1
}

// Answers whether one absent name may still be selected. Only the
// undeclared-identifier path consults this, so hot lookups never
// touch it.
@(private="package", require_results)
check_select_pending :: proc(state: ^Check_State, name: string) -> bool {
	for i in 0..<state.select.pending_count {
		if state.select.pending[i] == name {
			return true
		}
	}
	return false
}

// Collects one taken-branch child: value declarations check in,
// nested whens register, and foreign regions consume their block.
@(private="package")
check_collect_branch_child :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, is_outline: bool, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int, scratch: mem.Allocator) -> bool {
	child, child_ok := check_at(nodes, id)
	if !child_ok {
		return true
	}
	if child.kind == .Attributed_Declaration {
		unwrapped, wrap := check_unwrap_file_attr(nodes, id)
		inner, inner_ok := check_at(nodes, unwrapped)
		if !inner_ok {
			return true
		}
		if inner.kind == .Value_Declaration {
			if !is_outline {
				return true
			}
			shape, shape_ok := check_form_in(state, nodes, unwrapped)
			if !shape_ok {
				return true
			}
			shape.attr_wrapper = wrap
			if !check_record_shape(state, shape, decls, symbols, recorded) {
				return false
			}
			return true
		}
		if inner.kind == .Foreign_Value_Declaration {
			if is_outline {
				return true
			}
			return check_record_foreign(state, nodes, unwrapped, wrap, decls, symbols, recorded)
		}
		if inner.kind == .Import_Declaration {
			return true
		}
		if inner.kind == .Region {
			return check_collect_branch_child(state, nodes, unwrapped, is_outline, decls, symbols, recorded, scratch)
		}
		return true
	}
	#partial switch child.kind {
	case .Value_Declaration:
		if !is_outline {
			return true
		}
		shape, shape_ok := check_form_in(state, nodes, id)
		if !shape_ok {
			return true
		}
		if !check_record_shape(state, shape, decls, symbols, recorded) {
			return false
		}
		return true
	case .Foreign_Value_Declaration:
		if is_outline {
			return true
		}
		return check_record_foreign(state, nodes, id, 0, decls, symbols, recorded)
	case .When_Statement:
		check_register_when(state, nodes, id, is_outline)
		return true
	case .Region:
		start := int(child.tokens.start)
		end := int(child.tokens.end)
		if end - start < 2 {
			return true
		}
		first, first_ok := check_foreign_token(state, start, end)
		if !first_ok || first.kind != .Kw_Foreign {
			return true
		}
		second, second_ok := check_foreign_token(state, start + 1, end)
		if second_ok && second.kind == .Kw_Import {
			return true
		}
		return check_collect_foreign_region(state, start, end, decls, symbols, recorded, scratch)
	}
	return true
}

// Collects the taken declarations of one branch node: block
// children, do-body singles, or nested chains (which register for
// their own selection). Anything else stays unchecked.
@(private="package")
check_collect_branch :: proc(state: ^Check_State, nodes: []syntax.Node, branch: syntax.Node_ID, is_outline: bool, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int, scratch: mem.Allocator) -> bool {
	node, node_ok := check_at(nodes, branch)
	if !node_ok {
		return true
	}
	#partial switch node.kind {
	case .Block_Statement:
		kids: [64]syntax.Node_ID
		count := check_children(nodes, branch, kids[:])
		for i in 0..<count {
			if !check_collect_branch_child(state, nodes, kids[i], is_outline, decls, symbols, recorded, scratch) {
				return false
			}
		}
		return true
	case .Do_Body:
		kids: [8]syntax.Node_ID
		count := check_children(nodes, branch, kids[:])
		for i in 0..<count {
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok || child.kind == .Operator {
				continue
			}
			if !check_collect_branch_child(state, nodes, kids[i], is_outline, decls, symbols, recorded, scratch) {
				return false
			}
		}
		return true
	case .When_Statement:
		check_register_when(state, nodes, branch, is_outline)
		return true
	}
	return true
}

// Checks a foreign library name in its enclosing scope. A local binding
// shadows file imports; otherwise the import table takes precedence over
// ordinary file names. Source findings do not prevent body checking.
@(private="package")
check_foreign_library_name :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string, span: source.Span) -> bool {
	file_scope := check_file_scope(state, scope)
	found, lookup_error := semantic.lookup_name(state.artifact, scope, name)
	if lookup_error != .None && lookup_error != .Unresolved {state.error = .Artifact_Failure; return false}
	if check_foreign_library_alias(state, found) {return true}
	local := false
	if found != 0 {
		owner, owner_error := semantic.symbol_scope(state.artifact, found)
		if owner_error != .None {state.error = .Artifact_Failure; return false}
		local = owner != file_scope
	}
	if !local {
		matched, plain := check_match_foreign_lib(state, name)
		if matched {return true}
		if !plain && found == 0 {
			saved := state.scope
			state.scope = scope
			value := check_ident(state, syntax.Node{kind = .Identifier_Expression, span = span}, name)
			state.scope = saved
			if state.error != .None {return false}
			if value.poisoned {return true}
			if value.deferred {
				_, diagnostics, use_error := semantic.check_use(state.artifact, scope, name, span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if use_error == .Exhausted {state.error = .Capacity; return false}
				if use_error != .None {state.error = .Artifact_Failure; return false}
				return check_drain(state, diagnostics)
			}
			if !value.ok {state.error = .Artifact_Failure; return false}
		}
	}
	text, text_ok := check_pool_compose(state, "'", name, "' cannot be used as a library name")
	if !text_ok {state.error = .Capacity; return false}
	check_report(state, span, "SEM025", text)
	return state.error == .None
}

// Consumes one foreign block region and collects declarations while
// registering inner whens. Named headers join the declaration fixpoint.
@(private="package")
check_collect_foreign_region :: proc(state: ^Check_State, start, end: int, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int, scratch: mem.Allocator) -> bool {
	lib, span, named, open, close, scan_ok := check_scan_foreign_block(state, start, end)
	if !scan_ok {
		return true
	}
	if named {
		if recorded^ < 0 || recorded^ >= len(decls) || recorded^ >= len(symbols) {state.error = .Capacity; return false}
		decls[recorded^] = Check_Decl{name = lib, name_span = span, foreign_kind = .Block_Header}
		symbols[recorded^] = 0
		recorded^ += 1
	}
	nodes, body, consume_ok := check_consume_foreign_body(state, open, close)
	if !consume_ok {
		return true
	}
	body_node, body_ok := check_at(nodes, body)
	if !body_ok {
		return true
	}
	_ = body_node
	kids: [128]syntax.Node_ID
	count := check_children(nodes, body, kids[:])
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			continue
		}
		#partial switch child.kind {
		case .Foreign_Value_Declaration:
			if !check_record_foreign(state, nodes, kids[i], 0, decls, symbols, recorded) {
				return false
			}
		case .Attributed_Declaration:
			unwrapped, wrap := check_unwrap_file_attr(nodes, kids[i])
			inner, inner_ok := check_at(nodes, unwrapped)
			if !inner_ok {
				continue
			}
			if inner.kind != .Foreign_Value_Declaration {
				continue
			}
			if !check_record_foreign(state, nodes, unwrapped, wrap, decls, symbols, recorded) {
				return false
			}
		case .When_Statement:
			check_register_when(state, nodes, kids[i], false)
		}
	}
	return true
}

// Records one foreign value declaration: variables and signatures
// declare symbols and check through the shared paths, while
// rejected shapes record symbol-less so their reference wording
// reports and their names stay absent. Anything unclassifiable
// stays silent.
// Answers one foreign value's procedure-type span for
// signature-adjacent findings, mirroring the classifier walk:
// a direct procedure type or one behind a procedure expression.
// Anything else answers unhappy.
@(private="package", require_results)
check_foreign_proc_span :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (span: source.Span, ok: bool) {
	node, node_ok := check_at(nodes, id)
	if !node_ok || node.kind != .Foreign_Value_Declaration {
		return {}, false
	}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			return {}, false
		}
		target := kids[i]
		if child.kind == .Expression_List {
			// Bare procedure types nest behind a single-item
			// value list, mirroring the classifier walk.
			parts: [4]syntax.Node_ID
			part_count := check_children(nodes, kids[i], parts[:])
			if part_count != 1 {
				continue
			}
			part, part_ok := check_at(nodes, parts[0])
			if !part_ok || (part.kind != .Procedure_Type && part.kind != .Procedure_Expression) {
				continue
			}
			target = parts[0]
			child = part
		}
		if child.kind == .Procedure_Expression {
			parts: [4]syntax.Node_ID
			part_count := check_children(nodes, target, parts[:])
			found := false
			for j in 0..<part_count {
				part, part_ok := check_at(nodes, parts[j])
				if !part_ok {
					return {}, false
				}
				if part.kind == .Procedure_Type {
					target = parts[j]
					found = true
					break
				}
			}
			if !found {
				continue
			}
		} else if child.kind != .Procedure_Type {
			continue
		}
		type_node, type_ok := check_at(nodes, target)
		if !type_ok {
			return {}, false
		}
		return type_node.span, true
	}
	return {}, false
}

@(private="package")
check_record_foreign :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, wrapper: syntax.Node_ID, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int) -> bool {
	shape, kind, class_ok := check_classify_foreign_value(state, nodes, id, wrapper == 0)
	if !class_ok {
		return true
	}
	shape.foreign_kind = kind
	shape.attr_wrapper = wrapper
	shape.attr_nodes = nodes
	if kind == .Var && wrapper == 0 {
		for list, list_index in nodes {
			if list.parent != id || list.kind != .Name_List {continue}
			name_count := 0
			for name_node in nodes {if name_node.parent == syntax.Node_ID(list_index + 1) && name_node.kind == .Name {name_count += 1}}
			if name_count <= 1 {break}
			shape.foreign_group = recorded^ + 1
			for name_node in nodes {
				if name_node.parent != syntax.Node_ID(list_index + 1) || name_node.kind != .Name {continue}
				name, name_ok := check_node_text(state, name_node)
				if !name_ok {return false}
				if name == "_" {continue}
				shape.name = name
				shape.name_span = name_node.span
				if !check_record_shape(state, shape, decls, symbols, recorded) {return false}
			}
			return true
		}
	}
	if kind == .Var || kind == .Proc_Sig {
		return check_record_shape(state, shape, decls, symbols, recorded)
	}
	if recorded^ < 0 || recorded^ >= len(decls) || recorded^ >= len(symbols) {
		return false
	}
	decls[recorded^] = shape
	symbols[recorded^] = 0
	recorded^ += 1
	return true
}

// Answers the file root id of one outline, or zero.
@(private="package", require_results)
check_file_root :: proc(nodes: []syntax.Node, count: int) -> syntax.Node_ID {
	limit := count
	if limit > len(nodes) {
		limit = len(nodes)
	}
	for node, i in nodes[:limit] {
		if node.kind == .File {
			return syntax.Node_ID(i + 1)
		}
	}
	return 0
}

// Matches a name against the file's foreign imports.
@(private="package", require_results)
check_foreign_import_name :: proc(state: ^Check_State, name: string) -> bool {
	for i in 0..<state.select.lib_count {
		if state.select.libs[i].named && state.select.libs[i].name == name {return true}
	}
	return false
}

@(private="package", require_results)
check_foreign_library_alias :: proc(state: ^Check_State, symbol: semantic.Symbol_ID) -> bool {
	if symbol == 0 {return false}
	for alias in state.foreign_library_aliases {if alias == symbol {return true}}
	return false
}

@(private="package")
check_record_foreign_library_alias :: proc(state: ^Check_State, symbol: semantic.Symbol_ID) -> bool {
	if symbol == 0 {state.error = .Artifact_Failure; return false}
	if check_foreign_library_alias(state, symbol) {return true}
	if state.foreign_library_aliases == nil {
		state.foreign_library_aliases = make([dynamic]semantic.Symbol_ID, 0, 8, state.allocator)
		if state.foreign_library_aliases == nil {state.error = .Capacity; return false}
	}
	if reserve(&state.foreign_library_aliases, len(state.foreign_library_aliases) + 1) != nil {state.error = .Capacity; return false}
	if append(&state.foreign_library_aliases, symbol) != 1 {state.error = .Capacity; return false}
	return true
}

// Resolves whether a visible name denotes a library, without reporting a use.
@(private="package")
check_foreign_library_binding :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string, symbol: semantic.Symbol_ID) -> bool {
	if check_foreign_library_alias(state, symbol) {return true}
	if !check_foreign_import_name(state, name) {return false}
	if symbol != 0 {
		owner, err := semantic.symbol_scope(state.artifact, symbol)
		if err != .None {state.error = .Artifact_Failure; return false}
		if owner != check_file_scope(state, scope) {return false}
	}
	return true
}

// A constant alias can name a library without using it as a value.
@(private="package")
check_foreign_library_alias_target :: proc(state: ^Check_State, scope: semantic.Scope_ID, nodes: []syntax.Node, root: syntax.Node_ID, local_constant := false) -> bool {
	inner := body_unwrap_value(nodes, root)
	node, ok := check_at(nodes, inner)
	if !ok || node.kind != .Identifier_Expression {return false}
	name, name_ok := check_node_text(state, node)
	if !name_ok {return false}
	symbol, err := semantic.lookup_name(state.artifact, scope, name)
	if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
	effective_scope := scope
	if local_constant && symbol != 0 {
		saved_scope, saved_const := state.scope, state.const_eval
		state.scope, state.const_eval = scope, true
		skipped, parent, skip_ok := check_skip_block_var(state, symbol, name)
		state.scope, state.const_eval = saved_scope, saved_const
		if !skip_ok {state.error = .Artifact_Failure; return false}
		symbol, effective_scope = skipped, parent
	}
	return check_foreign_library_binding(state, effective_scope, name, symbol)
}

// Reports a foreign-library name used as a value or type unless a local
// symbol shadows it. The caller supplies the visible symbol (or zero).
@(private="package")
check_foreign_library_use :: proc(state: ^Check_State, scope: semantic.Scope_ID, name: string, span: source.Span, symbol: semantic.Symbol_ID) -> bool {
	if !check_foreign_library_binding(state, scope, name, symbol) {return state.error != .None}
	message, ok := check_pool_compose(state, "Use of library '", name, "' not in foreign block")
	if !ok {state.error = .Capacity; return true}
	check_report(state, span, "SEM025", message)
	return true
}

// Matches one block library name against the file's foreign imports,
// answering whether a foreign import matched and whether a plain import
// holds the name.
@(private="package", require_results)
check_match_foreign_lib :: proc(state: ^Check_State, lib: string) -> (matched, plain: bool) {
	if check_foreign_import_name(state, lib) {return true, false}
	return check_match_plain_import(state, lib)
}

// Scans the outline for a plain import holding one name.
@(private="package", require_results)
check_match_plain_import :: proc(state: ^Check_State, lib: string) -> (matched, plain: bool) {
	file := check_file_root(state.outline, state.node_count)
	for node, i in state.outline[:state.node_count] {
		id := syntax.Node_ID(i + 1)
		if node.kind != .Import_Declaration || node.parent != file {
			continue
		}
		_ = node
		kids: [8]syntax.Node_ID
		count := check_children(state.outline, id, kids[:])
		for j in 0..<count {
			child, child_ok := check_at(state.outline, kids[j])
			if child_ok && child.kind == .Name {
				if text, text_ok := check_node_text(state, child); text_ok && text == lib {
					return false, true
				}
			}
		}
	}
	return false, false
}

// Checks one foreign import's brace-list paths, validating every
// path slot.
// wording, empty lists the missing-paths wording, single forms the
// quoted-path wording, and list forms check every path. Deferred
// paths answer deferred for a later attempt.
@(private="package")
check_attempt_lib :: proc(state: ^Check_State, index: int, scratch: mem.Allocator) -> (deferred: bool) {
	select := &state.select
	lib := &select.libs[index]
	if lib.paths_done {
		return false
	}
	// Header shapes (blank names, empty lists, single paths) stay
	// the discharge pass's findings: malformed headers never reach
	// checking. Brace-list paths check every slot; single paths
	// check the one slot (empty paths are invalid). Deferred
	// paths answer deferred for a later attempt.
	if !lib.list {
		if !lib.has_single {
			lib.paths_done = true
			return false
		}
		_, wait := check_foreign_path(state, lib.single, lib.stmt_span, true, scratch)
		if state.error != .None {
			return false
		}
		if !wait {
			lib.paths_done = true
		}
		return wait
	}
	segments: [64]syntax.Token_Range
	count := check_split_foreign_paths(state, lib.list_start, lib.list_end, segments[:])
	if count <= 0 {
		// Empty lists never reach checking with a clean unit:
		// the grammar owns them.
		lib.paths_done = true
		return false
	}
	still := false
	for i in 0..<count {
		done, wait := check_foreign_path(state, segments[i], lib.stmt_span, false, scratch)
		_ = done
		still = still || wait
		if state.error != .None {
			return false
		}
	}
	if !still {
		lib.paths_done = true
	}
	return still
}

// Attempts every unresolved selection: whens select and collect
// taken branches (registering chained whens), and imports check
// their paths. Newly registered whens join the same attempt.
@(private="package")
check_attempt_selection :: proc(state: ^Check_State, decls: []Check_Decl, symbols: []semantic.Symbol_ID, recorded: ^int, scratch: mem.Allocator) -> bool {
	select := &state.select
	i := 0
	for i < select.when_count {
		if state.error != .None {
			return false
		}
		record := &select.whens[i]
		i += 1
		if record.resolved {
			continue
		}
		taken, outcome := check_select_condition(state, record.nodes, record.id, scratch)
		if state.error != .None {
			return false
		}
		if outcome == .Deferred {
			continue
		}
		record.resolved = true
		if taken == .Unknown {
			continue
		}
		_, then_branch, alternative, parts_ok := check_file_when_parts(state, record.nodes, record.id)
		if !parts_ok {
			continue
		}
		branch := then_branch if taken == .True else alternative
		if branch == 0 {
			continue
		}
		if !check_collect_branch(state, record.nodes, branch, record.outline, decls, symbols, recorded, scratch) {
			return false
		}
	}
	for j in 0..<select.lib_count {
		if state.error != .None {
			return false
		}
		check_attempt_lib(state, j, scratch)
	}
	if !select.lib_names_done {
		settled := true
		for lib in select.libs[:select.lib_count] {if !lib.paths_done {settled = false; break}}
		if settled {
			select.lib_names_done = true
			if !select.import_syntax_error {
				for lib, lib_index in select.libs[:select.lib_count] {
					if !lib.named || lib.name == "_" {continue}
					for previous in select.libs[:lib_index] {
						if previous.named && previous.name == lib.name {
							if !check_report_redeclare(state, lib.name, lib.span, previous.span) {return false}
							break
						}
					}
				}
			}
		}
	}
	return true
}

// Checks one non-variable foreign declaration: signatures resolve
// their procedure type with no body walk, and every rejected shape
// reports its reference wording and concludes. Variables share the
// ordinary zero-value path and never reach here.
@(private="package")
check_foreign_one :: proc(state: ^Check_State, index: int, scratch: mem.Allocator) -> (bool, Check_Step) {
	decl := state.decls[index]
	// Foreign attributes validate before shape handling: only
	// signatures, bodies, and variables recognize entries while
	// rejected shapes report every entry unknown.
	if decl.attr_wrapper != 0 {
		nodes := decl.attr_nodes
		if nodes == nil {
			nodes = state.outline
		}
		recognized := decl.foreign_kind == .Proc_Sig || decl.foreign_kind == .Proc_Body || decl.foreign_kind == .Var || decl.foreign_kind == .Var_Default
		is_proc := decl.foreign_kind == .Proc_Sig || decl.foreign_kind == .Proc_Body
		proc_span := decl.decl_span
		if span, span_ok := check_foreign_proc_span(nodes, decl.node); span_ok {
			proc_span = span
		}
		flags, attr_reported, attr_wait := check_foreign_attr_policy(state, nodes, decl.attr_wrapper, decl.decl_span, decl.name_span, proc_span, is_proc, recognized, scratch)
		if state.error != .None {
			return true, .Skipped
		}
		if attr_wait {
			return false, .Deferred
		}
		state.decls[index].attr_flags = flags
		state.decls[index].has_attr = true
		check_record_attr_symbol(state, state.symbols[index], flags)
		if state.error != .None {
			return true, .Skipped
		}
		_ = attr_reported
	}
	switch decl.foreign_kind {
	case .Block_Header:
		if !state.foreign_headers_ready {return true, .Deferred}
		if !check_foreign_library_name(state, state.scope, decl.name, decl.name_span) {return true, .Skipped}
		return true, .Checked
	case .None, .Var:
		return false, .Checked
	case .Proc_Sig:
		return check_foreign_sig(state, index, scratch)
	case .Proc_Body:
		check_report(state, decl.foreign_body, "SEM025", "A foreign procedure cannot have a body")
		return true, .Checked
	case .Proc_Bare:
		check_report_notes(state, decl.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got procedure type", "\tDid you forget to append '---' to the procedure?", "")
		return true, .Checked
	case .Var_Default:
		point := source.Span{decl.name_span.file, decl.name_span.start, decl.name_span.start}
		check_report(state, point, "SEM025", "A foreign variable declaration cannot have a default value")
		return true, .Checked
	case .Value_Literal:
		check_report(state, decl.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got basic literal")
		return true, .Checked
	case .Value_Struct:
		check_report(state, decl.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got struct type")
		return true, .Checked
	}
	return false, .Checked
}

// Climbs one scope to the file root for library diagnostics:
// imports resolve at file scope even from procedure bodies.
// Climbing failures fall back to the given scope so findings
// still report instead of failing the pass.
@(private="package", require_results)
check_file_scope :: proc(state: ^Check_State, scope: semantic.Scope_ID) -> semantic.Scope_ID {
	current := scope
	for current != 0 {
		parent, parent_error := semantic.scope_parent(state.artifact, current)
		if parent_error != .None {
			return scope
		}
		if parent == 0 {
			return current
		}
		current = parent
	}
	return scope
}

// Declares one foreign body name with its type and kind in the
// walk scope, mirroring the body-name entry (shadow reporting,
// duplicate symbols for validation, walk bookkeeping).
@(private="package")
body_declare_foreign :: proc(walker: ^Body_Walker, name: string, span: source.Span, type: semantic.Type_ID, kind: semantic.Symbol_Kind) -> bool {
	state := walker.state
	if body_result_shadowed(walker, name, span, true) {
		return false
	}
	symbol, symbol_error := semantic.artifact_symbol(state.artifact, name, walker.scope, kind, 0, false, span)
	if symbol_error != .None || symbol == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if type == 0 {
		if !check_mark_stubbed(state, symbol) {return false}
	} else {
		if assign_error := semantic.artifact_assign_symbol_type(state.artifact, symbol, type); assign_error != .None {
			state.error = .Artifact_Failure
			return false
		}
	}
	if append(&walker.declared, name) != 1 {
		state.error = .Capacity
		return false
	}
	return true
}

// Retrieves or parses one foreign declaration's type without publishing grammar
// findings. Standalone scratch remains valid only until the next parse.
@(private="package")
check_foreign_parse_type :: proc(state: ^Check_State, range: syntax.Token_Range, origin: []syntax.Node = nil, declaration: syntax.Node_ID = 0, signature := true) -> (nodes: []syntax.Node, root: syntax.Node_ID, ok: bool) {
	capacity, valid := parser.expression_workspace_capacity(state.workspace)
	if valid && range.start <= range.end && u64(range.end - range.start) <= u64(capacity) {
		retained, needed, found := parsed_foreign_type(state.parsed, origin, declaration, range, signature)
		if found {
			if needed > len(state.nodes) || range.start >= range.end || u64(range.end) >= u64(len(state.tokens)) {return nil, 0, false}
			return origin, retained, true
		}
	}
	scratch_messages: [8]diagnostic.Message
	parsed, parse_error := parser.parse_type(state.snapshot, state.tokens, range, state.workspace, false, state.nodes, scratch_messages[:])
	if parse_error != .None || parsed.has_errors || parsed.diagnostic_count > 0 || parsed.type_node == 0 {
		return nil, 0, false
	}
	if parsed.node_count <= 0 || parsed.node_count > len(state.nodes) {
		return nil, 0, false
	}
	return state.nodes[:parsed.node_count], parsed.type_node, true
}

// Resolves one foreign signature's procedure type and declares the
// procedure with no body walk. Deferred types retry; anything else
// concludes through the shared procedure-type path.
@(private="package")
check_foreign_sig :: proc(state: ^Check_State, index: int, scratch: mem.Allocator) -> (bool, Check_Step) {
	decl := state.decls[index]
	nodes, root, parsed := check_foreign_parse_type(state, decl.type_range, decl.attr_nodes, decl.node)
	if !parsed {return false, .Skipped}
	made, made_ok := check_proc_type(state, decl.name, state.scope, nodes, root, "\"c\"", scratch)
	if state.error != .None {
		return true, .Skipped
	}
	if !made_ok {
		return false, .Deferred
	}
	if assign_error := semantic.artifact_assign_symbol_type(state.artifact, state.symbols[index], made); assign_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	if kind_error := semantic.artifact_assign_symbol_kind(state.artifact, state.symbols[index], .Procedure); kind_error != .None {
		state.error = .Artifact_Failure
		return true, .Skipped
	}
	// Signature-dependent attribute rules validate now that the
	// type resolved: `init`/`fini` shapes, contextless convention,
	// and void `require_results`.
	decl_sig := state.decls[index]
	if decl_sig.has_attr && (decl_sig.attr_flags.init_attr || decl_sig.attr_flags.fini_attr || decl_sig.attr_flags.require_results) {
		attr_nodes := decl_sig.attr_nodes
		if attr_nodes == nil {
			attr_nodes = state.outline
		}
		proc_span := decl_sig.decl_span
		if span, span_ok := check_foreign_proc_span(attr_nodes, decl_sig.node); span_ok {
			proc_span = span
		}
		sig_reported, void_require := check_proc_sig_attrs(state, attr_nodes, decl_sig.attr_wrapper, decl_sig.name_span, proc_span, made, scratch)
		if state.error != .None {
			return true, .Skipped
		}
		if void_require {
			state.decls[index].attr_flags.require_results = false
			// Phase one already recorded the symbol: void
			// results retract the call-site flag so only the
			// not-needed finding reports.
			if state.require_results != nil {
				delete_key(&state.require_results, state.symbols[index])
			}
		}
		_ = sig_reported
	}
	return true, .Checked
}

// Checks one foreign block statement in a body walk: library
// matching against the file imports, then selection and inline
// declaration in the walk scope. Untaken branches contribute
// nothing; taken declarations check like ordinary locals with no
// body walks; taken calls stay unchecked. Anything unselectable
// keeps the unchecked path; deferred dependencies retry the walk.
@(private="package")
check_body_foreign :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	saved_active := state.active
	defer state.active = saved_active
	node, node_ok := check_at(active, id)
	if !node_ok || node.kind != .Foreign_Block_Declaration {
		return
	}
	kids: [8]syntax.Node_ID
	count := check_children(active, id, kids[:])
	lib, span, named := "", source.Span{}, false
	region: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(active, kids[i])
		if !child_ok {
			return
		}
		#partial switch child.kind {
		case .Name:
			if text, text_ok := check_node_text(state, child); text_ok && text != "" && text != "_" {
				lib, span, named = text, child.span, true
			} else if text_ok {
				span = child.span
			}
		case .Foreign_Body_Region:
			region = kids[i]
		}
	}
	if region == 0 {
		return
	}
	if named && !check_foreign_library_name(state, walker.scope, lib, span) {return}
	region_node, region_ok := check_at(active, region)
	if !region_ok {
		return
	}
	open := int(region_node.tokens.start)
	close := int(region_node.tokens.end) - 1
	nodes, body, consume_ok := check_consume_foreign_body(state, open, close, .Procedure)
	if !consume_ok {
		return
	}
	body_walk_foreign_items(walker, nodes, body)
}

// Answers the reference span for one taken foreign control
// statement: whole single-line statements, but a one-byte point
// for multiline ones, matching the reference's measured spans.
@(private="package", require_results)
body_foreign_control_span :: proc(state: ^Check_State, span: source.Span) -> source.Span {
	if u64(span.end) <= u64(len(state.text)) && span.start < span.end {
		for i in span.start..<span.end {
			if state.text[i] == '\n' {
				return source.Span{span.file, span.start, span.start + 1}
			}
		}
	}
	return span
}

// Walks one taken foreign branch body: declarations declare,
// nested selections recurse, calls stay unchecked, and control
// statements take the reference wording. Anything else stays
// silent. Deferred dependencies retry the walk.
@(private="package")
body_walk_foreign_items :: proc(walker: ^Body_Walker, nodes: []syntax.Node, body: syntax.Node_ID) {
	state := walker.state
	kids: [128]syntax.Node_ID
	count := check_children(nodes, body, kids[:])
	for i in 0..<count {
		if state.error != .None || walker.deferred {
			return
		}
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {
			continue
		}
		#partial switch child.kind {
		case .Foreign_Value_Declaration, .Attributed_Declaration:
			body_declare_foreign_value(walker, nodes, kids[i])
		case .When_Statement:
			check_register_names(state, nodes, kids[i])
			taken, outcome := check_select_condition(state, nodes, kids[i], walker.scratch)
			if state.error != .None {
				return
			}
			if outcome == .Deferred {
				walker.deferred = true
				return
			}
			if taken == .Unknown {
				continue
			}
			_, then_branch, alternative, parts_ok := check_file_when_parts(state, nodes, kids[i])
			if !parts_ok {
				continue
			}
			branch := then_branch if taken == .True else alternative
			if branch == 0 {
				continue
			}
			body_walk_foreign_branch(walker, nodes, branch)
		case .If_Statement, .Switch_Statement, .Block_Statement, .For_Statement, .Range_For_Statement, .Return_Statement, .Defer_Statement:
			check_report(state, body_foreign_control_span(state, child.span), "SEM025", "Syntax Error: Foreign blocks only allow procedure and variable declarations")
		}
	}
}

// Walks one taken foreign branch node: block children, do-body
// singles, or nested selections for chains.
@(private="package")
body_walk_foreign_branch :: proc(walker: ^Body_Walker, nodes: []syntax.Node, branch: syntax.Node_ID) {
	state := walker.state
	node, node_ok := check_at(nodes, branch)
	if !node_ok {
		return
	}
	#partial switch node.kind {
	case .Block_Statement:
		body_walk_foreign_items(walker, nodes, branch)
	case .Do_Body:
		kids: [8]syntax.Node_ID
		count := check_children(nodes, branch, kids[:])
		for i in 0..<count {
			if state.error != .None || walker.deferred {
				return
			}
			child, child_ok := check_at(nodes, kids[i])
			if !child_ok || child.kind == .Operator {
				continue
			}
			if child.kind == .Foreign_Value_Declaration || child.kind == .Attributed_Declaration {
				body_declare_foreign_value(walker, nodes, kids[i])
			} else if child.kind == .When_Statement {
				check_register_names(state, nodes, kids[i])
				taken, outcome := check_select_condition(state, nodes, kids[i], walker.scratch)
				if state.error != .None {
					return
				}
				if outcome == .Deferred {
					walker.deferred = true
					return
				}
				if taken == .Unknown {
					continue
				}
				_, then_branch, alternative, parts_ok := check_file_when_parts(state, nodes, kids[i])
				if !parts_ok {
					continue
				}
				nested := then_branch if taken == .True else alternative
				if nested != 0 {
					body_walk_foreign_branch(walker, nodes, nested)
				}
			} else if child.kind == .If_Statement || child.kind == .Switch_Statement || child.kind == .Block_Statement || child.kind == .For_Statement || child.kind == .Range_For_Statement || child.kind == .Return_Statement || child.kind == .Defer_Statement {
				check_report(state, body_foreign_control_span(state, child.span), "SEM025", "Syntax Error: Foreign blocks only allow procedure and variable declarations")
			}
		}
	case .When_Statement:
		check_register_names(state, nodes, branch)
		taken, outcome := check_select_condition(state, nodes, branch, walker.scratch)
		if state.error != .None {
			return
		}
		if outcome == .Deferred {
			walker.deferred = true
			return
		}
		if taken == .Unknown {
			return
		}
		_, then_branch, alternative, parts_ok := check_file_when_parts(state, nodes, branch)
		if !parts_ok {
			return
		}
		nested := then_branch if taken == .True else alternative
		if nested != 0 {
			body_walk_foreign_branch(walker, nodes, nested)
		}
	}
}

// Records require/deprecated policy for one freshly declared
// body-foreign name by scope lookup. Anything unresolvable stays
// silent; the declaration itself already concluded.
@(private="package")
body_record_foreign_flags :: proc(walker: ^Body_Walker, name: string, flags: Attr_Flags) {
	if !flags.require_results && !flags.has_deprecated {
		return
	}
	state := walker.state
	symbol, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error != .None || symbol == 0 {
		return
	}
	check_record_attr_symbol(state, symbol, flags)
}

// Declares one taken foreign value in the walk scope: variables
// and signatures check through the shared entries with no body
// walks, while rejected shapes report their reference wordings.
// Attributes validate through the foreign policy with signature
// rules once procedure types resolve. Deferred dependencies retry
// the walk.
@(private="package")
body_declare_foreign_value :: proc(walker: ^Body_Walker, nodes: []syntax.Node, id: syntax.Node_ID) {
	state := walker.state
	unwrapped := id
	wrapper: syntax.Node_ID
	if node, node_ok := check_at(nodes, id); node_ok && node.kind == .Attributed_Declaration {
		unwrapped, wrapper = body_unwrap_attr(nodes, id)
	}
	shape, kind, class_ok := check_classify_foreign_value(state, nodes, unwrapped, true)
	if !class_ok {
		return
	}
	flags: Attr_Flags
	if wrapper != 0 {
		recognized := kind == .Proc_Sig || kind == .Proc_Body || kind == .Var || kind == .Var_Default
		is_proc := kind == .Proc_Sig || kind == .Proc_Body
		proc_span := shape.decl_span
		if span, span_ok := check_foreign_proc_span(nodes, unwrapped); span_ok {
			proc_span = span
		}
		policy_flags: Attr_Flags
		attr_reported, attr_wait: bool
		if kind == .Var || kind == .Var_Default {
			policy_flags, attr_reported, attr_wait = check_body_attr_policy(state, nodes, wrapper, shape.decl_span, false, walker.scratch, true)
		} else {
			policy_flags, attr_reported, attr_wait = check_foreign_attr_policy(state, nodes, wrapper, shape.decl_span, shape.name_span, proc_span, is_proc, recognized, walker.scratch)
		}
		if state.error != .None {
			return
		}
		if attr_wait {
			walker.deferred = true
			return
		}
		_ = attr_reported
		flags = policy_flags
	}
	switch kind {
	case .None, .Block_Header:
		return
	case .Var:
		type_id, type_ok, reported := body_foreign_type(walker, shape, nodes)
		if !type_ok && !reported {return}
		for list, list_index in nodes {
			if list.parent != unwrapped || list.kind != .Name_List {continue}
			for name_node in nodes {
				if name_node.parent != syntax.Node_ID(list_index + 1) || name_node.kind != .Name {continue}
				name, name_ok := check_node_text(state, name_node)
				if !name_ok {return}
				if name == "_" {continue}
				if !body_declare_foreign(walker, name, name_node.span, type_id, .Variable) {return}
				body_record_foreign_flags(walker, name, flags)
			}
		}
	case .Proc_Sig:
		type_id, type_ok, reported := body_foreign_proc_type(walker, shape, nodes)
		if !type_ok {
			if reported {_ = body_declare_foreign(walker, shape.name, shape.name_span, 0, .Procedure)}
			return
		}
		if wrapper != 0 && (flags.init_attr || flags.fini_attr || flags.require_results) {
			proc_span := shape.decl_span
			if span, span_ok := check_foreign_proc_span(nodes, unwrapped); span_ok {
				proc_span = span
			}
			sig_reported, void_require := check_proc_sig_attrs(state, nodes, wrapper, shape.name_span, proc_span, type_id, walker.scratch)
			if state.error != .None {
				return
			}
			_ = sig_reported
			if void_require {
				flags.require_results = false
			}
		}
		if !body_declare_foreign(walker, shape.name, shape.name_span, type_id, .Procedure) {
			return
		}
		body_record_foreign_flags(walker, shape.name, flags)
	case .Proc_Body:
		check_report(state, shape.foreign_body, "SEM025", "A foreign procedure cannot have a body")
	case .Var_Default:
		point := source.Span{shape.name_span.file, shape.name_span.start, shape.name_span.start}
		check_report(state, point, "SEM025", "A foreign variable declaration cannot have a default value")
	case .Proc_Bare:
		check_report_notes(state, shape.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got procedure type", "\tDid you forget to append '---' to the procedure?", "")
	case .Value_Literal:
		check_report(state, shape.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got basic literal")
	case .Value_Struct:
		check_report(state, shape.name_span, "SEM025", "Only procedures and variables are allowed to be in a foreign block, got struct type")
	}
}

// Resolves one foreign variable type in the walk scope: deferred
// dependencies retry the walk, reported ones conclude without
// declaring.
@(private="package")
body_foreign_type :: proc(walker: ^Body_Walker, shape: Check_Decl, origin: []syntax.Node) -> (semantic.Type_ID, bool, bool) {
	state := walker.state
	nodes, root, parsed := check_foreign_parse_type(state, shape.type_range, origin, shape.node, false)
	if !parsed {return 0, false, false}
	saved := state.active
	state.active = nodes
	resolved, _, reported := body_resolve_type(walker, state.active, root, shape.name)
	state.active = saved
	if state.error != .None {
		return 0, false, false
	}
	if resolved == 0 {
		if !reported {
			walker.deferred = true
		}
		return 0, false, reported
	}
	return resolved, true, false
}

// Resolves one foreign signature type in the walk scope: deferred
// dependencies retry the walk, reported ones conclude without
// declaring.
@(private="package")
body_foreign_proc_type :: proc(walker: ^Body_Walker, shape: Check_Decl, origin: []syntax.Node) -> (semantic.Type_ID, bool, bool) {
	state := walker.state
	nodes, root, parsed := check_foreign_parse_type(state, shape.type_range, origin, shape.node)
	if !parsed {return 0, false, false}
	before := state.msg_used
	made, made_ok := check_proc_type(state, shape.name, walker.scope, nodes, root, "\"c\"", walker.scratch)
	if state.error != .None {
		return 0, false, false
	}
	if !made_ok {
		if state.msg_used == before {
			walker.deferred = true
		}
		return 0, false, semantic.reported_zero_divisor(state.messages[before:state.msg_used])
	}
	return made, true, false
}
