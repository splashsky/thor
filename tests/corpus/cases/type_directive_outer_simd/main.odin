package main
S::struct{x:int}
T::#simd #soa [4]S
main::proc(){x:T;_=x}
