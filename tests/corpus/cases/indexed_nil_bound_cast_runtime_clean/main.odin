package main
A :: [2]^int{nil, nil}
B :: A[1]
main :: proc() { _ = cast(int)B; _ = transmute(int)B }
