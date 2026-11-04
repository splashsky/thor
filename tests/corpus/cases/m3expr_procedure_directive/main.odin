package main

probe :: proc() {
	when #config(LOC_MODE, 0) == 1 {
		#assert(#procedure == "")
	} else {
		#assert(#procedure == "probe")
	}
}

main :: proc() {
	probe()
}
