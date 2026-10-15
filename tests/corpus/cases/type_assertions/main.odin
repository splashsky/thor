package main

import "core:fmt"

main :: proc() {
	payload: union {map[string]int, string} = make(map[string]int)
	values, ok := payload.(map[string]int)
	defer delete(values)
	values["answer"] = 42
	number := 9
	pointer_variant: union {^int, string} = &number
	pointer, matched := pointer_variant.(^int)
	fmt.println(values["answer"], ok, pointer^, matched)
}
