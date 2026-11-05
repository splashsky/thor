package main

gate :: (enabled)
when (true) {
	when (gate) { selected :: (true) }
}
#assert((selected))
