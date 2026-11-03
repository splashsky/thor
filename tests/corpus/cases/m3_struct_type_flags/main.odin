package main

#assert(size_of(struct #simple {x: f32, y: [2]u32}) == 12)
#assert(size_of(struct #all_or_none #simple {x: u32}) == 4)

check_identity :: proc(a: struct #simple {x: int}) {
	b: struct {x: int} = a
	_ = b
}

main :: proc() {}
