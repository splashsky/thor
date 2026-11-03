package p
x :: 3 when 1 == 1 else 1 / 0
y :: 1 / 0 when 1 != 1 else 3
z :: missing_name when 1 != 1 else 3
#assert(x == 3 && y == 3 && z == 3)
