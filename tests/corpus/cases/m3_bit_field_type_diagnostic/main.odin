package main

main :: proc() {
	item: bit_field u16 {a: u8 | 3, _: u8 | 2, b: bool | 1}
	item^
}
