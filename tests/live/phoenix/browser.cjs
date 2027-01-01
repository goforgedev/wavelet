const {chromium} = require("playwright-core");
const assert = require("node:assert/strict");

async function test(browser, origin) {
  const page = await browser.newPage();
  page.setDefaultTimeout(7000);
  const problems = [], sent = [], modules = [];
  page.on("pageerror", e => problems.push(e.message));
  page.on("response", r => {
    if (r.url().endsWith(".wasm")) modules.push(r.url());
    if (r.status() >= 400) problems.push([r.status(), r.url()]);
  });
  page.on("websocket", ws => {
    ws.on("framesent", ({payload}) => sent.push(JSON.parse(payload)));
  });
  // Only the test page has these lifecycle and event controls.
  await page.route("**/client.js", async route => {
    const response = await route.fetch();
    const body = (await response.text())
      .replace("mounted() {", "mounted() { window.view = this;") +
      "\nwindow.socket = live.getSocket();";
    await route.fulfill({response, body});
  });
  const text = async sel => (await page.locator(sel).innerText()).trim();
  const wait = (sel, value) => page.waitForFunction(
    ([s, v]) => document.querySelector(s)?.textContent === v, [sel, value]);
  const online = () => page.waitForSelector("#local[data-online=yes]");
  const rows = () => page.locator("li:visible").evaluateAll(
    list => list.map(l => l.id));
  const events = () => sent.filter(x => x[3] === "event").length;
  const open = async path => {
    await page.goto(origin + path);
    await online();
  };
  await open("/");
  await wait("#matched", "6 matches");
  const before = events();
  await page.selectOption("#d", "6");
  await wait("#local", "3 locally");
  assert.equal(events(), before);
  assert.equal(await text("#matched"), "6 matches");
  await page.focus("#d");
  await page.press("#d", "Enter");
  await wait("#matched", "3 matches");
  assert.equal(await page.evaluate(() => document.activeElement.id), "d");
  assert.equal(page.url(), origin + "/?d=6");
  assert.deepEqual(await rows(), ["row-1", "row-2", "row-3"]);
  assert.equal(await text('#m option[value="2"]'), "Stainless (1)");
  await page.click("#row-1 a");
  await page.waitForSelector('#row-1 [aria-current="true"]');
  await page.click("#stock");
  await wait("#stock-result", "Checking…");
  await page.click("#stock");
  await wait("#stock-result", "7 units · 2");
  await page.click("#release");
  const send = payload => page.evaluate(data => new Promise(resolve =>
    window.view.pushEvent("stock", data, reply => resolve(reply))), payload);
  const revision = await page.getAttribute("#catalog", "data-revision");
  assert.equal(modules[0], origin + "/" + revision + "/alternative.wasm");
  assert.match(revision, /^[0-9a-f]{64}$/);
  assert.equal(await page.getAttribute("script[type=module]", "src"),
    "/" + revision + "/client.js");
  // A cursor and an address are separate types in the same script.
  // Check the actual browser artifact used by the connected hook.
  assert.deepEqual(await page.evaluate(async rev => {
    const S = await import("/" + rev + "/session.js");
    const c = S.begin(S.openChannel(1n, 1n));
    const a = S.address(c);
    const rejected = [];
    for (const value of [c, structuredClone(a), [0, 1n, 1n, 1n]]) {
      try { S.Address_epoch(value); }
      catch (e) { rejected.push(e instanceof TypeError && e.message); }
    }
    return [S.address.signature.result, S.Address_epoch(a).toString(),
      S.pending(c), rejected];
  }, revision), ["LiveSession.Address", "1", true,
    Array(3).fill("expected Wavelet LiveSession.Address")]);
  for (const bad of [
    {id: 1, epoch: 1, serial: 3, revision: "stale"},
    {id: 2, epoch: 1, serial: 2}, {id: 1, epoch: "1", serial: 3},
    {id: 1, epoch: 1, serial: 3, units: 200}, {id: 1, epoch: 1, serial: 0},
    {id: 1, epoch: 1, serial: 3, calculation: "other"}
  ]) assert.deepEqual(await send({revision, ...bad}), {ok: false});
  assert.equal(await text("#stock-result"), "7 units · 2");
  console.log("Local preview, URL, focus, counts, delayed and invalid replies passed");

  // Close the actual socket. The next connection creates a fresh LiveView.
  const mount = () => page.getAttribute("#catalog", "data-mount");
  const old = await mount();
  await page.evaluate(() => window.socket.disconnect());
  await page.waitForSelector("#local[data-online=no]");
  const offline = events();
  await page.selectOption("#m", "1");
  await wait("#local", "2 locally");
  assert.equal(await text('#m option[value="2"]'), "Stainless (1)");
  assert.equal(await text('#d option[value="8"]'), "M8 (1)");
  await page.click("#stock");
  assert.equal(events(), offline);
  assert.equal(await text("#stock-result"), "");
  await page.evaluate(() => window.socket.connect());
  await online();
  assert.notEqual(await mount(), old);
  assert.equal(page.url(), origin + "/?d=6&id=1");
  assert.equal(await page.inputValue("#m"), "0");
  await page.click("#stock");
  await wait("#stock-result", "Checking…");
  await page.evaluate(() => window.dispatchEvent(
    new CustomEvent("phx:availability", {detail: {
      id: 1, epoch: 1, serial: 1, units: 400
    }})));
  assert.equal(await text("#stock-result"), "Checking…");
  await page.click("#release");
  await wait("#stock-result", "7 units · 1");
  assert.equal(sent.findLast(f => f[4]?.event === "stock")[4].value.epoch, 2);
  console.log("Disconnected local work, service remount and prior epoch passed");

  await page.setViewportSize({width: 375, height: 700});
  await page.selectOption("#m", "2");
  await page.selectOption("#l", "20");
  await wait("#local", "0 locally");
  await page.click("button:has-text('Apply')");
  await wait("#matched", "0 matches");
  assert.equal(await page.isDisabled("#stock"), true);
  assert.equal(await text("#stock-result"), "");
  assert.deepEqual(await rows(), []);
  assert.equal(await page.evaluate(() =>
    document.documentElement.scrollWidth <= innerWidth), true);
  await page.goBack();
  await page.waitForSelector('#row-1 [aria-current="true"]');
  await page.goForward();
  await wait("#matched", "0 matches");
  await page.click("#clear");
  await wait("#matched", "6 matches");
  await open("/?d=8&m=2&l=20&id=5");
  await page.waitForSelector('#row-5 [aria-current="true"]');
  assert.deepEqual(await rows(), ["row-5"]);
  await open("/?d=6&m=999&l=bad&id=5");
  assert.equal(await text("#matched"), "3 matches");
  assert.equal(await page.isDisabled("#stock"), true);
  assert.equal(await page.inputValue("#l"), "0");
  assert.equal(await page.inputValue("#m"), "0");
  // An independent oracle covers every combination, including wildcards.
  const data = [[6,1,12],[6,2,12],[6,1,20],[8,1,12],[8,2,20],[8,2,12]];
  for (const d of [0, 6, 8]) for (const m of [0, 1, 2]) {
    for (const l of [0, 12, 20]) {
      const q = [d, m, l];
      const expected = data.flatMap((r, i) =>
        q.every((n,k) => !n || n === r[k]) ? ["row-" + (i+1)] : []);
      await open("/?" + new URLSearchParams({d, m, l}));
      assert.deepEqual(await rows(), expected);
      assert.equal(await text("#local"), expected.length + " locally");
      assert.equal(await text("#matched"), expected.length + " matches");
      const choices = await page.locator("option[data-label]").evaluateAll(opts =>
        opts.map(o => [o.parentNode.id, Number(o.value), Number(o.dataset.count),
          o.dataset.label, o.textContent.trim()]));
      assert.equal(choices.length, 6);
      for (const [key, n, server, label, local] of choices) {
        const axis = ["d", "m", "l"].indexOf(key);
        const count = data.filter(r => q.every((v,k) =>
          k === axis ? n === r[k] : !v || v === r[k])).length;
        assert.equal(server, count);
        assert.equal(local, label + " (" + count + ")");
      }
    }
  }
  console.log("All 27 facet combinations passed on the browser and BEAM");
  console.log("162 alternate counts matched the independent oracle at both sites");
  await open("/?limit=2");
  await wait("#matched", "6 matches");
  assert.equal(await page.locator("li").count(), 2);
  assert.deepEqual(await rows(), ["row-1", "row-2"]);
  const submit = "Apply to calculate on the server.";
  await wait("#local", submit);
  const request = payload => page.evaluate(data => new Promise(resolve =>
    window.view.pushEvent("preview", data, resolve)), payload);
  const filters = {d:"6",m:"0",l:"0"};
  for (const bad of [
    {filters:{...filters,d:6}}, {filters:{...filters,d:"99"}},
    {filters:{...filters,x:"0"}}, {filters:{d:"8",m:"1"}},
    {epoch:0}, {serial:1.0e10}, {epoch:"1"}, {revision:"stale"},
    {calculation:"Other"}, {answer:12}
  ]) assert.deepEqual(await request(
    {revision, filters, epoch:1, serial:1, ...bad}), {ok:false});
  // The partial page never received the last four records. Check every
  // server proposal against the same independent six-row oracle.
  let proposal = 0;
  for (const d of [0, 6, 8]) for (const m of [0, 1, 2]) {
    for (const l of [0, 12, 20]) {
      const q = [d, m, l];
      const fields = {d:String(d), m:String(m), l:String(l)};
      const n = ++proposal;
      const answer = await request({revision, epoch:9, serial:n, filters:fields});
      const options = {};
      for (const [axis,pair] of [[6,8],[1,2],[12,20]].entries()) {
        for (const replacement of pair) {
          options[axis + "." + replacement] = data.filter(r => q.every((v,k) =>
            k === axis ? replacement === r[k] : !v || v === r[k])).length;
        }
      }
      const total = data.filter(r => q.every((v,k) => !v || r[k] === v)).length;
      assert.deepEqual(answer, {revision, epoch:9, serial:n, ok:true, options, total});
    }
  }
  console.log("27 remote totals and 162 option counts matched on a two-row page");
  // Keep each field in range while breaking an invariant of the result.
  // A malformed answer cannot partially update labels or block the next one.
  const rejected = await page.evaluate(async () => {
    const view = window.view, push = view.pushEvent;
    const damaged = [];
    const diameter = document.querySelector("#d");
    diameter.value = "6";
    for (const corrupt of [
      a => a.total = 2, a => a.options["0.6"] = 1,
      a => a.options["1.2"] = 2, a => a.options["0.8"] = 6,
      a => a.options["3.6"] = 0, a => a.extra = true
    ]) {
      await new Promise(resolve => {
        view.pushEvent = (event, params, callback) =>
          push.call(view, event, params, answer => {
            corrupt(answer);
            callback(answer);
            damaged.push([document.querySelector("#local").innerText,
              document.querySelector('#m option[value="2"]').textContent]);
            resolve();
          });
        view.preview();
      });
    }
    view.pushEvent = push;
    diameter.value = "0";
    view.preview();
    return damaged;
  });
  for (const row of rejected) assert.deepEqual(row, [submit, "Stainless"]);
  console.log("Inconsistent remote totals and unknown fields rejected");
  // Delay actual service replies in the test hook. Deliver the older
  // result after a second proposal has committed on the same socket.
  await page.evaluate(() => {
    const v = window.view;
    const push = v.pushEvent.bind(v);
    v.pushEvent = (event, payload, callback) => {
      if (event !== "preview" || payload.filters.d !== "6")
        return push(event,payload,callback);
      return push(event,payload,answer => {
        window.releasePreview = () => callback(answer);
      });
    };
  });
  const limited = events();
  await page.selectOption("#d", "6");
  await page.waitForFunction(() => typeof window.releasePreview === "function");
  assert.equal(await text('#m option[value="2"]'), "Stainless");
  await page.selectOption("#d", "8");
  await wait("#local", "3 on the server");
  assert.equal(events(), limited + 2);
  await page.evaluate(() => {
    window.releasePreview();
    window.releasePreview();
  });
  assert.equal(await text('#m option[value="2"]'), "Stainless (2)");
  assert.equal(await text("#matched"), "6 matches");
  assert.deepEqual(await rows(), ["row-1", "row-2"]);
  assert.equal(page.url(), origin + "/?limit=2");
  console.log("Remote proposals, invalid requests and reordered replies passed");
  await page.click("button:has-text('Apply')");
  await wait("#matched", "3 matches");
  assert.deepEqual(await rows(), ["row-4", "row-5"]);
  assert.equal(await text('#m option[value="2"]'), "Stainless (2)");
  assert.equal(page.url(), origin + "/?d=8&limit=2");
  await page.evaluate(() => window.socket.disconnect());
  await page.waitForSelector("#local[data-online=no]");
  const partialOffline = events();
  await page.selectOption("#d", "6");
  await wait("#local", "Connect to calculate on the server.");
  assert.equal(events(), partialOffline);
  await page.evaluate(() => window.socket.connect());
  await online();
  await wait("#local", submit);
  await page.click("#show-all");
  await wait("#local", "3 locally");
  assert.equal(await page.locator("li").count(), 6);
  assert.deepEqual(await rows(), ["row-4", "row-5", "row-6"]);
  // A damaged snapshot must leave the socket and the stock cursor usable.
  for (const [field, value] of [
    ["id", ""], ["id", "row-7"], ["id", "row-06"], ["data-m", null],
    ["data-d", "6.0"], ["data-m", "3"], ["data-l", "0"],
    ["data-d", "18446744073709551624"], ["data-l", "012"]
  ]) {
    const status = await page.evaluate(([name, value]) => {
      const row = document.querySelector("#row-6");
      const old = row.getAttribute(name);
      if (value === null) row.removeAttribute(name);
      else row.setAttribute(name, value);
      window.view.preview();
      const message = document.querySelector("#local").textContent;
      row.setAttribute(name, old);
      window.view.preview();
      return message;
    }, [field, value]);
    assert.equal(status, submit, field + "=" + value);
    assert.equal(await text("#local"), "3 locally");
  }
  await page.evaluate(() => {
    document.querySelector("#row-6").removeAttribute("data-m");
  });
  await page.selectOption("#m", "2");
  await wait("#local", "2 on the server");
  await page.evaluate(() => {
    document.querySelector("#row-6").dataset.m = "2";
  });
  await page.selectOption("#m", "0");
  await wait("#local", "3 locally");
  console.log("Malformed rows required remote calculation until repaired");
  // A duplicate identity is not a complete six-row catalog.
  await page.evaluate(() => {
    document.querySelector("#row-6").id = "row-4";
    window.view.preview();
  });
  await wait("#local", submit);
  console.log("Partial data, duplicate rows, reconnect and full refresh passed");

  for (const failure of ["missing", "malformed", "wrong-build"]) {
    const fallback = await browser.newPage();
    fallback.setDefaultTimeout(7000);
    fallback.on("pageerror", e => problems.push(e.message));
    await fallback.route("**/alternative.wasm", route => failure === "missing"
      ? route.abort() : route.fulfill({contentType:"application/wasm",
          body: failure === "malformed" ? "bad" : require("node:fs").readFileSync("wrong.wasm")
        }));
    await fallback.goto(origin + "/");
    await fallback.waitForSelector("#local[data-online=yes]");
    await fallback.selectOption("#m", "2");
    await fallback.waitForFunction(() =>
      document.getElementById("local").textContent === "3 on the server");
    assert.equal(await fallback.innerText('#d option[value="8"]'), "M8 (2)");
    assert.equal(await fallback.innerText("#matched"), "6 matches");
    await fallback.click("button:has-text('Apply')");
    await fallback.locator("#matched").filter({hasText:"3 matches"}).waitFor();
    assert.equal(await fallback.innerText('#d option[value="8"]'), "M8 (2)");
    await fallback.click("#row-5 a");
    await fallback.waitForSelector('#row-5 [aria-current="true"]');
    await fallback.click("#stock");
    await fallback.click("#release");
    await fallback.locator("#stock-result").filter({hasText:"30 units"}).waitFor();
    await fallback.close();
  }
  console.log("Missing, malformed and mismatched Wasm retain filtering and private stock");
  await open("/?id=1");
  await page.click("#stock");
  await wait("#stock-result", "Checking…");
  const start = events();
  await page.evaluate(() => {
    window.view.el.dataset.revision = "stale";
    window.view.preview();
  });
  await page.locator("#stock").evaluate(el => el.click());
  await wait("#local", "Catalog updated. Reload to preview.");
  assert.equal(events(), start);
  await page.evaluate(() => window.dispatchEvent(
    new CustomEvent("phx:availability", {detail: {
      id: 1, epoch: 1, serial: 1, units: 700
    }})));
  assert.equal(await text("#stock-result"), "");
  assert.deepEqual(problems, []);
  console.log("Mobile, empty set, history, clear, deep link and invalid selection passed");
}

