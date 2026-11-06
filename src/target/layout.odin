package target

@(require_results)
windows_amd64 :: proc "contextless" () -> Description {
	return Description{
		architecture = "amd64",
		operating_system = "windows",
		abi = "msvc",
		object_format = "coff",
		pointer_bits = 64,
		byte_order = .Little,
		layout = {
			word_size = 8,
			pointer_size = 8,
			int_size = 8,
			max_align = 16,
			max_simd_align = 512,
			basic = {
				boolean = {1, 1},
				integer_8 = {1, 1},
				integer_16 = {2, 2},
				integer_32 = {4, 4},
				integer_64 = {8, 8},
				integer_128 = {16, 16},
				machine_int = {8, 8},
				pointer = {8, 8},
				float_16 = {2, 2},
				float_32 = {4, 4},
				float_64 = {8, 8},
				complex_32 = {4, 2},
				complex_64 = {8, 4},
				complex_128 = {16, 8},
				quaternion_64 = {8, 2},
				quaternion_128 = {16, 4},
				quaternion_256 = {32, 8},
				string = {16, 8},
				any = {16, 8},
				type_id = {8, 8},
			},
		},
	}
}

@(require_results)
linux_arm64 :: proc "contextless" () -> Description {
	description := windows_amd64()
	description.architecture = "arm64"
	description.operating_system = "linux"
	description.abi = "aapcs64"
	description.object_format = "elf"
	description.layout.max_simd_align = 16
	return description
}

@(require_results)
js_wasm32 :: proc "contextless" () -> Description {
	description := windows_amd64()
	description.architecture = "wasm32"
	description.operating_system = "js"
	description.abi = "wasm"
	description.object_format = "wasm"
	description.pointer_bits = 32
	description.layout.word_size = 4
	description.layout.pointer_size = 4
	description.layout.int_size = 4
	description.layout.max_align = 8
	description.layout.basic.integer_128 = {16, 8}
	description.layout.basic.machine_int = {4, 4}
	description.layout.basic.pointer = {4, 4}
	description.layout.basic.string = {8, 4}
	return description
}

@(require_results)
freestanding_amd64_win64 :: proc "contextless" () -> Description {
	description := windows_amd64()
	description.operating_system = "freestanding"
	return description
}

@(require_results)
valid_description :: proc "contextless" (description: Description) -> bool {
	overrides := description.feature_overrides
	defaults := description.feature_defaults
	base := description
	base.feature_overrides = ""
	base.feature_defaults_known, base.feature_defaults = false, ""
	names, _, known := feature_profile(base)
	if !description.feature_defaults_known && defaults != "" {return false}
	if description.feature_defaults_known && !feature_defaults_valid(defaults, names) {return false}
	return known && feature_overrides_valid(overrides, names)
}

@(require_results)
basic_layout :: proc "contextless" (description: Description, kind: Basic_Kind) -> Extent {
	basic := description.layout.basic
	#partial switch kind {
	case .Bool, .B8:
		return basic.boolean
	case .I8, .U8, .Byte:
		return basic.integer_8
	case .B16, .I16, .U16, .I16le, .U16le, .I16be, .U16be:
		return basic.integer_16
	case .B32, .I32, .U32, .Rune, .I32le, .U32le, .I32be, .U32be:
		return basic.integer_32
	case .B64, .I64, .U64, .I64le, .U64le, .I64be, .U64be:
		return basic.integer_64
	case .I128, .U128, .I128le, .U128le, .I128be, .U128be:
		return basic.integer_128
	case .Int, .Uint:
		return basic.machine_int
	case .Uintptr, .Rawptr, .CString, .CString16:
		return basic.pointer
	case .F16, .F16le, .F16be:
		return basic.float_16
	case .F32, .F32le, .F32be:
		return basic.float_32
	case .F64, .F64le, .F64be:
		return basic.float_64
	case .Complex32:
		return basic.complex_32
	case .Complex64:
		return basic.complex_64
	case .Complex128:
		return basic.complex_128
	case .Quaternion64:
		return basic.quaternion_64
	case .Quaternion128:
		return basic.quaternion_128
	case .Quaternion256:
		return basic.quaternion_256
	case .String, .String16:
		return basic.string
	case .Any:
		return basic.any
	case .Typeid:
		return basic.type_id
	}
	return {}
}
