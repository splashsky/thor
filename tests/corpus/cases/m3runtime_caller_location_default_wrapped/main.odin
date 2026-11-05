package main

import "base:runtime"

use :: proc(loc: (runtime.Source_Code_Location) = (#caller_location)) {
	_ = (loc)
}

main :: proc() {
	(use)()
}
