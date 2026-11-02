package thor

import "core:mem"

import "../driver"

@(private="package", require_results)
check_text :: proc(name, text: string, allocator: mem.Allocator, package_suffix := "") -> driver.Source_Result {
	host_os, host_arch := host_build_words()
	return driver.compose_source(name, text, allocator, driver.Build_Config{host_os, host_arch}, package_suffix)
}

@(private="package")
check_free :: proc(result: ^driver.Source_Result) {
	driver.destroy_source_result(result)
}
