package main

values :: (([?]f64{(1.25), (2.5), (5.0)}))
nested :: (([?][(2)]i32{([2]i32{(1), (2)}), ([2]i32{(3), (4)})}))
#assert((size_of((type_of((values))))) == (24))
#assert((size_of((type_of((nested))))) == (16))
main :: proc() {}
