package main

Number :: (struct { value: (f32) })

scale :: (proc(factor: (f32)) -> (f32) {
	n: (Number)
	(n.value) = (factor)
	(n.value) *= (factor)
	(n.value) /= (0.0)
	return (n.value)
})

main :: proc() {}
