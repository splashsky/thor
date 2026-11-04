package p

main :: proc() {
	condition :: 1 == 1
	#reverse for value, index in "abc" {
		_, _ = value, index
	}
	when condition {
		#unroll for i in 0..<2 {_ = i}
	}
}
