import { waves } from "./waveforms.js";

const one = (selector) => document.querySelector(selector);
const all = (selector) => Array.from(document.querySelectorAll(selector));
const label = (el, text) => el.setAttribute("aria-label", text);
const press = (el, pressed) => el.setAttribute("aria-pressed", String(pressed));
const queryLang = new URL(location.href).searchParams.get("lang");
let english = false;
try {
  english = localStorage.getItem("bandroom.language") === "en";
} catch { /* The room also works with storage disabled. */ }
if (["en", "zh"].includes(queryLang)) english = queryLang === "en";
const t = (zh, en) => english ? en : zh;
const bilingual = all("[data-en]").map(el => [el, el.textContent, el.dataset.en]);
const translatedArt = all("[data-alt]").map(el => [el, el.alt, el.dataset.alt]);

// A single media element keeps one side from playing over the other.
const tracks = [
  {
    src: "audio/Jiangyue.mp3", title: ["江月", "Jiangyue"],
    cue: ["听古筝拨弦之后，弦乐是怎样接上来的。", "Listen for the strings swelling after each pluck."]
  },
  {
    src: "audio/Twin.mp3", title: ["双弦回声", "Twin Echoes"],
    cue: ["第二把吉他在哪里高了一个八度，接过了旋律？", "Can you hear the second guitar answer an octave higher?"]
  }
];
const song = one("#song");
const seek = one("#seek");
const toggle = one("#toggle");
const record = one("#record");
let side = 0;
let songRequest = 0;
let seekTo = null;

function updateTransport() {
  const playing = !song.paused && !song.ended;
  const action = (playing ? t("暂停", "Pause ") : t("播放", "Play ")) + t(...tracks[side].title);
  toggle.classList.toggle("on", playing);
  record.classList.toggle("playing", playing);
  label(toggle, action);
  label(record, action);
}

function displayTime(seconds) {
  const value = Math.max(0, Math.min(30, seconds));
  seek.value = value;
  const timestamp = "0:" + String(Math.floor(value)).padStart(2,"0");
  one("#elapsed").textContent = timestamp;
  seek.setAttribute("aria-valuetext", timestamp + " / 0:30");
  for (const stop of all("#progress stop")) stop.setAttribute("offset", value / 30);
}

function drawTrack() {
  all("[data-track]").forEach((button, i) => press(button, i === side));
  all(".sleeve img").forEach((image, i) => { image.hidden = i !== side; });
  record.classList.toggle("side-b", side === 1);
  one("#playError a").href = tracks[side].src;
  one("#peaks").setAttribute("d", waves[side].map((height, i) =>
    "M" + (2 + i * 4) + " " + (30 - height * .28) + "v" + (height * .56)
  ).join(""));
  one("#listen-for span").textContent = t(...tracks[side].cue);
  updateTransport();
}

function pauseSong() {
  ++songRequest;
  song.pause();
  updateTransport();
}

async function playSong() {
  stopKeys();
  const request = ++songRequest;
  one("#playError").hidden = true;
  if (song.error) song.load();
  try {
    await song.play();
  } catch (err) {
    if (request === songRequest && err.name !== "AbortError") one("#playError").hidden = false;
  }
  updateTransport();
}

for (const control of [toggle, record]) {
  control.onclick = () => song.paused ? playSong() : pauseSong();
}
all("[data-track]").forEach((button, i) => {
  button.onclick = () => {
    if (i !== side) {
      pauseSong();
      side = i;
      seekTo = null;
      song.src = tracks[side].src;
      displayTime(0);
      drawTrack();
    }
    playSong();
  };
});
seek.oninput = () => {
  const position = Number(seek.value);
  displayTime(position);
  if (song.readyState) {
    song.currentTime = position;
  } else {
    seekTo = position;
    if (song.preload === "none") {
      song.preload = "metadata";
      song.load();
    }
  }
};
song.onloadedmetadata = () => {
  if (seekTo !== null) song.currentTime = seekTo;
  seekTo = null;
};
song.ontimeupdate = () => { if (seekTo === null) displayTime(song.currentTime); };
song.onplay = song.onpause = updateTransport;
song.onended = () => { updateTransport(); displayTime(0); };
song.onerror = () => { one("#playError").hidden = false; updateTransport(); };

