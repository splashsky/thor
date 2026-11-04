#+private file
package main
E :: (enum {A})
@(private="package") identity :: proc() -> u64 {return transmute(u64)(typeid_of((E)))}
