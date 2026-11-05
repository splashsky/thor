package p

f :: (proc "contextless" (x: (int)) -> (int) { return (x) })
g :: proc "contextless" (x: int) -> int { return (#force_inline (f)((x))) }
h :: proc "contextless" (x: int) -> int { return (#force_no_inline (f)((x))) }
j :: (#force_no_inline proc "contextless" (x: int) -> int { return x })
k :: proc "contextless" (x: int) -> int {
	p := (j)
	return (#force_inline (p)((x)))
}
