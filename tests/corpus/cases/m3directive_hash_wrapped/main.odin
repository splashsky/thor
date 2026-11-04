package p
#assert((#hash(("A\x00B\n"), ("adler32"))) == (26607758))
#assert((#hash(("A\x00B\n"), ("crc32"))) == (544613597))
#assert((#hash(("A\x00B\n"), ("fnv32"))) == (73168430))
#assert((#hash(("A\x00B\n"), ("fnv32a"))) == (3271395912))
#assert((#hash(("A\x00B\n"), ("fnv64"))) == (1881653065487350382))
#assert((#hash(("A\x00B\n"), ("fnv64a"))) == (12445168210515727976))
#assert((#hash((""), ("crc32"))) == (0))
#assert((#hash(("é\xff"), ("fnv64a"))) == (6911934833241139610))
