package main

when enabled {
	selected :: true
} else {
	selected :: false
}

when true {
	enabled :: true
}

#assert(selected)
main :: proc() {}
