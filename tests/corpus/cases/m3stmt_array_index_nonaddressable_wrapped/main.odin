package p

f :: proc "contextless" () -> [2]int {return {1, 2}}
g :: proc "contextless" () {
	(((f)())[(0)]) = (3)
}
