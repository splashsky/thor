package main
import "core:fmt"
main :: proc() {
	total := 0
	for i in 0..<10 {
		if i == 3 { continue }
		if i == 8 { break }
		total += i
	}
	switch total {
	case 25: fmt.println("matched")
	case: fmt.println("other")
	}
}
