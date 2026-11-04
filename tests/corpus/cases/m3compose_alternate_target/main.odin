package main

when ODIN_ARCH == .wasm32 {
	#assert(size_of(int) == 4)
	#assert(align_of(i128) == 8)
	#assert(size_of(any) == 16)
}

when ODIN_OS == .Linux {
	#assert(size_of(int) == 8)
	#assert(align_of(i128) == 16)
}

when ODIN_OS == .Freestanding {
	#assert(ODIN_NO_RTTI)
	#assert(ODIN_DEFAULT_TO_NIL_ALLOCATOR)
}

main :: proc() {}
