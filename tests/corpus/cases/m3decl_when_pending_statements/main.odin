package main
when ODIN_OS == .Windows {
	#assert(true)
	chosen :: 1
	when (ODIN_OS) == (.Windows) {
		#assert(true)
		inner :: 2
	}
	#assert(true)
} else {
	#assert(false)
	inactive :: 3
}
main :: proc() { #assert(chosen + inner == 3) }
