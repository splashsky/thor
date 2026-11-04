package main

constant :: cast(i8)cast(i8)127
boolean :: cast(bool)cast(bool)true
floating :: cast(f32)cast(f32)1

same :: proc(x: i8) -> i8 {
	return cast(i8)x
}

main :: proc() {
	value: i8 = 8
	same_value: i8 = auto_cast value
	_ = same_value
	_ = same(value)
}
