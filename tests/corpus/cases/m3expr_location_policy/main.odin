package main

when #config(LOC_MODE, 0) == 1 {
	#assert(#file == "main.odin")
	#assert(#line == 5)
} else when #config(LOC_MODE, 0) == 2 {
	#assert(#file == "")
	#assert(#line == 0)
} else {
	#assert(#file != "")
	#assert(#line == 11)
}

main :: proc() {}

when #config(LOC_MODE, 0) == 1 || #config(LOC_MODE, 0) == 2 {
	#assert(#directory == "")
} else {
	#assert(#directory != "")
	#assert(#file == #directory + "main.odin")
}
