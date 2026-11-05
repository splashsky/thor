package p

f :: proc "contextless" (p: (^int)) {
	q: ([^](int)) = (p)
	_ = (q)
}
