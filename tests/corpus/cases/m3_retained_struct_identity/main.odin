package main

#assert(struct {a: int, b: ^int} == struct {a: int, b: ^int})
#assert(struct {a: int, b: ^int} != struct {b: ^int, a: int})
#assert(struct {a: int} != struct {b: int})

main :: proc() {}
