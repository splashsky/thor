package main

Point :: struct {x: i32, y: f64}

main :: proc() {
	points: #soa[]Point
	xs, ys := soa_unzip(points)
	#assert(type_of(xs) == []i32)
	#assert(type_of(ys) == []f64)
	coordinates: #soa[][2]u16
	a, b := soa_unzip(coordinates)
	#assert(type_of(a) == []u16)
	#assert(type_of(b) == []u16)
	_, _, _, _ = xs, ys, a, b
}
