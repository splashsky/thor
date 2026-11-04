package driver

import "../identity"
import "../target"
import "../diagnostic"
import "core:testing"

@(private="package", require_results)
valid_test_request :: proc(inputs: []string) -> Request {
	return Request{
		metadata = identity.Metadata{"Odin", "odin", "", ".odin", ""},
		target = target.windows_amd64(),
		inputs = inputs,
		output = "",
	}
}

@(test)
valid_request_with_empty_version_passes :: proc(t: ^testing.T) {
	backing := [?]string{"pkg"}
	messages: [8]diagnostic.Message
	validation := validate_request(valid_test_request(backing[:]), messages[:])
	testing.expect_value(t, validation.failure, Request_Failure.None)
	testing.expect_value(t, validation.diagnostics, 0)
	testing.expect(t, !validation.capacity_exceeded)
}

@(test)
missing_identity_fields_are_configuration_failures :: proc(t: ^testing.T) {
	Example :: struct {mutate: proc(request: ^Request), code: string}
	examples := [?]Example{
		{proc(request: ^Request) {request.metadata.language_name = ""}, "REQ001"},
		{proc(request: ^Request) {request.metadata.compiler_name = ""}, "REQ001"},
		{proc(request: ^Request) {request.metadata.source_suffix = ""}, "REQ001"},
		{proc(request: ^Request) {request.metadata.source_suffix = "odin"}, "REQ001"},
		{proc(request: ^Request) {request.metadata.source_suffix = ".o din"}, "REQ001"},
	}
	for example in examples {
		backing := [?]string{"pkg"}
		request := valid_test_request(backing[:])
		example.mutate(&request)
		messages: [8]diagnostic.Message
		validation := validate_request(request, messages[:])
		testing.expect_value(t, validation.failure, Request_Failure.Configuration)
		testing.expect(t, validation.diagnostics > 0)
		testing.expect_value(t, messages[0].code, example.code)
	}
}

@(test)
incomplete_targets_are_configuration_failures :: proc(t: ^testing.T) {
	Example :: struct {mutate: proc(request: ^Request)}
	examples := [?]Example{
		{proc(request: ^Request) {request.target.architecture = ""}},
		{proc(request: ^Request) {request.target.operating_system = ""}},
		{proc(request: ^Request) {request.target.abi = ""}},
		{proc(request: ^Request) {request.target.object_format = ""}},
		{proc(request: ^Request) {request.target.pointer_bits = 0}},
		{proc(request: ^Request) {request.target.pointer_bits = 7}},
		{proc(request: ^Request) {request.target.operating_system = "linux"}},
		{proc(request: ^Request) {request.target = target.linux_arm64()}},
		{proc(request: ^Request) {request.target = target.js_wasm32()}},
		{proc(request: ^Request) {request.target = target.freestanding_amd64_win64()}},
		{proc(request: ^Request) {request.target.byte_order = .Big}},
		{proc(request: ^Request) {request.target.layout.word_size = 0}},
		{proc(request: ^Request) {request.target.layout.pointer_size = 4}},
		{proc(request: ^Request) {request.target.layout.int_size = 0}},
		{proc(request: ^Request) {request.target.layout.max_align = 8}},
		{proc(request: ^Request) {request.target.layout.max_simd_align = 64}},
		{proc(request: ^Request) {request.target.layout.basic.integer_128.align = 8}},
		{proc(request: ^Request) {request.target.layout.basic.float_16.size = 0}},
		{proc(request: ^Request) {request.target.layout.basic.any.align = 0}},
	}
	for example in examples {
		backing := [?]string{"pkg"}
		request := valid_test_request(backing[:])
		example.mutate(&request)
		messages: [8]diagnostic.Message
		validation := validate_request(request, messages[:])
		testing.expect_value(t, validation.failure, Request_Failure.Configuration)
		testing.expect_value(t, messages[0].code, "REQ002")
	}
}

@(test)
unusable_inputs_are_source_failures :: proc(t: ^testing.T) {
	messages: [8]diagnostic.Message
	request := valid_test_request(nil)
	empty := validate_request(request, messages[:])
	testing.expect_value(t, empty.failure, Request_Failure.Source)
	testing.expect_value(t, messages[0].code, "REQ003")
	pair := [?]string{"pkg", "pkg"}
	request = valid_test_request(pair[:])
	duplicate := validate_request(request, messages[:])
	testing.expect_value(t, duplicate.failure, Request_Failure.Source)
	blank_backing := [?]string{""}
	request = valid_test_request(blank_backing[:])
	blank := validate_request(request, messages[:])
	testing.expect_value(t, blank.failure, Request_Failure.Source)
}

@(test)
configuration_takes_precedence_over_source :: proc(t: ^testing.T) {
	messages: [8]diagnostic.Message
	request := valid_test_request(nil)
	request.target.architecture = ""
	validation := validate_request(request, messages[:])
	testing.expect_value(t, validation.failure, Request_Failure.Configuration)
	testing.expect_value(t, validation.diagnostics, 2)
}

@(test)
exhausted_message_buffer_fails_closed :: proc(t: ^testing.T) {
	backing := [?]string{"pkg"}
	messages: [0]diagnostic.Message
	request := valid_test_request(backing[:])
	request.target.architecture = ""
	validation := validate_request(request, messages[:])
	testing.expect(t, validation.capacity_exceeded)
	testing.expect_value(t, validation.diagnostics, 0)
}
