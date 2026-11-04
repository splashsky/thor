package p
#assert((#load_hash(("data.dat"), ("adler32"))) == (26607758))
#assert((#load_hash(("data.dat"), ("crc32"))) == (544613597))
#assert((#load_hash(("data.dat"), ("fnv32"))) == (73168430))
#assert((#load_hash(("data.dat"), ("fnv32a"))) == (3271395912))
#assert((#load_hash(("data.dat"), ("fnv64"))) == (1881653065487350382))
#assert((#load_hash(("data.dat"), ("fnv64a"))) == (12445168210515727976))
