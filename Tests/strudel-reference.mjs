// Optional reference comparison for the trusted Canon fixture only.
// Run from a checkout with BR pointing to the built Bandroom CLI launcher.
//
// work=$(mktemp -d)
// "$BR" studio --from Examples/Canon.strudel --only project --out "$work/import"
// "$BR" studio --from "$work/import/project.json" --only strudel --out "$work/export"
// cp Tests/strudel-reference.mjs "$work/"
// npm install --prefix "$work" --ignore-scripts --no-save --no-package-lock @strudel/core@1.3.0 @strudel/mini@1.3.0 acorn@8.19.2
// node "$work/strudel-reference.mjs" Examples/Canon.strudel "$work/export/notes.strudel" "$work/import/project.json"
//
// Strudel packages are development references. No app code or bundled JS is loaded.
import assert from "node:assert/strict";
import { readFileSync, statSync } from "node:fs";
import { parse } from "acorn";
import { note, noteToMidi, stack } from "@strudel/core";
import { mini } from "@strudel/mini";

const cycles = 8;
const beatsPerCycle = 4;
const cpm = 24;
const voices = new Map([["piano", 0], ["gm_cello", 11], ["gm_violin", 9]]);
const counts = new Map([[0, 32], [11, 8], [9, 16]]);

function read(file) {
  assert(statSync(file).size <= 128 * 1024, "Expected the small Canon fixture");
  return readFileSync(file, "utf8");
}

function singleLiteral(call) {
  assert.equal(call.arguments.length, 1, "Expected one argument");
  const [arg] = call.arguments;
  assert.equal(arg.type, "Literal", "Only literal arguments are accepted");
  return arg.value;
}

// Construct patterns directly. Never evaluate the file or resolve a method by user input.
function pattern(expr, depth = 0) {
  assert(depth <= 8 && expr.type === "CallExpression" && !expr.optional, "Unexpected expression");
  const fn = expr.callee;
  if (fn.type === "Identifier") {
    if (fn.name === "stack") {
      const args = expr.arguments;
      assert(depth === 0 ? args.length === 3 : depth === 2 && args.length <= 32 && args.length > 0,
        "Unexpected stack structure");
      return stack(...args.map(arg => pattern(arg, depth + 1)));
    }
    assert.equal(fn.name, "note", "Only stack and note can construct a pattern");
    const pitch = singleLiteral(expr);
    if (typeof pitch === "number") {
      assert(Number.isInteger(pitch) && pitch >= 0 && pitch <= 127, "Invalid MIDI note");
      return note(pitch);
    }
    assert(typeof pitch === "string" && pitch.length <= 256 &&
      /^<[a-g0-9#~ \[\]]+>$/.test(pitch), "Unsupported Canon mini-notation");
    return note(mini(pitch));
  }
  assert(fn.type === "MemberExpression" && !fn.computed && !fn.optional &&
    fn.property.type === "Identifier", "Only direct calls are accepted");
  const value = singleLiteral(expr);
  const base = pattern(fn.object, depth + 1);
  switch (fn.property.name) {
    case "s":
      assert(voices.has(value), "Unknown instrument");
      return base.s(value);
    case "velocity":
      assert(Number.isFinite(value) && value > 0 && value <= 1, "Invalid velocity");
      return base.velocity(value);
    case "slow":
      assert.equal(value, cycles, "The exported cycle period changed");
      return base.slow(value);
    case "late":
      assert(Number.isFinite(value) && value >= 0 && value < cycles, "Invalid offset");
      return base.late(value);
    case "clip":
      assert(Number.isFinite(value) && value > 0 && value <= 1, "Invalid gate");
      return base.clip(value);
    default:
      throw new Error("Unsupported Strudel operation");
  }
}

function reference(source) {
  assert(/^\/\/ Bandroom cycles 8\s*$/m.test(source), "Expected eight cycles");
  const { body } = parse(source, { ecmaVersion: 2022, sourceType: "script" });
  assert(body.length === 2 && body.every(s => s.type === "ExpressionStatement"),
    "Expected setcpm followed by one stack");
  const [tempo, music] = body.map(s => s.expression);
  assert(tempo.type === "CallExpression" && tempo.callee.type === "Identifier" &&
    tempo.callee.name === "setcpm", "Expected setcpm");
  assert.equal(singleLiteral(tempo), cpm, "Unexpected tempo");
  assert(music.type === "CallExpression" && music.callee.type === "Identifier" &&
    music.callee.name === "stack", "Expected a stack of three parts");
  return pattern(music).queryArc(0, cycles).filter(h => h.hasOnset()).map(h => {
    const { note: pitch, velocity, clip = 1, s } = h.value;
    const begin = +h.whole.begin;
    // Clip sets the gate relative to the entire event, including split query spans.
    return {
      instrument: voices.get(s),
      pitch: typeof pitch === "number" ? pitch : noteToMidi(pitch),
      start: begin * beatsPerCycle,
      duration: (+h.whole.end - begin) * clip * beatsPerCycle,
      velocity: Math.round(127 * velocity),
    };
  });
}

function order(a, b) {
  return a.instrument - b.instrument || a.start - b.start || a.pitch - b.pitch ||
    a.duration - b.duration || a.velocity - b.velocity;
}

function compare(path, expected) {
  const actual = reference(read(path)).sort(order);
  assert.equal(actual.length, expected.length, path + " onset count");
  let maxError = 0;
  for (const [index, event] of actual.entries()) {
    const target = expected[index];
    for (const field of ["instrument", "pitch", "velocity"]) {
      assert.equal(event[field], target[field], path + " note " + index + " " + field);
    }
    for (const field of ["start", "duration"]) {
      const error = Math.abs(event[field] - target[field]);
      assert(error < 1e-9, path + " note " + index + " " + field + " differs by " + error + " beats");
      maxError = Math.max(maxError, error);
    }
  }
  console.log("PASS", path, actual.length, "onsets, pitch/velocity/voice exact, max beat error", maxError);
}

const args = process.argv.slice(2);
assert.equal(args.length, 3, "Usage: node strudel-reference.mjs Canon.strudel notes.strudel project.json");
const [original, exported, projectFile] = args;
const project = JSON.parse(read(projectFile));
assert.equal(project.bars.length, cycles);
assert(project.bars.every(bar => bar.n === 4 && bar.d === 4 && bar.bpm === cpm * beatsPerCycle &&
  bar.endBPM === bar.bpm), "Expected constant 96 BPM in 4/4");
assert.equal(project.parts.length, counts.size);
assert.deepEqual(new Map(project.parts.map(p => [p.instrument, p.notes.length])), counts);
const score = project.parts.flatMap(part =>
  part.notes.map(event => ({ ...event, instrument: part.instrument }))).sort(order);
assert.equal(score.length, 56);
compare(original, score);
compare(exported, score);
