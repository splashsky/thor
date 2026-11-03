package thor

import "../driver"
import "../platform"

// The command wires injected capabilities and renders driver results.
main :: proc() {
	console := platform.default_console()
	arguments, error := platform.current_process_arguments(context.allocator)
	if error != .None {
		write_error(console, "Cannot read command-line arguments.\n")
		console.exit(console.data, EXIT_FAILURE)
		return
	}
	code := run(arguments, console)
	platform.destroy_process_arguments(&arguments, context.allocator)
	console.exit(console.data, code)
}

@(private="package")
write_error :: proc(console: platform.Console, text: string) {
	console.write(console.data, .Stderr, transmute([]u8)text)
}

@(private="package", require_results)
report_argument_error :: proc(parsed: Arguments, argument_error: Argument_Error, console: platform.Console) -> int {
	if argument_error != .None {
		#partial switch argument_error {
		case .Thread_Missing:
			write_error(console, "Flag missing for 'thread-count'\n")
			return EXIT_FAILURE
		case .Thread_Integer:
			write_error(console, "thread-count expected an integer, got ")
			write_error(console, parsed.thread_value)
			write_error(console, "\n")
			return EXIT_FAILURE
		case .Thread_Duplicate:
			write_error(console, "Previous flag set: 'thread-count'\n")
			return EXIT_FAILURE
		case .Max_Error_Missing:
			write_error(console, "Flag missing for 'max-error-count'\n")
			return EXIT_FAILURE
		case .Max_Error_Integer:
			write_error(console, "max-error-count expected an integer, got ")
			write_error(console, parsed.max_error_value)
			write_error(console, "\n")
			return EXIT_FAILURE
		case .Max_Error_Duplicate:
			write_error(console, "Previous flag set: 'max-error-count'\n")
			return EXIT_FAILURE
		case .Max_Error_Nonpositive:
			write_error(console, "-max-error-count must be greater than 0")
			return EXIT_FAILURE
		case .Collection_Missing:
			write_error(console, "Flag missing for 'collection'\n")
			return EXIT_FAILURE
		case .Collection_Syntax:
			write_error(console, "Expected 'name=path', got '")
			write_error(console, parsed.collection_value)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Collection_Identifier:
			write_error(console, "Library collection name '")
			write_error(console, parsed.collection_value)
			write_error(console, "' must be a valid identifier\n")
			return EXIT_FAILURE
		case .Collection_Underscore:
			write_error(console, "Library collection name cannot be an underscore\n")
			return EXIT_FAILURE
		case .Warnings_Duplicate:
			write_error(console, "Previous flag set: 'warnings-as-errors'\n")
			return EXIT_FAILURE
		case .Warnings_Parameter:
			write_error(console, "Flag 'warnings-as-errors' was not expecting a parameter '")
			write_error(console, parsed.warning_parameter)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Flag_Missing:
			write_error(console, "Flag missing for '")
			write_error(console, parsed.flag_error_name)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Flag_Duplicate:
			write_error(console, "Previous flag set: '")
			write_error(console, parsed.flag_error_name)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Flag_Parameter:
			write_error(console, "Flag '")
			write_error(console, parsed.flag_error_name)
			write_error(console, "' was not expecting a parameter '")
			write_error(console, parsed.flag_error_value)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Define_Syntax:
			write_error(console, "Expected 'name=value', got '")
			write_error(console, parsed.flag_error_value)
			write_error(console, "'\n")
			return EXIT_FAILURE
		case .Define_Identifier:
			write_error(console, "Defined constant name '")
			write_error(console, parsed.flag_error_value)
			write_error(console, "' must be a valid identifier\n")
			return EXIT_FAILURE
		case .Define_Underscore:
			write_error(console, "Defined constant name cannot be an underscore\n")
			return EXIT_FAILURE
		case .Define_Duplicate:
			write_error(console, "Defined constant '")
			write_error(console, parsed.flag_error_value)
			write_error(console, "' already exists\n")
			return EXIT_FAILURE
		case .Attribute_Identifier:
			write_error(console, "-")
			write_error(console, parsed.flag_error_name)
			write_error(console, " '")
			write_error(console, parsed.flag_error_value)
			write_error(console, "' must be a valid identifier\n")
			return EXIT_FAILURE
		case .Division_Mode:
			write_error(console, "-integer-division-by-zero options are 'trap', 'zero', 'self', and 'all-bits'.\n")
			return EXIT_FAILURE
		case .Allocation:
			write_error(console, "Cannot allocate command-line options.\n")
			return EXIT_FAILURE
		case .Vet_Packages_Required:
			write_error(console, "-vet-unused-procedures must be used with -vet-packages\n")
			return EXIT_FAILURE
		case:
			write_error(console, USAGE)
		}
		return EXIT_USAGE
	}
	return EXIT_CLEAN
}

