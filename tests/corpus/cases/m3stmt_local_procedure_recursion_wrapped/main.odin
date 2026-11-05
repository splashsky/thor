package p

f :: proc "contextless" () {
	g :: (proc "contextless" () {(g)()})
	_ = (g)
}

h :: proc "contextless" () {
	a :: (proc "contextless" () {(b)()})
	b :: (proc "contextless" () {(a)()})
	_, _ = (a), (b)
}
