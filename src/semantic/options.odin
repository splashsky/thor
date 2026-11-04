package semantic

Vet_Flag :: enum {
	Unused_Variables,
	Unused_Imports,
	Unused_Procedures,
	Shadowing,
	Using_Statement,
	Using_Parameter,
	Style,
	Semicolon,
	Deprecated,
	Cast,
	Tabs,
	Explicit_Allocators,
	When_Shadowing,
}

Vet_Flags :: bit_set[Vet_Flag]

Integer_Division_By_Zero :: enum {
	Unspecified,
	Trap,
	Zero,
	Self,
	All_Bits,
}

Definition :: struct {
	name: string,
	value: string,
}

Check_Options :: struct {
	vet: Vet_Flags,
	vet_packages: []string,
	vet_packages_present: bool,
	strict_style: bool,
	warnings_as_errors: bool,
	no_entry_point: bool,
	no_rtti: bool,
	bedrock: bool,
	disable_non_constant_globals: bool,
	disable_init_fini: bool,
	definitions: []Definition,
	custom_attributes: []string,
	custom_attributes_present: bool,
	integer_division_by_zero: Integer_Division_By_Zero,
}
