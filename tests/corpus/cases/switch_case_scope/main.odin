package main

main :: proc() {
	switch 1 {
	case 1: value := 1; _ = value
	case 2: _ = value
	}
}
