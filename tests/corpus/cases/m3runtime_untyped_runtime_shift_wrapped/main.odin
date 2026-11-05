package main

shift :: (proc "contextless" (amount: (uint)) -> (u8) {
	return ((1) << (amount))
})
choose :: (proc "contextless" (flag: (bool), amount: (uint)) -> (int) {
	return ((0) if (flag) else ((1) << (amount)))
})
main :: proc() {assert(((shift)((3)) == (8)) && ((choose)((false), (4)) == (16)))}