// One octave, rendered in Bandroom. Each MP3 contains 13 notes two seconds apart.
const notes = ["C4","C♯4","D4","D♯4","E4","F4","F♯4","G4","G♯4","A4","A♯4","B4","C5"];
const syllables = ["Do","Do♯","Re","Re♯","Mi","Fa","Fa♯","Sol","Sol♯","La","La♯","Si","Do"];
const shortcuts = "AWSEDFTGYHUJK";
const firstBar = [0, 4, null, 7];
const phraseButton = one("#phrase");
const status = one("#playStatus");
const bar = firstBar.slice();
const sprites = new Map();
const sources = new Set();
const timers = new Set();
let voice = "piano";
let selected = 2;
let context;
let requestId = 0;
let running = false;
let audioMessage;

const keys = notes.map((name, index) => {
  const key = document.createElement("button");
  const accidental = name.includes("♯");
  key.className = accidental ? "black" : "white";
  if (accidental) {
    const before = notes.slice(0, index).filter(n => !n.includes("♯")).length;
    key.style.left = (100 * before / 8) + "%";
  } else {
    const solfege = document.createElement("b");
    solfege.textContent = syllables[index];
    key.append(solfege);
  }
  const shortcut = document.createElement("kbd");
  shortcut.textContent = shortcuts[index];
  key.append(shortcut);
  label(key, name + " · " + syllables[index] + " · " + shortcuts[index]);
  key.setAttribute("aria-keyshortcuts", shortcuts[index]);
  key.onclick = () => changeNote(index);
  one("#keys").append(key);
  return key;
});

const beats = bar.map((_, i) => {
  const beat = document.createElement("button");
  beat.innerHTML = "<small>0" + (i + 1) + "</small><span></span>";
  beat.onclick = () => {
    selected = i;
    drawBeats();
  };
  one("#beats").append(beat);
  return beat;
});

function drawBeats() {
  beats.forEach((beat, i) => {
    const name = bar[i] === null ? t("休止", "Rest") : syllables[bar[i]];
    beat.querySelector("span").textContent = bar[i] === null ? "?" : name;
    beat.classList.toggle("rest", bar[i] === null);
    label(beat, t("第" + (i + 1) + "拍", "Beat " + (i + 1)) + " · " + name +
      (bar[i] === null ? "" : " " + notes[bar[i]]));
    press(beat, i === selected);
  });
  phraseButton.classList.toggle("on", running);
  one("#phrase span").textContent = running ? t("停止", "Stop") : t("听四拍", "Play four beats");
}

function message(pair) {
  audioMessage = pair;
  status.hidden = !pair;
  status.textContent = pair ? t(...pair) : "";
}

function stopKeys() {
  ++requestId;
  running = false;
  for (const timer of timers) clearTimeout(timer);
  timers.clear();
  for (const source of sources) source.stop();
  sources.clear();
  for (const el of [...beats, ...keys]) el.classList.remove("now");
  message();
  drawBeats();
}

async function fetchSprite(tone) {
  const response = await fetch("audio/" + tone + ".mp3");
  if (!response.ok) throw new Error("Unavailable instrument");
  return context.decodeAudioData(await response.arrayBuffer());
}

function getSprite(tone) {
  if (!sprites.has(tone)) {
    const audio = fetchSprite(tone).catch(error => {
      sprites.delete(tone);
      throw error;
    });
    sprites.set(tone, audio);
  }
  return sprites.get(tone);
}

function later(delay, fn) {
  const timer = setTimeout(() => { timers.delete(timer); fn(); }, delay);
  timers.add(timer);
}

