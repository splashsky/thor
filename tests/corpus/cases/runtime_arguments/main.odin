package main
import "core:fmt"
import "core:os"
main :: proc() {
	fmt.println(len(os.args) - 1)
	for argument in os.args[1:] { fmt.println(argument) }
}
