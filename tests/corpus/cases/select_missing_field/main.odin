package main

s : struct{x: int}

a := s.z

main :: proc() {
	_ = a
}
