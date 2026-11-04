package main

value :: (proc(x: map[$K]$V, k: K) -> V {return x[k]})

main :: proc() {
	items: map[string]int
	result: int = (value)((items), ("x"))
	_ = result
}
