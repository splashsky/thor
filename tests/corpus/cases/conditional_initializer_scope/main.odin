package main

main :: proc() {
	if value := 1; value == 1 {_ = value} else {_ = value}
	_ = value
}
