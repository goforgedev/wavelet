/^fn paddedOctets\(src: Bytes, i: Int\)/ {
    found = 1
    print
    print "    requires { 0 <= i && i <= byte_len(src) && byte_len(src) <= 10 }"
    print "    proves { text_len(result) == byte_len(src) - i + 1 }"
    next
}
found { print }
found && /^}/ { exit }
END { if (!found) exit 1 }
