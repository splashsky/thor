package main
import "core:fmt"
main :: proc() {
	value := 0b1010 + 0o12 + 0d10 + 0zA + 0xA
	bits: f32 = 0h3f800000
	fmt.println(value, bits == 1.0, .5 + 1.e1 == 10.5)
}