// Web Audio schedules sound. Timers only animate the visible keys.
async function perform(part, wholeBar) {
  pauseSong();
  stopKeys();
  const id = requestId;
  running = wholeBar;
  drawBeats();
  if (!wholeBar) keys[part[0]].classList.add("now");
  try {
    context ??= new AudioContext();
    later(300, () => message(["正在准备琴声…", "Loading the instrument…"]));
    const [, buffer] = await Promise.all([context.resume(), getSprite(voice)]);
    if (id !== requestId) return;
    for (const timer of timers) clearTimeout(timer);
    timers.clear();
    message();
    const start = context.currentTime + .015;
    const interval = .60;
    part.forEach((note, i) => {
      if (note !== null) {
        const source = context.createBufferSource();
        source.buffer = buffer;
        source.connect(context.destination);
        sources.add(source);
        source.onended = () => sources.delete(source);
        source.start(start + interval * i, note * 2, 1.65);
      }
      later(interval * i * 1000, () => {
        if (wholeBar) beats[i].classList.add("now");
        if (note !== null) keys[note].classList.add("now");
      });
      later(interval * (i + .86) * 1000, () => {
        beats[i].classList.remove("now");
        if (note !== null) keys[note].classList.remove("now");
      });
    });
    later(part.length * interval * 1000, () => { running = false; drawBeats(); });
  } catch {
    if (id !== requestId) return;
    stopKeys();
    message(["琴声暂时无法加载，请检查网络后重试。", "Couldn’t load the instrument. Check your connection and try again."]);
  }
}

function changeNote(i) {
  bar[selected] = i;
  perform([i], false);
}

phraseButton.onclick = () => running ? stopKeys() : perform(bar.slice(), true);
one("#resetBar").onclick = () => {
  selected = 2;
  bar.splice(0, 4, ...firstBar);
  stopKeys();
};
all("[data-voice]").forEach(button => {
  button.onclick = () => {
    const replay = running;
    voice = button.dataset.voice;
    all("[data-voice]").forEach(el => press(el, button === el));
    if (replay) perform(bar.slice(), true);
    else perform([bar[selected] ?? 0], false);
  };
});
document.addEventListener("keydown", event => {
  if (event.repeat || event.ctrlKey || event.metaKey || event.altKey ||
      event.isComposing || event.target.matches("input, textarea, select, [contenteditable]") ||
      one("#photo").open || !/^Key[A-Z]$/.test(event.code)) return;
  const rect = one("#keys").getBoundingClientRect();
  if (rect.top < 0 || rect.bottom > innerHeight) return;
  const index = shortcuts.indexOf(event.code.slice(3));
  if (index !== -1) {
    event.preventDefault();
    changeNote(index);
  }
});
window.addEventListener("pagehide", () => { pauseSong(); stopKeys(); });

// A shared figure sits beside the list on a wide display, inside the open
// chapter on a phone. Keep the same DOM node when crossing the breakpoint.
const chapters = all(".chapter h3 button");
const frame = one("#frame");
const screen = one("#screen");
const modal = one("#photo");
const narrow = matchMedia("(max-width:740px)");
let chapter = chapters[0];

function displayChapter() {
  const detail = document.getElementById(chapter.getAttribute("aria-controls"));
  if (narrow.matches) detail.append(frame);
  else one(".walk").append(frame);
  screen.src = "assets/" + chapter.dataset.image + ".webp";
  screen.alt = t(chapter.dataset.desc, chapter.dataset.english);
  one("#photoTitle").textContent = screen.alt;
}

for (const button of chapters) {
  button.onclick = () => {
    chapter = button;
    for (const entry of chapters) {
      entry.setAttribute("aria-expanded", entry === chapter);
      document.getElementById(entry.getAttribute("aria-controls")).hidden = entry !== chapter;
    }
    displayChapter();
    if (narrow.matches && chapter.getBoundingClientRect().top < 0) {
      chapter.scrollIntoView({block:"start", behavior:"instant"});
    }
  };
}
narrow.addEventListener("change", displayChapter);
one("#zoom").onclick = () => {
  const photo = one("#photo img");
  photo.src = screen.src;
  photo.alt = screen.alt;
  modal.showModal();
  one(".enlarged").scrollTo(0, 0);
};
one("#dismiss").onclick = () => modal.close();
modal.onclick = event => { if (event.target === modal) modal.close(); };

