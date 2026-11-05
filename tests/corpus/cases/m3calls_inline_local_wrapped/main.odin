package p

f :: proc "contextless" () {
	g :: (#force_inline (proc "contextless" () {}))
	h := (#force_no_inline (proc "contextless" () {}))
	_, _ = (g), (h)
}
