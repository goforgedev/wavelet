BEGIN {
    print "module InterfaceLiterals"
    print "export asciiEnd"
}
/^fn asciiEnd\(src: Bytes, i: Int, limit: Int\)/ {
    found = 1
    print
    print "    requires { 0 <= i && i <= limit && i <= byte_len(src) }"
    print "    proves { i <= result && result <= limit && result <= byte_len(src) }"
    next
}
found { print }
found && /^}/ { exit }
END { if (!found) exit 1 }
