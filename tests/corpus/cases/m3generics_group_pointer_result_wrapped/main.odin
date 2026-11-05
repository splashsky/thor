package main

f :: (proc(x: ($T)) -> (^T) {return nil})
g :: (proc(x: (int)) -> (^int) {return nil})
choose :: (proc{f, g})
s :: (proc(x: ($T)) -> ([]T) {return nil})
t :: (proc(x: (int)) -> ([]int) {return nil})
choose_slice :: (proc{s, t})
m :: (proc(x: ($T)) -> ([^]T) {return nil})
n :: (proc(x: (int)) -> ([^]int) {return nil})
choose_multi :: (proc{m, n})

main :: proc() {
	p: ^bool = (choose)((true))
	_ = p
	a: []bool = (choose_slice)((true))
	_ = a
	b: [^]bool = (choose_multi)((true))
	_ = b
	_ = (choose)()
	_ = (choose_slice)()
	_ = (choose_multi)()
}
