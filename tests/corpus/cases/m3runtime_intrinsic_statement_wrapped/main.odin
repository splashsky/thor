package p
import i "base:intrinsics"
f :: (proc "contextless" (a, b: (rawptr), n: (int)) {
	(i.mem_copy)((a), (b), (n))
	(i.mem_zero)((a), (n))
	(i.mem_zero_volatile)((a), (n))
})
g :: (proc "contextless" () -> (int) {(i.trap)()})
