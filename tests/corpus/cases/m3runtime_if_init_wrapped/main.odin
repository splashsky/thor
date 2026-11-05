package p
pair :: (proc "contextless" () -> (int, bool) {return (1), (true)})
f :: (proc "contextless" () -> int {
	if x, ok := (pair)(); (ok) {return (x)} else {return (0)}
})
g :: (proc "contextless" () {
	x := (0)
	if x = (1); (x) == (1) {} else {}
})
