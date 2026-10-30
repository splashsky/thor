package main
main :: proc() {
m := matrix[2, 2]f32{1, 2, 3, 4}
x := m[0, 1]
r: [2]f32 = m[1]
m[0, 0] = 9
p := &m[0, 1]
_, _, _, _ = x, r, m, p
}
