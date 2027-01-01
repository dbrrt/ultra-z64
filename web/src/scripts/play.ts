type Exports = {
  memory: WebAssembly.Memory;
  alloc(len: number): number;
  dealloc(ptr: number, len: number): void;
  open(ptr: number, len: number, identity: number, mib: number, video: number): number;
  set_pad(buttons: number, x: number, y: number): void;
  step(budget: number): number;
  stopped(): number;
  frame_width(): number;
  frame_height(): number;
  frame_ptr(): number;
  label_ptr(): number;
  label_len(): number;
  audio_used(): number;
  audio_ptr(): number;
  audio_consume(n: number): void;
  audio_rate(): number;
  save_size(kind: number): number;
  save_guess(): number;
  video_standard(): number;
  save_len(): number;
  save_ptr(): number;
  attach_save(kind: number, ptr: number, len: number): number;
};

/** More than one PAL field, so each step ends at a vertical blank. */
const budget = 1_000_000;
/** Tells the player to take a setting from the cartridge. */
const auto = 0xffffffff;
/** A slow tab drops time after this many fields instead of trying to catch up. */
const maxFields = 4;

const button = {
  KeyX: 1 << 15,
  KeyC: 1 << 14,
  KeyZ: 1 << 13,
  Enter: 1 << 12,
  ArrowUp: 1 << 11,
  ArrowDown: 1 << 10,
  ArrowLeft: 1 << 9,
  ArrowRight: 1 << 8,
  KeyQ: 1 << 5,
  KeyE: 1 << 4,
  KeyI: 1 << 3,
  KeyK: 1 << 2,
  KeyJ: 1 << 1,
  KeyL: 1 << 0,
} as const;

const reason: Record<number, string> = {
  0: "",
  1: "Memory must be 4 or 8 MiB.",
  2: "That cartridge could not be started.",
  4: "The player ran out of memory.",
};

const saveReason: Record<number, string> = {
  1: "That save kind is unknown.",
  2: "The save file is the wrong length.",
  4: "The player ran out of memory.",
};

let api: Exports | null = null;
let generation = 0;
let audioCtx: AudioContext | null = null;
let audioTime = 0;
let notedStop = false;
let fieldMs = 1000 / 60;
const held = new Set<string>();

