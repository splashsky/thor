package main

main :: proc() {
	n := 42
	v: any = n
	assert(v.data != nil)
	assert(v.id == typeid_of(int))
	p := &v
	assert(p.id == typeid_of(int))
}
