package p

one_slice :: (proc "contextless" (x: ($T/[]$E)) -> int { return (1) })
one_pointer :: (proc "contextless" (x: ^($T)) -> int { return (2) })
signed :: (proc "contextless" (p: (rawptr), n: (int)) -> int { return (3) })
unsigned :: (proc "contextless" (p: (rawptr), n: (uint)) -> int { return (4) })
g :: (proc{one_slice, one_pointer, signed, unsigned})
R :: distinct rawptr
f :: proc "contextless" (p: (rawptr), n: (int), u: (uint)) -> (int, int, int) {
	return (g)((p), (n)), (g)((p), (u)), (g)((p), (1))
}
h :: proc "contextless" (p: (R), n: (uint)) -> int { return (g)((p), (n)) }
