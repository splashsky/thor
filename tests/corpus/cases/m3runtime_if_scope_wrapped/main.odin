package p
f :: (proc "contextless" () {
	if x := (1); (x) == (1) {}
	_ = (x)
})
