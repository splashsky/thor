package main

f :: proc "contextless" (dst, src: ([]u8), n: int, text: (string)) {
	_ = (copy)(((dst)[(n):]), ((src)[:(n)]))
	_ = (copy)(((dst)[(n):]), ((text)[:(n)]))
}

main :: proc() {}
