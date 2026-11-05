package p

f :: proc "contextless" () {
	@(static) _, _ := (1), (2)
}