export function start(): void {
  const canvas = document.querySelector<HTMLCanvasElement>("#screen");
  const status = document.querySelector<HTMLElement>("#status");
  const player = document.querySelector<HTMLElement>("#player");
  const full = document.querySelector<HTMLButtonElement>("#full");
  const file = document.querySelector<HTMLInputElement>("#rom");
  const memory = document.querySelector<HTMLSelectElement>("#memory");
  const cic = document.querySelector<HTMLSelectElement>("#cic");
  const video = document.querySelector<HTMLSelectElement>("#video");
  const saveKind = document.querySelector<HTMLSelectElement>("#save-kind");
  const saveFile = document.querySelector<HTMLInputElement>("#save-file");
  const saveDown = document.querySelector<HTMLButtonElement>("#save-down");
  if (!canvas || !status || !player || !full || !file || !memory || !cic || !video || !saveKind || !saveFile || !saveDown) return;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  const say = (text: string) => {
    status.textContent = text;
  };

  const draw = () => {
    if (!api) return;
    const width = api.frame_width();
    const height = api.frame_height();
    if (width === 0 || height === 0) return;
    const ptr = api.frame_ptr();
    const pixels = new Uint8ClampedArray(api.memory.buffer, ptr, width * height * 4);
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    const image = new ImageData(width, height);
    image.data.set(pixels);
    for (let i = 3; i < image.data.length; i += 4) image.data[i] = 255;
    ctx.putImageData(image, 0, 0);
  };

  const pad = () => {
    if (!api) return;
    let buttons = 0;
    for (const key of held) {
      const bit = button[key as keyof typeof button];
      if (bit) buttons |= bit;
    }
    const x = (held.has("KeyD") ? 80 : 0) - (held.has("KeyA") ? 80 : 0);
    const y = (held.has("KeyW") ? 80 : 0) - (held.has("KeyS") ? 80 : 0);
    api.set_pad(buttons, x, y);
  };

  // Fields follow the clock, not the display, so a game runs at the same speed on any screen.
  const loop = (mine: number, now: number, last: number, owed: number) => {
    if (!api || mine !== generation) return;
    owed = Math.min(owed + now - last, fieldMs * maxFields);
    if (owed >= fieldMs) {
      pad();
      const began = performance.now();
      while (owed >= fieldMs) {
        api.step(budget);
        owed -= fieldMs;
        if (performance.now() - began > fieldMs * 2) owed = 0;
      }
      draw();
      pullAudio();
    }
    if (api.stopped() !== 0 && !notedStop) {
      notedStop = true;
      say(`${label()} stopped.`);
    }
    saveDown.hidden = api.save_len() === 0;
    requestAnimationFrame((next) => loop(mine, next, now, owed));
  };

  const play = () => {
    const mine = ++generation;
    player.classList.add("playing");
    player.scrollIntoView({ block: "start" });
    // The keys belong to the game now. A focused button would take Enter, which is Start.
    canvas.focus({ preventScroll: true });
    requestAnimationFrame((now) => loop(mine, now, now, 0));
  };

  window.addEventListener("keydown", (event) => {
    // Until a game runs, and while a control has the focus, the keys belong to the page.
    if (generation === 0 || (event.target !== canvas && event.target !== document.body)) return;
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    if (event.key === "ArrowUp" || event.key === "ArrowDown" || event.key === "ArrowLeft" || event.key === "ArrowRight" || event.key === " ") {
      event.preventDefault();
    }
    held.add(event.code);
  });
  window.addEventListener("keyup", (event) => {
    held.delete(event.code);
  });
  window.addEventListener("blur", () => held.clear());

  const begin = (name: string) => {
    notedStop = false;
    audioTime = 0;
    say(label() || name);
    play();
  };

  for (const opener of document.querySelectorAll<HTMLButtonElement>("[data-open]")) {
    opener.addEventListener("click", () => file.click());
  }

  full.addEventListener("click", () => {
    void canvas.requestFullscreen();
    canvas.focus();
  });

  // Choosing the same file again starts it again, with the settings of now.
  file.addEventListener("click", () => {
    file.value = "";
  });

  file.addEventListener("change", () => {
    if (file.files?.[0]) void open(file.files[0]);
  });

  // A file dropped anywhere on the page starts, so a near miss does not leave the page.
  window.addEventListener("dragover", (event) => {
    event.preventDefault();
    player.classList.add("over");
  });
  window.addEventListener("dragleave", (event) => {
    if (!event.relatedTarget) player.classList.remove("over");
  });
  window.addEventListener("drop", (event) => {
    event.preventDefault();
    player.classList.remove("over");
    const dropped = event.dataTransfer?.files[0];
    if (dropped) void open(dropped);
  });

  const open = async (chosen: File) => {
    // Started here, while the browser still counts the click or drop as the user's.
    ensureAudio();
    say(`Starting ${chosen.name}…`);
    try {
      api ??= await loadPlayer();
    } catch {
      say("The player did not load. Check the connection and try again.");
      return;
    }
    // Read before the cartridge opens, so that no frame runs without its save.
    const saveBytes = saveFile.files?.[0] ? new Uint8Array(await saveFile.files[0].arrayBuffer()) : null;
    const bytes = new Uint8Array(await chosen.arrayBuffer());
    const ptr = api.alloc(bytes.length);
    if (ptr === 0) {
      say("The player ran out of memory.");
      return;
    }
    new Uint8Array(api.memory.buffer, ptr, bytes.length).set(bytes);
    const code = api.open(ptr, bytes.length, setting(cic.value), setting(memory.value), setting(video.value));
    api.dealloc(ptr, bytes.length);
    if (code !== 0) {
      say(reason[code] ?? "That cartridge could not be started.");
      return;
    }
    const saveNote = attachSave(saveKind.value, saveBytes);
    fieldMs = 1000 / (api.video_standard() === 1 ? 50 : 60);
    begin(chosen.name);
    if (saveNote) say(`${label() || chosen.name}. ${saveNote}`);
  };

  saveDown.addEventListener("click", () => {
    if (!api || api.save_len() === 0) return;
    const len = api.save_len();
    const bytes = new Uint8Array(api.memory.buffer, api.save_ptr(), len).slice();
    const blob = new Blob([bytes]);
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = `${(label() || "ultra-z64").replaceAll(" ", "-")}.sav`;
    link.click();
    URL.revokeObjectURL(url);
  });
}

