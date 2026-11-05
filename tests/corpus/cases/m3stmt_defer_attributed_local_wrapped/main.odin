package p

f :: proc "contextless" () {
	defer @(static) x := (1)
}
