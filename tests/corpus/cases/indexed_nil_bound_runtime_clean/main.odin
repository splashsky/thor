package main
A :: [2]^int{nil, nil}
B :: A[1]
main :: proc() {
	_ = B == nil
	_ = B + 1
}