// The compact navigation uses the desktop anchors, including the localized guide.
const navButton = one("#nav-toggle");
const nav = one("#main-nav");
function menuState(open) {
  navButton.setAttribute("aria-expanded", String(open));
  label(navButton, open ? t("关闭菜单", "Close menu") : t("打开菜单", "Open menu"));
}
navButton.onclick = () => menuState(navButton.getAttribute("aria-expanded") !== "true");
document.addEventListener("click", event => {
  if (!navButton.contains(event.target)) menuState(false);
});
document.addEventListener("focusin", event => {
  if (!nav.contains(event.target) && !navButton.contains(event.target)) menuState(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && navButton.getAttribute("aria-expanded") === "true") {
    menuState(false);
    navButton.focus();
  }
});
matchMedia("(max-width:930px)").addEventListener("change", () => menuState(false));

// Search both languages without throwing away the reader's place or folding preference.
const lookup = one("#lookup");
const more = one("#advanced-index");
const extraChapters = one("#advanced");
const rows = all("#features .feature").map(row => ({
  row,
  terms: allTerms(row)
}));
function allTerms(row) {
  return Array.from(row.querySelectorAll("[data-en]"))
    .map(el => [el.textContent, el.dataset.en].join(" ")).join(" ").toLowerCase();
}
let beforeSearch = false;
let searching = false;
function findFeatures() {
  const query = lookup.value.trim().toLowerCase();
  if (!searching && query) beforeSearch = more.open;
  const words = query.split(/\s+/);
  let count = 0;
  for (const {row,terms} of rows) {
    row.hidden = !words.every(word => terms.includes(word));
    if (!row.hidden) count++;
  }
  for (const group of all(".feature-family, #advanced-index")) {
    group.hidden = !group.querySelector(".feature:not([hidden])");
  }
  if (query) more.open = !more.hidden;
  else if (searching) more.open = beforeSearch;
  searching = !!query;
  one("#matches").textContent = !query ? "" : count
    ? t("找到 " + count + " 项", count + (count === 1 ? " result" : " results"))
    : t("未找到。试试「录音」或「混响」。", "No results. Try “record” or “reverb”.");
}
lookup.oninput = findFeatures;
extraChapters.ontoggle = () => {
  if (!extraChapters.open && extraChapters.contains(chapter)) chapters[0].click();
};
for (const link of all("[data-jump]")) {
  link.onclick = event => {
    event.preventDefault();
    extraChapters.open = true;
    const item = chapters.find(button => button.dataset.image === link.dataset.jump);
    item.click();
    item.focus({preventScroll:true});
    item.scrollIntoView({block:"center"});
  };
}

function translate() {
  document.documentElement.lang = t("zh-CN", "en");
  document.title = "Bandroom Studio · " + t("同一首卡农，换支乐队", "One canon, two ensembles");
  one("#lang span").textContent = t("EN", "中文");
  label(one("#lang"), t("Switch to English", "切换到中文"));
  for (const [element, zh, en] of bilingual) element.textContent = t(zh, en);
  for (const [image, zh, en] of translatedArt) image.alt = t(zh, en);
  for (const link of all(".guide")) {
    link.href = "https://github.com/budlion/bandroom-studio/blob/v3.0.0/docs/" +
      t("Getting-Started.zh-CN.md", "Studio-Guide.md");
  }
  menuState(false);
  label(nav, t("页面导航", "Site navigation"));
  label(lookup, t("查找功能", "Find features"));
  lookup.placeholder = t("查找功能，例如「混响」", "Search features, e.g. reverb");
  findFeatures();
  label(seek, t("播放进度", "Seek"));
  label(one("#dismiss"), t("关闭", "Close"));
  drawTrack();
  drawBeats();
  message(audioMessage);
  displayChapter();
}

one("#lang").onclick = () => {
  english = !english;
  const lang = english ? "en" : "zh";
  try { localStorage.setItem("bandroom.language", lang); } catch { /* optional */ }
  const url = new URL(location.href);
  url.searchParams.set("lang", lang);
  history.replaceState(null, "", url);
  translate();
};
translate();
