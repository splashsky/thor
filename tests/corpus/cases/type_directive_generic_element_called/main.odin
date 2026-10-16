package main
f::proc(x:$T){A::#simd [4]T;_=size_of(A)}
main::proc(){f("x")}
