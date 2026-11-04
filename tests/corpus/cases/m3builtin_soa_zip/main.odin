package main

Point :: struct {x: i32, y: f64}

main :: proc() {
	xs: []i32
	ys: []f64
	inferred := soa_zip(x = xs, y = ys)
	explicit: #soa[]Point = soa_zip(y = ys, x = xs)
	#assert(type_of(inferred) == #soa[]struct {x: i32, y: f64})
	_, _ = inferred, explicit
}
