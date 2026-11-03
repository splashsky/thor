package driver

import "core:mem"

@(private="package", require_results)
grow_buffer :: proc(buffer: ^[]$T, required: int, allocator: mem.Allocator) -> bool {
	if required <= len(buffer^) {return true}
	if required < 0 || required > max(int) / size_of(T) {return false}
	size := len(buffer^)
	if size == 0 {size = 1}
	for size < required {
		if size > max(int) / 2 {
			size = required
			break
		}
		size *= 2
	}
	if size > max(int) / size_of(T) {size = required}
	next, error := make([]T, size, allocator)
	if error != nil || len(next) != size {return false}
	copy(next, buffer^)
	if buffer^ != nil {delete(buffer^, allocator)}
	buffer^ = next
	return true
}
