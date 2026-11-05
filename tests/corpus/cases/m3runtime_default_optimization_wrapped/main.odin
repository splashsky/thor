package main

when (ODIN_DEBUG) {
	#assert((ODIN_OPTIMIZATION_MODE) == (.None))
} else {
	#assert((ODIN_OPTIMIZATION_MODE) == (.Minimal))
}

main :: proc() {}
