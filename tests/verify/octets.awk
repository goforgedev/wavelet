{ print }
/^fn at\(src: Bytes, i: Int\)/ {
    print "    proves { if i < 0 || i >= byte_len(src) { result == -1 }"
    print "        else { result == byte_at(src, i) } }"
}
