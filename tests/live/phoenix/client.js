import {Socket} from "./phoenix.js";
import {LiveSocket} from "./live.js";
import {verifiedCalculation} from "./scalar.mjs";
import {fits} from "./fit.js";
import {route, previewSite, partitionAgrees} from "./channel.js";
import * as S from "./session.js";

// A missing optional preview must leave the LiveView socket usable.
async function loadPreview() {
  try {
    const source = await fetch(new URL("./alternative.wasm", import.meta.url),
      {signal: AbortSignal.timeout(3000)});
    if (!source.ok) return null;
    const bytes = new Uint8Array(await source.arrayBuffer());
    const expected = document.querySelector('meta[name="preview-sha256"]')?.content;
    return await verifiedCalculation(bytes, expected, "Alternative.eligible",
      "Bool Int Int Int Int Int Int Int Int");
  } catch {
    return null;
  }
}
const eligible = await loadPreview();

const revision = new URL(".", import.meta.url).pathname.split("/").at(-2);
const get = id => document.getElementById(id);
// This catalog assigns dense part numbers from 1 through size. Decode
// each row once. A bad field must not abort the LiveView hook, wrap at the
// Wasm boundary or count as a part which matches no filter.
function snapshot(elements, size) {
  if (BigInt(elements.length) !== size) return null;
  const ids = new Set();
  const parts = [];
  for (const {id, dataset} of elements) {
    if (!/^row-[1-9][0-9]{0,9}$/.test(id) ||
        BigInt(id.slice(4)) > size || ids.has(id)) return null;
    ids.add(id);
    const fields = [dataset.d, dataset.m, dataset.l];
    if (!fields.every(x => /^[1-9][0-9]{0,9}$/.test(x))) return null;
    const part = fields.map(BigInt);
    // Use Fastener's own domain check with no filters selected.
    if (!fits(0n, 0n, 0n, ...part)) return null;
    parts.push(part);
  }
  return parts;
}

// The choices on each axis are exhaustive and mutually exclusive.
// Validate the entire reply before committing or updating any label.
function completeCounts(answer, keys, filters, options, size) {
  const counts = answer.options;
  const valid = n => Number.isSafeInteger(n) && n >= 0 && n <= size;
  if (Object.keys(answer).length !== 6 || !valid(answer.total) ||
      !counts || Object.keys(counts).length !== options.length ||
      !options.every(([, k]) => valid(counts[k]))) return false;
  return keys.every((key, axis) => {
    const prefix = axis + ".";
    let covered = 0n;
    for (const [, k] of options)
      if (k.startsWith(prefix)) covered += BigInt(counts[k]);
    const filtered = filters[key] !== "0";
    const chosen = filtered ? counts[prefix + filters[key]] : 0;
    return valid(chosen) && partitionAgrees(BigInt(size), BigInt(answer.total),
      covered, filtered, BigInt(chosen));
  });
}

