package main
T :: distinct [2]int
A :: T{1,2}
main :: proc(){#unroll for x in A {_=x}}
