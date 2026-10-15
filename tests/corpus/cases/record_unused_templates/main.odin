package main

import "core:fmt"

Unchecked :: struct(T: typeid) {value: missing_symbol}
Unselected :: struct(N: int) where false {values: [N]int}
Unchecked_Union :: union(T: typeid) {T, missing_symbol}
Unchecked_Constraint :: struct(N: int) where {} {value: int}
unchecked_procedure :: proc($N: int) where {} {}

main :: proc() {fmt.println("ok")}
