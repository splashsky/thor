package main
import intrinsics "base:intrinsics"
Wide :: distinct cstring16
main :: proc() {
	a: Wide = intrinsics.constant_utf16_cstring("A😀\x00B")
	b := intrinsics.constant_utf16_cstring("A😀\x00B")
	#assert(type_of(b) == [^]u16)
	_, _ = a, b
}
