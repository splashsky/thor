package p

S :: (struct {value: int})
x: (int)
a: ([2]int)
s: (S)

f :: proc "contextless" () {
	(x) = (1)
	(x) += (2)
	((a)[(0)]) = (x)
	((s).value) = ((a)[(0)])
}
