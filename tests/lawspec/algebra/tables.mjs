// Test-only Wavelet bindings for all binary and unary Boolean operations.
const bit = (table, i) => Boolean((table >> i) & 1);
let a, b, c, d;
export function set(f, g, h, inv) {
  [a, b, c, d] = [f, g, h, inv];
}
export const bind_f = (x, y) => bit(a, 2 * x + y);
export const bind_g = (x, y) => bit(b, 2 * x + y);
export const bind_h = (x, y) => bit(c, 2 * x + y);
export const bind_inv = x => bit(d, Number(x));
