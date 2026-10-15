package main
import "core:fmt"
main :: proc() {
	text := "aλ🙂"
	count := 0
	for _ in text { count += 1 }
	fmt.println(len(text), count)
}
