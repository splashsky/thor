package driver

import "../identity"
import "../target"
import "../semantic"

Check_Options :: semantic.Check_Options
Definition :: semantic.Definition
Integer_Division_By_Zero :: semantic.Integer_Division_By_Zero
Vet_Flag :: semantic.Vet_Flag
Vet_Flags :: semantic.Vet_Flags

Request :: struct {
	metadata: identity.Metadata,
	target: target.Description,
	inputs: []string,
	output: string,
	options: Check_Options,
}

@(private="package", require_results)
checker_options_requested :: proc(options: Check_Options) -> bool {
	return options.no_entry_point || options.no_rtti || options.bedrock || options.disable_non_constant_globals ||
	       options.disable_init_fini || options.strict_style || len(options.definitions) > 0 || options.custom_attributes_present ||
	       options.integer_division_by_zero != .Unspecified || options.vet != {} || options.vet_packages_present
}
