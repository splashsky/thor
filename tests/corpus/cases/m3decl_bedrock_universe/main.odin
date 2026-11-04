package p

check :: proc() {
when ODIN_BEDROCK {
	#assert(!#defined(i128))
	#assert(!#defined(u128))
	#assert(!#defined(i128le))
	#assert(!#defined(u128be))
} else {
	#assert(#defined(i128))
	#assert(#defined(u128))
	#assert(#defined(i128le))
	#assert(#defined(u128be))
}
#assert(#defined(i64))
#assert(#defined(f64))
}
