package main

import "core:fmt"

first :: proc(values: $S/[]$E) -> E {return values[0]}
sum :: proc(values: [$N]$T) -> T {
	total: T
	for i in 0..<N {total += values[i]}
	return total
}
load :: proc(value: ^$T) -> T {return value^}

main :: proc() {
	values := [3]int{3, 4, 5}
	fmt.println(first(values[:]), sum(values), load(&values[1]))
}
