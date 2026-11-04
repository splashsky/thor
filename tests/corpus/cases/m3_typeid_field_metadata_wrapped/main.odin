package main
import "core:fmt"
R :: (struct { a:(int) })
main :: proc() {
	fmt.println(transmute(u64)(typeid_of((struct{using v:(R)}))))
	fmt.println(transmute(u64)(typeid_of((struct{x:(int) `hello`}))))
	fmt.println(transmute(u64)(typeid_of((struct{x:(int) "\tλ"}))))
}
