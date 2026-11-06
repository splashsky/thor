package driver

import "../target"
import "../semantic"
import "core:testing"

@(test)
target_feature_reference_rules :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, valid: bool, invalid: string, enabled: bool}{
		{"", true, "", true},
		{",,", true, "", true},
		{"sse2", true, "", true},
		{"+sse2", true, "", true},
		{"-sse2", true, "", false},
		{"avx512f", true, "", false},
		{"-avx512f", true, "", true},
		{"neon", true, "", false},
		{",+sse2,, -avx512f", false, " -avx512f", false},
		{",,+sse2,,-avx512f,", true, "", true},
		{"avx512f,sse2", true, "", false},
		{"avx512f,bogus,other", false, "bogus", false},
		{"sse2,-bogus", false, "-bogus", true},
		{"+", false, "+", false},
		{"-", false, "-", false},
		{"++sse2", false, "++sse2", false},
		{"-+sse2", false, "-+sse2", true},
		{"SSE2", false, "SSE2", false},
		{"sse2\x00extra", false, "sse2\x00extra", false},
	}
	description := target.windows_amd64()
	for item in cases {
		ok, invalid := target.target_feature_valid_globally(item.text)
		testing.expect_value(t, ok, item.valid)
		testing.expect_value(t, invalid, item.invalid)
		testing.expect_value(t, target.target_feature_enabled(description, item.text), item.enabled)
	}
	description.architecture = "other"
	testing.expect(t, !target.target_feature_enabled(description, ""))
	testing.expect(t, !target.target_feature_enabled(description, "sse2"))
}

// Reference: m3compose_target_feature_overrides.
@(test)
target_feature_selected_overrides :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	description.feature_overrides = "-sse2,+avx,-avx,+avx"
	testing.expect(t, target.valid_description(description))
	testing.expect(t, target.target_feature_enabled(description, "-sse2,avx"))
	testing.expect(t, !target.target_feature_enabled(description, "sse2"))
	testing.expect(t, !target.target_feature_enabled(description, "-avx"))
	description.feature_overrides = "+avx,-avx,+sse2"
	testing.expect(t, target.target_feature_enabled(description, "-avx,sse2"))
	for invalid in ([?]string{"neon", "+", "sse2,unknown", "SSE2"}) {
		description.feature_overrides = invalid
		testing.expect(t, !target.valid_description(description))
	}
}

// Reference: m3call_target_feature and m3call_target_feature_invalid.
@(test)
target_feature_call_details :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	valid, invalid := target.target_feature_valid_for_target(description, "sse2,neon,avx2")
	testing.expect(t, !valid && invalid == "neon")
	description.feature_overrides = "+avx2,-sse2"
	enabled, missing := target.target_feature_enabled_detail(description, "avx2,sse2")
	testing.expect(t, !enabled && missing == "sse2")
	enabled, missing = target.target_feature_enabled_detail(description, "avx2,-sse2")
	testing.expect(t, enabled && missing == "")
	contains, absent := target.target_feature_contains_all("avx2,bmi", "avx2,+bmi")
	testing.expect(t, !contains && absent == "+bmi")
}

// Reference: m3target_microarch_features and its wrapped form.
@(test)
target_feature_injected_microarchitecture :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	testing.expect(t, !target.target_feature_enabled(description, "avx2"))
	description.feature_defaults_known, description.feature_defaults = true, "sse2,avx2"
	testing.expect(t, target.valid_description(description))
	testing.expect(t, target.target_feature_enabled(description, "avx2"))
	description.feature_overrides = "-avx2"
	testing.expect(t, target.target_feature_enabled(description, "-avx2"))
	description.feature_defaults = "+avx2"
	testing.expect(t, !target.valid_description(description))
	description.feature_defaults_known, description.feature_defaults = false, "avx2"
	testing.expect(t, !target.valid_description(description))
}

@(test)
alternate_target_reference_layouts_and_features :: proc(t: ^testing.T) {
	linux := target.linux_arm64()
	testing.expect(t, target.valid_description(linux))
	testing.expect_value(t, linux.layout.max_simd_align, 16)
	testing.expect_value(t, target.basic_layout(linux, .I128), target.Extent{16, 16})
	testing.expect(t, target.target_feature_enabled(linux, "neon"))
	linux.feature_overrides = "-neon"
	testing.expect(t, target.valid_description(linux))
	testing.expect(t, target.target_feature_enabled(linux, "-neon"))
	linux.feature_overrides = "+sse2"
	testing.expect(t, !target.valid_description(linux))

	wasm := target.js_wasm32()
	testing.expect(t, target.valid_description(wasm))
	testing.expect_value(t, target.basic_layout(wasm, .I128), target.Extent{16, 8})
	testing.expect_value(t, target.basic_layout(wasm, .Int), target.Extent{4, 4})
	testing.expect_value(t, target.basic_layout(wasm, .String), target.Extent{8, 4})
	testing.expect_value(t, target.basic_layout(wasm, .Any), target.Extent{16, 8})
	testing.expect(t, target.target_feature_enabled(wasm, "bulk-memory"))

	bedrock := target.freestanding_amd64_win64()
	testing.expect(t, target.valid_description(bedrock))
	testing.expect_value(t, bedrock.operating_system, "freestanding")
	testing.expect(t, target.target_feature_enabled(bedrock, "sse2"))
}

