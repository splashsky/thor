package p

S :: (struct {name: (string), data: ([]byte)})
f :: proc "contextless" () -> (([]rawptr), (int)) { return ({}), (0) }
g :: proc "contextless" () -> (S) { return ({(""), ({})}) }
h :: proc "contextless" () {
	a := ([]int{(1), (2)})
	b := ([]any{})
	_, _ = (a), (b)
}
