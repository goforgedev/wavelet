// One ephemeral signing configuration for two processes of the same
// loopback deployment. The test changes a private input across the restart.
const {spawn} = require("node:child_process");
const {randomBytes} = require("node:crypto");
const {createInterface} = require("node:readline");
const {once} = require("node:events");

module.exports = function deployment() {
  const key = randomBytes(64).toString("base64");
  let port = "0", child;
  async function start(reserved) {
    if (child) throw Error("Service already running");
    const vm = child = spawn("elixir", ["-pa", ".", "-S", "mix", "run", "server.exs"], {
      env: {...process.env, EXAMPLE_PORT: port, EXAMPLE_SIGNING_KEY: key,
        EXAMPLE_RESERVED: String(reserved)},
      stdio: ["ignore", "pipe", "inherit"]
    });
    return new Promise((resolve, reject) => {
      const log = [];
      const timeout = setTimeout(() => reject(Error("Startup timeout\n" + log.join("\n"))), 30000);
      vm.once("error", error => {
        clearTimeout(timeout);
        reject(error);
      });
      vm.once("exit", () => {
        clearTimeout(timeout);
        reject(Error("Service exited during startup\n" + log.join("\n")));
      });
      createInterface({input: vm.stdout}).on("line", line => {
        log.push(line);
        if (log.length > 25) log.shift();
        const ready = /^LIVE_READY ([0-9]+)$/.exec(line);
        if (ready) {
          clearTimeout(timeout);
          port = ready[1];
          resolve("http://127.0.0.1:" + port);
        }
      });
    });
  }
  async function stop(signal = "SIGTERM") {
    if (!child) return;
    const vm = child;
    child = undefined;
    if (vm.pid && vm.exitCode === null && vm.signalCode === null) {
      const closed = once(vm, "close");
      vm.kill(signal);
      await closed;
    }
  }
  process.once("exit", () => child?.kill("SIGKILL"));
  return {start, stop};
};
