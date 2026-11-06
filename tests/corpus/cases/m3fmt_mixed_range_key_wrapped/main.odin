package main
values :: (([6]u8{(0)..<('\x02') = (1), ('\x02')..=(5) = (2)}))
#assert(((values[(0)] == (1)) && (values[(5)] == (2))))
main :: proc() {}
