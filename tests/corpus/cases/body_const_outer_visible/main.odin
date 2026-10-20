package main

main :: proc() {
	v :: 100
	{
		v := 1
		C :: v
		_ = C
	}
	_ = v
}
