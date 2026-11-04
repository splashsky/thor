package p

prefix :: "system:"
@(priority_index = (2 + 3), extra_linker_flags = " -z ", require, ignore_duplicates, export)
foreign import lib {prefix + "not_a_library.a", ("system:another_missing.a")}
