// Times a cartridge in the native build and in WebAssembly, and writes the data of the website's chart.
//   node bench/run.mjs game.z64 [output.json]
// The runs follow each other, because runs at the same time slow each other down.
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { cpus } from "node:os";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const [rom, out = `${root}web/src/data/bench.json`] = process.argv.slice(2);
if (!rom) {
  console.error("usage: node bench/run.mjs game.z64 [output.json]");
  process.exit(1);
}
const frames = 3600;
const runs = 3;
const group = 60;

execFileSync("zig", ["build", "-Doptimize=ReleaseFast"], { cwd: `${root}bench`, stdio: "inherit" });
execFileSync("zig", ["build", "wasm"], { cwd: root, stdio: "inherit" });

function native() {
  const text = execFileSync(`${root}bench/zig-out/bin/bench`, [rom, String(frames)], { encoding: "utf8" });
  return text.trim().split("\n").map(Number);
}

const code = readFileSync(`${root}zig-out/bin/ultra-z64.wasm`);
const cartridge = readFileSync(rom);

async function wasm() {
  const { instance } = await WebAssembly.instantiate(code);
  const api = instance.exports;
  const ptr = api.alloc(cartridge.length);
  new Uint8Array(api.memory.buffer, ptr, cartridge.length).set(cartridge);
  // All ones takes the boot chip, memory and video standard from the cartridge, as the native build does.
  const auto = 0xffffffff;
  if (api.open(ptr, cartridge.length, auto, auto, auto) !== 0) throw new Error("the cartridge did not start");
  const times = [];
  let shown = 0;
  let last = performance.now();
  while (shown < frames) {
    if (api.stopped()) throw new Error("the game stopped");
    if (api.step(1_000_000) !== 1) continue;
    shown += 1;
    if (shown % group !== 0) continue;
    const now = performance.now();
    times.push(now - last);
    last = now;
  }
  return times;
}

const sum = (list) => list.reduce((a, b) => a + b, 0);
const middle = (list) => [...list].sort((a, b) => a - b)[Math.floor(list.length / 2)];

async function measure(name, run) {
  const all = [];
  for (let i = 0; i < runs; i += 1) {
    all.push(await run());
    console.log(name, `run ${i + 1}:`, (sum(all[i]) / 1000).toFixed(2), "s");
  }
  const totals = all.map(sum);
  return {
    seconds: Number((middle(totals) / 1000).toFixed(2)),
    fps: Math.round((frames * 1000) / middle(totals)),
    runs: totals.map((total) => Number((total / 1000).toFixed(2))),
    // Milliseconds a frame in each second of console time: the middle of the runs.
    ms: all[0].map((_, at) => Number((middle(all.map((times) => times[at])) / group).toFixed(2))),
  };
}

const data = {
  date: new Date().toISOString().slice(0, 10),
  cpu: cpus()[0].model.replace(/\((R|TM)\)/g, ""),
  node: process.versions.node,
  frames,
  native: await measure("native", native),
  wasm: await measure("wasm", wasm),
};
writeFileSync(out, `${JSON.stringify(data)}\n`);
console.log("wrote", out);
