package main

import "core:fmt"

unused :: proc(value: $T) -> T {return missing_symbol}
rejected :: proc(value: $T) -> T where false {return value}

main :: proc() {fmt.println("ok")}