function signedSample(bytes: Uint8Array, at: number): number {
  const value = ((bytes[at] ?? 0) << 8) | (bytes[at + 1] ?? 0);
  const signed = value & 0x8000 ? value - 0x10000 : value;
  return signed / 32768;
}

function label(): string {
  if (!api) return "";
  const len = api.label_len();
  if (len === 0) return "";
  return new TextDecoder().decode(new Uint8Array(api.memory.buffer, api.label_ptr(), len));
}

function ensureAudio(): void {
  if (!audioCtx) audioCtx = new AudioContext();
  void audioCtx.resume();
}

function pullAudio(): void {
  if (!api || !audioCtx) return;
  const used = api.audio_used();
  const count = used - (used % 4);
  if (count < 4) return;
  const raw = new Uint8Array(api.memory.buffer, api.audio_ptr(), count).slice();
  api.audio_consume(count);
  const frames = count / 4;
  const buffer = audioCtx.createBuffer(2, frames, api.audio_rate());
  const left = buffer.getChannelData(0);
  const right = buffer.getChannelData(1);
  for (let index = 0; index < frames; index += 1) {
    const at = index * 4;
    left[index] = signedSample(raw, at);
    right[index] = signedSample(raw, at + 2);
  }
  const source = audioCtx.createBufferSource();
  source.buffer = buffer;
  source.connect(audioCtx.destination);
  const startAt = Math.max(audioCtx.currentTime, audioTime);
  source.start(startAt);
  audioTime = startAt + buffer.duration;
}

function setting(value: string): number {
  return value === "auto" ? auto : Number(value);
}

function attachSave(kindValue: string, file: Uint8Array | null): string {
  if (!api) return "";
  if (kindValue === "255") {
    // Opening the cartridge attached the save it is known to use.
    api.attach_save(255, 0, 0);
    return "";
  }
  const kind = kindValue === "auto" ? api.save_guess() : Number(kindValue);
  if (kind === 0) return file ? "No save type is known for this cartridge. Choose one to use the save file." : "";
  const size = api.save_size(kind);
  if (size === 0) return "";
  // A chip that was never written reads as ones.
  const bytes = new Uint8Array(size).fill(0xff);
  if (file) {
    if (file.length !== size) return `Save file is ${file.length} bytes; this kind needs ${size}.`;
    bytes.set(file);
  }
  const ptr = api.alloc(size);
  if (ptr === 0) return "The player ran out of memory.";
  new Uint8Array(api.memory.buffer, ptr, size).set(bytes);
  const code = api.attach_save(kind, ptr, size);
  api.dealloc(ptr, size);
  if (code !== 0) return saveReason[code] ?? "The save could not be attached.";
  return "";
}

async function loadPlayer(): Promise<Exports> {
  const response = await fetch(`${import.meta.env.BASE_URL.replace(/\/?$/, "/")}ultra-z64.wasm`, { cache: "no-store" });
  const type = response.headers.get("content-type") ?? "";
  const result = type.includes("wasm")
    ? await WebAssembly.instantiateStreaming(response)
    : await WebAssembly.instantiate(await response.arrayBuffer());
  return result.instance.exports as Exports;
}
