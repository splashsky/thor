package main
import "core:fmt"
main::proc(){foreign {when false {if true {return}} else {f::proc() ---}};fmt.println(13)}
