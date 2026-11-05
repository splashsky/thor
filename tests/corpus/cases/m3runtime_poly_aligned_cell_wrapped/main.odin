package main

N :: (64)
Cell :: (struct($T: typeid) #align((N)) {
	data: [(N / size_of(T)) when (0 < size_of(T) && size_of(T) < N) else (1)](T),
})
#assert((size_of((Cell(u8)))) == 64)
#assert((align_of((Cell(u8)))) == 64)
#assert((size_of((Cell([128]u8)))) == 128)
#assert((align_of((Cell([128]u8)))) == 64)
main :: proc() {}