@(private="package")
report_remaining_argument_errors :: proc(args: []string, first: Arguments, first_error: Argument_Error, console: platform.Console) {
	if len(args) < 3 || first_error == .Vet_Packages_Required || first_error == .Allocation {return}
	accepted: [dynamic]string
	defer delete(accepted)
	for arg in args[:3 + first.flag_index] {
		if append(&accepted, arg) != 1 {write_error(console, "Cannot allocate command-line options.\n"); return}
	}
	current, error := first, first_error
	for index in first.flag_index..<len(args) - 3 {
		if index > first.flag_index {
			if append(&accepted, args[3 + index]) != 1 {write_error(console, "Cannot allocate command-line options.\n"); return}
			current, error = parse_arguments(accepted[:])
			if error == .None || error == .Vet_Packages_Required {
				destroy_arguments(&current)
				continue
			}
			_ = report_argument_error(current, error, console)
			if error == .Allocation || error == .Extra_Arguments {
				destroy_arguments(&current)
				return
			}
			pop(&accepted)
		}
		if error == .Division_Mode {
			if append(&accepted, "-integer-division-by-zero:trap") != 1 {write_error(console, "Cannot allocate command-line options.\n"); return}
		} else if error == .Attribute_Identifier && current.flag_error_name == "vet-packages" {
			if append(&accepted, "-vet-packages:main") != 1 {write_error(console, "Cannot allocate command-line options.\n"); return}
		}
		if index > first.flag_index {destroy_arguments(&current)}
	}
	last, last_error := parse_arguments(accepted[:])
	if last_error == .Vet_Packages_Required {_ = report_argument_error(last, last_error, console)}
	destroy_arguments(&last)
}

// Runs one command invocation to an exit code. The version
// command writes its line to standard output without touching
// the file system. Input flows through the injected
// platform file system and every finding flows to stderr;
// standard output carries nothing else.
@(private="package", require_results)
run :: proc(args: []string, console: platform.Console) -> int {
	parsed, argument_error := parse_arguments(args)
	defer destroy_arguments(&parsed)
	if argument_error != .None {
		code := report_argument_error(parsed, argument_error, console)
		if code == EXIT_FAILURE {report_remaining_argument_errors(args, parsed, argument_error, console)}
		return code
	}
	if parsed.command == "version" {
		console.write(console.data, .Stdout, transmute([]u8)string(VERSION_LINE))
		return EXIT_CLEAN
	}
	parsed.options.definitions = parsed.definitions[:]
	parsed.options.custom_attributes = parsed.custom_attributes[:]
	parsed.options.vet_packages = parsed.vet_packages[:]
	parsed.options.warnings_as_errors = parsed.warnings_as_errors
	if parsed.thread_warning {
		write_error(console, "thread-count expected a positive non-zero number, got ")
		write_error(console, parsed.thread_value)
		write_error(console, "\n")
	}
	system := platform.default_file_system()
	if !parsed.file_mode {
		probe: [1]platform.Directory_Entry
		names: [4096]u8
		_, directory_error := system.list_directory(parsed.path, probe[:], names[:])
		if directory_error == .None || directory_error == .Too_Many {
			return run_directory(parsed, system, platform.default_environment(), console)
		}
	}
	validation := driver.validate_collections(system, platform.default_environment(), LIBRARY_ROOT, parsed.flags, context.allocator)
	defer driver.destroy_package_result(&validation)
	if validation.tool_failure {
		write_error(console, validation.tool_message if validation.tool_message != "" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	host_os, host_arch := host_build_words()
	bundle, read_error := driver.compose_source_file(system, parsed.path, context.allocator, driver.Build_Config{host_os, host_arch}, error_limit = parsed.max_errors, environment = platform.default_environment(), build_root = LIBRARY_ROOT, flags = parsed.flags, warnings_as_errors = parsed.warnings_as_errors, options = parsed.options)
	defer driver.destroy_source_result(&bundle)
	if read_error != .None {
		message := "thor: out of memory reading input\n" if read_error == .Out_Of_Memory else "thor: cannot read input\n"
		write_error(console, message)
		return EXIT_FAILURE
	}
	if bundle.tool_failure != "" {
		write_error(console, "Requested checking options could not be evaluated.\n" if bundle.tool_failure == "check-options" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	output: []u8
	rendered := false
	if parsed.json_errors {
		output, rendered = encode_json_errors(&bundle, context.allocator)
	} else {
		output, rendered = render_findings(&bundle, context.allocator)
	}
	defer if output != nil {
		delete(output, context.allocator)
	}
	if !rendered {
		write_error(console, "thor: cannot render findings\n")
		return EXIT_FAILURE
	}
	if len(output) > 0 {
		console.write(console.data, .Stderr, output)
	}
	return exit_for(&bundle)
}

@(private="package", require_results)
run_directory :: proc(parsed: Arguments, fs: platform.File_System, environment: platform.Environment, console: platform.Console) -> int {
	host_os, host_arch := host_build_words()
	result := driver.compose_package(fs, environment, parsed.path, SOURCE_SUFFIX, LIBRARY_ROOT, driver.Build_Config{host_os, host_arch}, parsed.flags, context.allocator, parsed.max_errors, parsed.warnings_as_errors, parsed.options)
	defer driver.destroy_package_result(&result)
	if result.tool_failure {
		write_error(console, result.tool_message if result.tool_message != "" else "thor: check pipeline failed\n")
		return EXIT_FAILURE
	}
	output: []u8
	rendered := false
	if parsed.json_errors {
		output, rendered = render_json_output(result.findings, context.allocator)
	} else {
		output, rendered = render_text_output(result.findings, result.semantic_mode, context.allocator)
	}
	defer if output != nil {delete(output, context.allocator)}
	if !rendered {
		write_error(console, "thor: cannot render findings\n")
		return EXIT_FAILURE
	}
	if len(output) > 0 {console.write(console.data, .Stderr, output)}
	if result.has_errors || !result.complete {return EXIT_FAILURE}
	return EXIT_CLEAN
}