@(test)
configured_target_basic_layouts :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	testing.expect(t, target.valid_description(description))
	testing.expect_value(t, description.layout.word_size, 8)
	testing.expect_value(t, description.layout.pointer_size, 8)
	testing.expect_value(t, description.layout.int_size, 8)
	testing.expect_value(t, description.layout.max_align, 16)
	testing.expect_value(t, description.layout.max_simd_align, 512)
	groups := [?]struct {kinds: []target.Basic_Kind, extent: target.Extent}{
		{[]target.Basic_Kind{.Bool, .B8, .I8, .U8, .Byte}, {1, 1}},
		{[]target.Basic_Kind{.B16, .I16, .U16, .I16le, .U16le, .I16be, .U16be, .F16, .F16le, .F16be}, {2, 2}},
		{[]target.Basic_Kind{.B32, .I32, .U32, .Rune, .I32le, .U32le, .I32be, .U32be, .F32, .F32le, .F32be}, {4, 4}},
		{[]target.Basic_Kind{.B64, .I64, .U64, .I64le, .U64le, .I64be, .U64be, .Int, .Uint, .Uintptr, .Rawptr, .CString, .CString16, .Typeid, .F64, .F64le, .F64be}, {8, 8}},
		{[]target.Basic_Kind{.I128, .U128, .I128le, .U128le, .I128be, .U128be}, {16, 16}},
		{[]target.Basic_Kind{.String, .String16, .Any}, {16, 8}},
		{[]target.Basic_Kind{.Complex32}, {4, 2}},
		{[]target.Basic_Kind{.Complex64}, {8, 4}},
		{[]target.Basic_Kind{.Complex128}, {16, 8}},
		{[]target.Basic_Kind{.Quaternion64}, {8, 2}},
		{[]target.Basic_Kind{.Quaternion128}, {16, 4}},
		{[]target.Basic_Kind{.Quaternion256}, {32, 8}},
	}
	for group in groups {
		for kind in group.kinds {
			testing.expect_value(t, target.basic_layout(description, kind), group.extent)
		}
	}
	testing.expect_value(t, target.basic_layout(description, .Invalid), target.Extent{})
}

@(test)
basic_layout_reads_the_supplied_data :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	description.layout.basic.integer_128 = {16, 8}
	description.layout.basic.float_16 = {2, 1}
	description.layout.basic.pointer = {4, 4}
	testing.expect(t, !target.valid_description(description))
	testing.expect_value(t, target.basic_layout(description, .U128be), target.Extent{16, 8})
	testing.expect_value(t, target.basic_layout(description, .F16le), target.Extent{2, 1})
	testing.expect_value(t, target.basic_layout(description, .CString16), target.Extent{4, 4})
}

@(test)
driver_consumes_validated_target_layout :: proc(t: ^testing.T) {
	description, valid := check_description_for_config(Build_Config{"windows", "amd64"})
	if !testing.expect(t, valid) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	wide, wide_error := semantic.artifact_integer(artifact, true, 128)
	if !testing.expect_value(t, wide_error, semantic.Error.None) {return}
	size, alignment, layout_error := semantic.type_extent(artifact, wide, description)
	testing.expect_value(t, layout_error, semantic.Error.None)
	extent := target.basic_layout(description, .I128)
	testing.expect_value(t, size, u64(extent.size))
	testing.expect_value(t, alignment, u64(extent.align))
}

@(test)
check_unit_rejects_incomplete_layout :: proc(t: ^testing.T) {
	description := target.windows_amd64()
	description.layout.basic.any.size = 0
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {}\n", description)
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.Bad_Input)
}

@(test)
unknown_target_words_fail_before_source_access :: proc(t: ^testing.T) {
	configs := [?]Build_Config{{}, {"windows", ""}, {"windows", "i386"}, {"linux", "amd64"}}
	for config in configs {
		_, valid := check_description_for_config(config)
		testing.expect(t, !valid)
		file, read_error := compose_source_file({}, "input", context.allocator, config)
		testing.expect_value(t, read_error, Source_Read_Error.None)
		testing.expect_value(t, file.tool_failure, "target")
		destroy_source_result(&file)
		source_result := compose_source("input", "package main\n", context.allocator, config)
		testing.expect_value(t, source_result.tool_failure, "target")
		testing.expect(t, !source_result.complete)
		destroy_source_result(&source_result)
		package_result := compose_package({}, {}, "input", ".odin", "", config, nil, context.allocator)
		testing.expect(t, package_result.tool_failure && !package_result.complete)
		testing.expect_value(t, len(package_result.findings), 0)
		destroy_package_result(&package_result)
	}
}
