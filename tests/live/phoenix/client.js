import {Socket} from "./phoenix.js";
import {LiveSocket} from "./live.js";
import {verifiedCalculation} from "./scalar.mjs";
import {fits} from "./fit.js";
import {route, previewSite} from "./channel.js";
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
const Catalog = {
  mounted() {
    this.cursor = S.openChannel(1n, 1n);
    this.preview = () => {
      const current = this.el.dataset.revision === revision;
      const reload = get("reload");
      reload.hidden = current;
      if (current) reload.removeAttribute("href");
      else reload.href = location.href;
      get("stock").disabled = !current || this.el.dataset.selection === "0";
      const online = S.connected(this.cursor);
      const rows = Array.from(this.el.querySelectorAll("li"));
      const unique = new Set(rows.map(r => r.id)).size === rows.length;
      const total = this.el.dataset.size;
      const size = /^(0|[1-9][0-9]{0,9})$/.test(total) ? BigInt(total) : -1n;
      const site = previewSite(current, unique && eligible !== null,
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
        return;
      }
      const fields = keys.map(key => BigInt(get(key).value));
      for (const [axis, key] of keys.entries()) {
        for (const option of get(key).querySelectorAll("option[data-label]")) {
          const n = BigInt(option.value);
          const matches = rows.filter(({dataset: {d, m, l}}) =>
            eligible(BigInt(axis), n, ...fields, BigInt(d), BigInt(m), BigInt(l)));
          option.textContent = option.dataset.label + " (" + matches.length + ")";
        }
      }
      const count = rows.filter(({dataset: {d, m, l}}) =>
        fits(...fields, BigInt(d), BigInt(m), BigInt(l))).length;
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
    this.cursor = S.disconnect(this.cursor);
    get("stock-result").textContent = "";
    get("local").dataset.online = "no";
    this.preview();
  },
  reconnected() {
    this.cursor = S.reconnect(this.cursor);
    this.updateSelection();
    this.preview();
    get("local").dataset.online = "yes";
  },
  destroyed() {
    get("filters")?.removeEventListener("change", this.preview);
    get("stock")?.removeEventListener("click", this.request);
  }
};

const csrf = document.querySelector('meta[name="csrf-token"]').content;
const live = new LiveSocket("/live", Socket, {
  params: {_csrf_token: csrf}, hooks: {Catalog}
});
live.connect();
