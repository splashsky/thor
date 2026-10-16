package main
import "core:fmt"
main::proc(){a:=[2]int{3,7};i:=1;total:=0;#no_bounds_check {#bounds_check total+=a[i]};#type_assert outer: for j in 0..<3 {total+=j;break outer};fmt.println(total)}
