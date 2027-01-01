{ print }
/^fn cont\(x: Int\)/ {
    print "    proves { result == (x > 127 && x < 192) }"
}
/^fn blank\(b: Int\)/ {
    print "    proves { result == (b == 9 || b == 32) }"
}
/^fn digit\(b: Int\)/ {
    print "    proves { result == (b > 47 && b < 58) }"
}
/^fn alpha\(b: Int\)/ {
    print "    proves { result == (b == 95 || (b > 64 && b < 91)"
    print "        || (b > 96 && b < 123)) }"
}
/^fn punctuation\(b: Int\)/ {
    print "    proves { result == ((b > 32 && b < 35) || b == 37"
    print "        || (b > 39 && b < 46) || b == 47 || (b > 57 && b < 63)"
    print "        || (b > 90 && b < 94 && b != 92) || b == 123 || b == 125) }"
}
