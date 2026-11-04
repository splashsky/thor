package main

a :: (proc(x: f32) -> f32 {return 2})
b :: (proc(x: i32) -> i32 {return 1})
g :: (proc{a, b})
main :: proc() {
	result: i32 = (g)((1))
	_ = result
}
