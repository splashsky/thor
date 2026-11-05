package main

when (true) {
	enabled :: (true)
	when (enabled) {
		selected :: (true)
	}
}

#assert((selected))
main :: proc() {}
