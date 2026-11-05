package main

as_float :: (proc($N: (f32)) {})
as_string :: (proc($N: (string)) {})

main :: proc() {
	(as_float)((true))
	(as_float)(N = (true))
	(as_float)(("hi"))
	(as_string)((false))
	(as_string)((0))
	(as_string)((0.0))
	(as_string)((1))
}