const Catalog = {
  mounted() {
    this.cursor = S.openChannel(1n, 1n);
    this.counts = S.openChannel(2n, 1n);
    this.remoteCounts = keys => {
      this.counts = S.begin(this.counts);
      if (!S.pending(this.counts)) return;
      const addr = S.address(this.counts);
      const epoch = Number(S.Address_epoch(addr));
      const serial = Number(S.Address_serial(addr));
      const filters = Object.fromEntries(keys.map(k => [k, get(k).value]));
      const base = S.revision(this.counts);
      const next = BigInt(serial);
      get("local").textContent = "Calculating on the server…";
      const finish = answer => {
        if (!S.readyFor(this.counts, addr, base, next) ||
            this.el.dataset.revision !== revision ||
            keys.some(k => get(k).value !== filters[k])) return;
        clearTimeout(this.expiry);
        const options = keys.flatMap((key, axis) =>
          Array.from(get(key).querySelectorAll("option[data-label]"),
            opt => [opt, axis + "." + opt.value]));
        const size = Number(this.el.dataset.size);
        if (answer?.ok !== true || answer.revision !== revision ||
            answer.epoch !== epoch || answer.serial !== serial ||
            !Number.isSafeInteger(size) ||
            !completeCounts(answer, keys, filters, options, size)) {
          this.counts = S.cancel(this.counts);
          get("local").textContent = "Apply to calculate on the server.";
          return;
        }
        this.counts = S.commit(this.counts, addr, base, next);
        for (const [opt,key] of options)
          opt.textContent = opt.dataset.label + " (" + answer.options[key] + ")";
        get("local").textContent = answer.total + " on the server";
      };
      this.expiry = setTimeout(() => finish(null), 3000);
      this.pushEvent("preview", {revision, epoch, serial, filters}, finish);
    };
    this.preview = () => {
      clearTimeout(this.expiry);
      this.counts = S.cancel(this.counts);
      const current = this.el.dataset.revision === revision;
      const reload = get("reload");
      reload.hidden = current;
      if (current) reload.removeAttribute("href");
      else reload.href = location.href;
      get("stock").disabled = !current || this.el.dataset.selection === "0";
      const online = S.connected(this.cursor);
      const rows = this.el.querySelectorAll("li");
      const total = this.el.dataset.size;
      const size = /^(0|[1-9][0-9]{0,9})$/.test(total) ? BigInt(total) : -1n;
      const parts = current && eligible ? snapshot(rows, size) : null;
      const site = previewSite(current, parts !== null,
        size, BigInt(rows.length), online);
      const keys = ["d", "m", "l"];
      if (site !== 1n) {
        // Counts for the committed query remain valid until an input changes.
        const unchanged = current && keys.every(key => get(key).value ===
          get(key).dataset.applied);
        for (const opt of this.el.querySelectorAll("option[data-label]")) {
          opt.textContent = opt.dataset.label +
            (unchanged ? " (" + opt.dataset.count + ")" : "");
        }
        if (!current) {
          this.cursor = S.cancel(this.cursor);
          get("stock-result").textContent = "";
        }
        get("local").textContent = !current ? "Catalog updated. Reload to preview."
          : site === 2n ? "Apply to calculate on the server."
          : "Connect to calculate on the server.";
        if (current && site === 2n && !unchanged) this.remoteCounts(keys);
        return;
      }
      const fields = keys.map(key => BigInt(get(key).value));
      for (const [axis, key] of keys.entries()) {
        for (const option of get(key).querySelectorAll("option[data-label]")) {
          const n = BigInt(option.value);
          const matches = parts.filter(part =>
            eligible(BigInt(axis), n, ...fields, ...part));
          option.textContent = option.dataset.label + " (" + matches.length + ")";
        }
      }
      const count = parts.filter(part => fits(...fields, ...part)).length;
      get("local").textContent = count + " locally";
    };
    this.updateSelection = () => {
      const current = this.el.dataset.selection;
      if (current !== this.selection) {
        this.selection = current;
        this.cursor = S.cancel(this.cursor);
        get("stock-result").textContent = "";
      }
    };
    this.request = () => {
      if (this.el.dataset.revision !== revision) return;
      const online = S.connected(this.cursor);
      if (route(false, false, online, online) !== 2n) return;
      this.cursor = S.begin(this.cursor);
      if (!S.pending(this.cursor)) return;
      const addr = S.address(this.cursor);
      const epoch = Number(S.Address_epoch(addr));
      const serial = Number(S.Address_serial(addr));
      get("stock-result").textContent = "Checking…";
      this.pushEvent("stock", {revision, id: Number(this.selection), epoch, serial});
    };
    this.handleEvent("availability", reply => {
      if (this.el.dataset.revision !== revision) return;
      const {id, serial, epoch, units} = reply;
      if (![id, serial, epoch, units].every(Number.isSafeInteger) ||
          id !== Number(this.selection) || units < 0) return;
      const addr = S.Address(1n, BigInt(epoch), BigInt(serial));
      if (S.readyFor(this.cursor, addr, 0n, BigInt(serial))) {
        this.cursor = S.commit(this.cursor, addr, 0n, BigInt(serial));
        get("stock-result").textContent = units + " units · " + serial;
      }
    });
    this.updateSelection();
    this.preview();
    get("filters").addEventListener("change", this.preview);
    get("stock").addEventListener("click", this.request);
    get("local").dataset.online = "yes";
  },
  updated() {
    this.updateSelection();
    this.preview();
  },
  disconnected() {
    this.counts = S.disconnect(this.counts);
    this.cursor = S.disconnect(this.cursor);
    get("stock-result").textContent = "";
    get("local").dataset.online = "no";
    this.preview();
  },
  reconnected() {
    this.counts = S.reconnect(this.counts);
    this.cursor = S.reconnect(this.cursor);
    this.updateSelection();
    this.preview();
    get("local").dataset.online = "yes";
  },
  destroyed() {
    clearTimeout(this.expiry);
    this.counts = S.disconnect(this.counts);
    get("filters")?.removeEventListener("change", this.preview);
    get("stock")?.removeEventListener("click", this.request);
  }
};

const csrf = document.querySelector('meta[name="csrf-token"]').content;
const live = new LiveSocket("/live", Socket, {
  params: {_csrf_token: csrf}, hooks: {Catalog}
});
live.connect();
