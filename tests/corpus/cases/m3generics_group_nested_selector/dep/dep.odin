package dep
one :: proc(x: int) {}
two :: proc(x: f32) {}
inner :: proc{one, two}
