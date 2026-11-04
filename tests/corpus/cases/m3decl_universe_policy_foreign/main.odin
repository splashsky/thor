package p

when ODIN_FOREIGN_ERROR_PROCEDURES { Selected :: true } else { Selected :: false }
when (ODIN_FOREIGN_ERROR_PROCEDURES) { Wrapped :: true } else { Wrapped :: false }
#assert(Selected && Wrapped)
