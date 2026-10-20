package main

bar_int :: proc(a: int, x: ^int) {}
bar_str :: proc(a: string, x: ^string) {}
Bar :: proc{bar_int, bar_str}

main :: proc() {
	i := 1
	j := 2
	Bar(i, j)
}
