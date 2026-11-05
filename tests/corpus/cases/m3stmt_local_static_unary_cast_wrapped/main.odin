package p

f :: proc "contextless" (v: (int)) {
	@(static) x := (-(v))
	_ = (x)
}

g :: proc "contextless" (v: (int)) {
	@(thread_local) y := (cast((u32))(v))
	_ = (y)
}

h :: proc "contextless" (v: (int)) {
	@(static) z: (u32) = (auto_cast (v))
	_ = (z)
}
