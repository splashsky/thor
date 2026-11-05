package p

f :: proc "contextless" () {
	get :: (proc "contextless" () -> (int) {return (x)})
	@(static) x := (1)
	_ = (get)()
}
