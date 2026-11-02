package main
import "core:os"
main :: proc() {
	os.write(os.stdout, []u8{})
	os.write_string(os.stdout, "ok\n")
}
