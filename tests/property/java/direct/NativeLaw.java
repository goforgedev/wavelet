final class NativeLaw {
    static final String seed = "42", count = "64";
    static final String[][] laws = {
        {"lawCase1","Int32"},
        {"lawCase2","Int32","Text","Bool","Int64","UInt32"},
        {"lawCase3"}
    };
    static long check(String key, Object[] args) {
        if (!key.equals("lawCase1")) return 0;
        int n = (int)args[0];
        System.out.println("draw=" + n);
        return switch (System.getenv().getOrDefault("SCENARIO","ok")) {
            case "threshold" -> n < 7 ? 0 : 1;
            case "filtered" -> n < 0 ? 2 : 0;
            case "vacuous" -> 2;
            case "broken" -> throw new IllegalStateException("intentional");
            default -> 0;
        };
    }
}
