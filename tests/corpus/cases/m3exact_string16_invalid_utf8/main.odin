package m3exact_string16_invalid_utf8

#assert(len(string16("a\xffb")) == 0)
#assert(len(string16("a\xc0\x80b")) == 0)
#assert(len(string16("a\xed\xa0\x80b")) == 0)
#assert(len(string16("a\xe2\x82")) == 0)
#assert(string16("\xef\xbf\xbd")[0] == 0xfffd)
#assert(string16("\uD800")[0] == 0xfffd)
