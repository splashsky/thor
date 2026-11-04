package p

Left :: struct(T: typeid) {peer: ^Right(T)}
Right :: struct(T: typeid) {peer: ^Left(T)}
x :: Left(int)
y :: (Right)((int))
