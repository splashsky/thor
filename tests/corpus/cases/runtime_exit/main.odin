package main
import "core:fmt"
import "core:os"
main :: proc() {
	fmt.eprintln("requested exit")
	os.exit(7)
}
