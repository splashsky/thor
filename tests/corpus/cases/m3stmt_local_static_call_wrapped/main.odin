package p

get :: (proc "contextless" () -> (int) {return (1)})
f :: proc "contextless" () {
	@(static) x := ((get)())
	_ = (x)
}
g :: proc "contextless" () {
	@(thread_local) y := ((get)())
	_ = (y)
}
