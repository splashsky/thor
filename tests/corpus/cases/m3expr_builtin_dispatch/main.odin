package p

import "base:intrinsics"

main :: proc() {
	buffer: [3]u8
	intrinsics.mem_zero(&buffer, size_of(buffer))
	_ = len(buffer)
}
