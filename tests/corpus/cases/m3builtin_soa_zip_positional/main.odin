package main

Point :: struct {x: i32, y: f64}

main :: proc() {
	xs: []i32
	ys: []f64
	inferred := soa_zip(xs, ys)
	explicit: #soa[]Point = soa_zip(xs, ys)
	#assert(type_of(inferred) == #soa[]struct {_0: i32, _1: f64})
	_, _ = inferred, explicit
}
