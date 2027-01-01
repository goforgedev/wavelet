import {Socket} from "./phoenix.js";
import {LiveSocket} from "./live.js";
import {calculation} from "./scalar.mjs";
import {fits} from "./fit.js";
import {route} from "./channel.js";
import * as S from "./session.js";

const source = await fetch(new URL("./alternative.wasm", import.meta.url));
if (!source.ok) throw Error("Missing catalog calculation");
const wasm = await WebAssembly.compile(await source.arrayBuffer());
const eligible = calculation(wasm, "Alternative.eligible",
  "Bool Int Int Int Int Int Int Int Int");

const revision = new URL(".", import.meta.url).pathname.split("/").at(-2);
const get = id => document.getElementById(id);
const Catalog = {
  mounted() {
    this.cursor = S.openChannel(1n, 1n);
    this.preview = () => {
      if (this.el.dataset.revision !== revision) {
        get("local").textContent = "Catalog updated. Reload to preview.";
        return;
      }
      const online = S.connected(this.cursor);
      if (route(true, true, online, online) !== 1n) return;
      const fields = ["d", "m", "l"].map(key => BigInt(get(key).value));
      const rows = Array.from(this.el.querySelectorAll("li"));
      for (const [axis, key] of ["d", "m", "l"].entries()) {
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
