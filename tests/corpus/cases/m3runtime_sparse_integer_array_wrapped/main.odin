package main

main :: proc() {
	values := ([4](u64){(1) = (7), (3) = (9)})
	assert((values[0] == (0)) && (values[1] == (7)) && (values[2] == (0)) && (values[3] == (9)))
}
