package main
import "core:fmt"
main :: proc() {
	text := "\uD800"
	character := '\uD800'
	fmt.println(len(text), int(character), text == "\uFFFD")
}
