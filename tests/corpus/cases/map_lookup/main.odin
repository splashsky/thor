package main
import "core:fmt"
main :: proc() {
	values := make(map[string]int)
	defer delete(values)
	values["answer"] = 42
	a, found := values["answer"]
	b, absent := values["missing"]
	fmt.println(a, found, b, absent)
}
