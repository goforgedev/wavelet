using System;

public record Point(int x, int y);

public static class Adapter
{
    public static int first(Point point) => point.x;
    public static int size(int[] xs) {
        var n = xs.Length;
        Array.Fill(xs, -1);
        return n;
    }
}
