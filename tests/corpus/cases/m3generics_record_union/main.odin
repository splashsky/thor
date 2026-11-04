package p

Choice :: union(T: typeid) {T, string}

#assert(size_of(Choice(i32)) >= size_of(string))