async function restart(browser, origin, service) {
  const page = await browser.newPage();
  page.setDefaultTimeout(20000);
  const sent = [], errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("websocket", ws => ws.on("framesent", ({payload}) => {
    const [, , , kind, detail] = JSON.parse(payload);
    if (kind === "event" && detail.event === "stock") sent.push(detail.value);
  }));
  const url = origin + "/?d=6&id=1";
  await page.goto(url);
  await page.waitForSelector("#local[data-online=yes]");
  await page.evaluate(() => { window.sameDocument = true; });
  await page.click("#stock");
  await page.waitForFunction(() =>
    document.querySelector("#stock-result").textContent === "Checking…");
  assert.equal(sent.length, 1);
  const [old] = sent;

  // Destroy the entire VM with a read outstanding, including its delayed
  // response. The browser can still preview public data without it.
  await service.stop("SIGKILL");
  await page.waitForSelector("#local[data-online=no]");
  assert.equal(await page.innerText("#stock-result"), "");
  await page.selectOption("#m", "1");
  assert.equal(await page.innerText("#local"), "2 locally");
  await page.click("#stock");
  assert.equal(sent.length, 1);

  // Same deployment and origin, different availability. Only the committed
  // address survives, never a draft selection or an outstanding request.
  assert.equal(await service.start(8), origin);
  await page.waitForSelector("#local[data-online=yes]");
  assert.equal(await page.evaluate(() => window.sameDocument), true);
  assert.equal(page.url(), url);
  assert.equal(await page.inputValue("#m"), "0");
  assert.equal(await page.getAttribute("#catalog", "data-selection"), "1");
  assert.equal(await page.innerText("#stock-result"), "");
  assert.equal(sent.length, 1);
  await page.click("#stock");
  await page.waitForFunction(() =>
    document.querySelector("#stock-result").textContent === "Checking…");
  assert.equal(sent.length, 2);
  assert.equal(sent[1].epoch, old.epoch + 1);
  assert.equal(sent[1].serial, old.serial);
  await page.evaluate(reply => window.dispatchEvent(
    new CustomEvent("phx:availability", {detail: reply})), {...old, units: 7});
  assert.equal(await page.innerText("#stock-result"), "Checking…");
  await page.click("#release");
  await page.waitForFunction(() =>
    document.querySelector("#stock-result").textContent === "2 units · 1");
  assert.deepEqual(errors, []);
  // Roll the public and service calculations together, without navigating
  // the connected tab. The old JS must not authorize a new stock read.
  await service.stop("SIGKILL");
  await page.waitForSelector("#local[data-online=no]");
  const fs = require("node:fs");
  for (const file of ["alternative.beam", "expected", "version"]) {
    fs.copyFileSync("next/" + file, file);
  }
  const next = fs.readFileSync("version", "utf8");
  assert.notEqual(next, old.revision);
  assert.equal(await service.start(6), origin);
  await page.waitForSelector("#local[data-online=yes]");
  assert.equal(await page.evaluate(() => window.sameDocument), true);
  assert.equal(await page.getAttribute("#catalog", "data-revision"), next);
  assert.equal(await page.innerText("#local"), "Catalog updated. Reload to preview.");
  assert.equal(await page.innerText("#stock-result"), "");
  assert.equal(await page.isDisabled("#stock"), true);
  await page.locator("#stock").evaluate(el => el.click());
  assert.equal(sent.length, 2);
  assert.equal(await page.locator("option[data-label]").first().innerText(),
    await page.locator("option[data-label]").first().getAttribute("data-label"));
  assert.equal(await page.getAttribute("#reload", "href"), url);
  const loaded = page.waitForResponse(origin + "/" + next + "/alternative.wasm");
  await page.click("#reload");
  assert.equal((await loaded).status(), 200);
  await page.waitForSelector("#local[data-online=yes]");
  assert.equal(await page.evaluate(() => window.sameDocument), undefined);
  assert.equal(await page.isVisible("#reload"), false);
  assert.equal(page.url(), url);
  assert.equal(await page.getAttribute("#catalog", "data-selection"), "1");
  assert.match(await page.innerText("#local"), /^\d+ locally$/);
  await page.click("#stock");
  await page.waitForFunction(() =>
    document.querySelector("#stock-result").textContent === "Checking…");
  assert.equal(sent.length, 3);
  assert.equal(sent[2].revision, next);
  await page.click("#release");
  await page.waitForFunction(() =>
    document.querySelector("#stock-result").textContent === "4 units · 1");
  assert.deepEqual(errors, []);
  console.log("Deployment replacement revoked the old page and restored the committed URL");
  await page.close();
  console.log("Lost BEAM VM, offline preview, remount and fresh stock passed");
}

(async () => {
  const service = require("./service.cjs")();
  const browser = await chromium.launch({channel: "chrome", headless: true});
  try {
    const origin = await service.start(3);
    await test(browser, origin);
    await restart(browser, origin, service);
  } finally {
    await Promise.all([browser.close(), service.stop()]);
  }
})().catch(err => {console.error(err); process.exitCode = 1;});
