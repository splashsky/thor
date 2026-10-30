package main
A :: [2]^int{nil, nil}
B :: A[1]
main :: proc() { _ = B.(int); _ = B.(Missing) }
