package main
A :: [2]^int{nil, nil}
B :: A[1]
main :: proc() { defer _ = B or_break MissingLabel }
