package main

narrow :: proc(x: f32) -> f16 {
	return (f16((x)))
}

widen :: proc(x: f16) -> f32 {
	return (cast(f32)(x))
}

convert :: proc(x: f64) -> f32 {
	return (f32((x)))
}

main :: proc() {}
