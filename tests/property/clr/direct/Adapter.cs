using System;

public record Point(int x, int y);

public record Box(Point first, Point last, int depth);

public static class Adapter
{
    public static int left(Box box) => box.first.x;
    public static int first(Point point) => point.x;
    public static int size(int[] xs) {
        var n = xs.Length;
        Array.Fill(xs, -1);
        return n;
    }
}
