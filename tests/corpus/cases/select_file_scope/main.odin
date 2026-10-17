package main

s : struct{x, y: int}

a := s.x

b := s.y

main :: proc() {
	_, _ = a, b
}
