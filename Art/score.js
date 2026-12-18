// Bandroom script API. All positions are zero-based sixteenths except for
// bar numbers in abc(), section(), loop(), and harmony(), which start at 1.
// The host provides song, catalog, presets, uuid(), and the abcjs library.
var band = (function () {
  "use strict";
  const maxBars = 128, maxNotes = 16384, steps = 16;
  const maxSteps = steps * maxBars;
  const pedals = "gate compressor wah overdrive distortion fuzz amp eq chorus flanger tremolo delay reverb".split(" ");
  const pianos = [
    ["concert", "Concert Grand", "古典三角钢琴"], ["bright", "Bright Grand", "现代明亮钢琴"],
    ["studio", "Studio Grand", "录音室钢琴"], ["upright", "Upright", "立式钢琴"],
    ["felt", "Felt Piano", "柔音钢琴"], ["honky", "Honky-tonk", "酒吧钢琴"],
    ["tines", "Tine Piano", "电钢琴 · 簧片"], ["fm", "Bell Piano", "电钢琴 · 钟声"],
    ["harpsichord", "Harpsichord", "羽管键琴"], ["clav", "Clavinet", "击弦古钢琴"]
  ];
  const roots = {C:0,D:2,E:4,F:5,G:7,A:9,B:11};
  const intervals = {
    "":[0,4,7], maj:[0,4,7], m:[0,3,7], min:[0,3,7], "5":[0,7],
    dim:[0,3,6], aug:[0,4,8], sus2:[0,2,7], sus4:[0,5,7],
    "6":[0,4,7,9], m6:[0,3,7,9], "7":[0,4,7,10], maj7:[0,4,7,11],
    m7:[0,3,7,10], dim7:[0,3,6,9], m7b5:[0,3,6,10], add9:[0,4,7,14],
    "9":[0,4,7,10,14], m9:[0,3,7,10,14], maj9:[0,4,7,11,14]
  };
  const drums = {35:0,36:0,37:9,38:1,40:1,41:7,42:2,43:7,44:10,45:3,
                 46:5,47:3,48:6,49:4,50:6,51:8,53:8,57:4,59:8};

  function check(ok, message) {
    if (!ok) throw new Error(message);
  }
  function number(x, lo, hi, name) {
    check(Number.isFinite(x) && x >= lo && x <= hi, name+" 应在 "+lo+" 至 "+hi+" 之间");
    return x;
  }
  function integer(x, lo, hi, name) {
    check(Number.isInteger(x), name+" 应为整数");
    return number(x, lo, hi, name);
  }
  function flag(x, name) {
    check(typeof x === "boolean", name+" 应为 true 或 false");
    return x;
  }
  function label(x) {
    check(typeof x === "string", "标题或标记应为文本");
    return x.trim();
  }
  function part(t) {
    let token = typeof t === "string" ? t.trim().toLowerCase() : t;
    const entry = catalog.find(p => p.id === token || String(p.id) === token ||
      p.zh === token || p.en.toLowerCase() === token);
    check(entry, "找不到乐器 "+t);
    return entry;
  }
  function enable(p) {
    if (p.id < 5) return;
    if (song.extraTracks.indexOf(p.id) < 0) song.extraTracks.push(p.id);
    while (song.volume.length < catalog.length) song.volume.push(0.86);
    while (song.mute.length < catalog.length) song.mute.push(false);
    while (song.solo.length < catalog.length) song.solo.push(false);
  }

  function pitch(x) {
    if (typeof x === "number") return integer(x, 0, 127, "MIDI 音高");
    const m = /^([A-Ga-g])([#♯b♭]?)(-?\d+)$/.exec(label(x));
    check(m, "请使用 MIDI 编号或 C4、F#4、Bb3 这样的音名");
    const alter = !m[2] ? 0 : /[#♯]/.test(m[2]) ? 1 : -1;
    return integer(12*(Number(m[3])+1)+roots[m[1].toUpperCase()]+alter, 0, 127, "MIDI 音高");
  }
  function chordNotes(value) {
    if (Array.isArray(value)) {
      check(value.length >= 1 && value.length <= 128, "和弦应包含 1 到 128 个音符");
      return value.map(pitch);
    }
    const m = /^([A-Ga-g][#♯b♭]?)([^@]*)(?:@(-?\d+))?$/.exec(label(value));
    check(m && Array.isArray(intervals[m[2]]), "和弦格式应为 Am、Cmaj7@3 或音高数组");
    const base = pitch(m[1] + (m[3] === undefined ? "4" : m[3]));
    return intervals[m[2]].map(i => base+i);
  }
  function validKey(p, n) {
    check(p.id !== 4, "人声轨仅支持原声录音");
    return integer(n, p.low, p.high, p.zh+" 音高");
  }

  // Stage all changes made by a compound operation before editing the song.
  function stage(pending, p, n, s, d, v, lag) {
    check(song.events.length + pending.length < maxNotes, "全曲最多可写入 16384 个音符");
    validKey(p, n);
    integer(s, 0, maxSteps-1, "音符起点");
    integer(d, 1, maxSteps-s, "音符时值");
    integer(v, 1, 127, "力度");
    number(lag, 0, 0.3, "延后秒数");
    pending.push({id:uuid(), t:p.id, n, s, d, v, lag});
  }
  function commit(pending, parts, length) {
    for (const e of pending) length = Math.max(length, e.s + e.d);
    const count = Math.ceil(length/steps);
    if (count > song.chords.length) bars(count);
    parts.forEach(enable);
    for (const e of pending) song.events.push(e);
    return api;
  }
  function bars(count) {
    integer(count, 1, maxBars, "小节数");
    while (song.chords.length < count) song.chords.push("");
    if (count < song.chords.length) {
      const end = count*steps;
      song.chords.length = count;
      song.halls = song.halls.filter(x => x.bar < count);
      song.scenes = song.scenes.filter(x => x.step < end);
      song.events = song.events.filter(e => e.s < end);
      song.events.forEach(e => { e.d = Math.min(e.d, end-e.s); });
      while (song.markers[song.markers.length-1] >= count) {
        song.markers.pop();
        song.sections.pop();
      }
      if (song.lo >= count) song.loop = false;
      song.hi = Math.min(song.hi, count-1);
      song.lo = Math.min(song.lo, song.hi);
    }
    return api;
  }
  function note(t, key, s, d, v=96, lag=0) {
    const p = part(t), pending = [];
    stage(pending, p, pitch(key), s, d, v, lag);
    return commit(pending, [p], 0);
  }
  function chord(t, keys, s, d, v=96, lag=0) {
    const p = part(t), pending = [];
    for (const n of chordNotes(keys)) stage(pending, p, n, s, d, v, lag);
    return commit(pending, [p], 0);
  }

  // Each item advances by step unless it supplies its own duration d.
  // transpose can be a number or a repeating list of semitone offsets.
  function pattern(t, items, options={}) {
    check(Array.isArray(items) && items.length, "pattern 的第二个参数应为非空数组");
    const {start=0, step=4, repeat=1, transpose=0, velocity=96, lag=0} = options;
    integer(start, 0, maxSteps-1, "音型起点");
    integer(step, 1, maxSteps, "步长");
    integer(repeat, 1, maxSteps, "重复次数");
    integer(velocity, 1, 127, "力度");
    number(lag, 0, 0.3, "延后秒数");
    const offsets = Array.isArray(transpose) ? transpose : [transpose];
    check(offsets.length, "移调列表不能为空");
    offsets.forEach(x => integer(x, -127, 127, "移调半音数"));
    const p = part(t), pending = [];
    let s = start;
    for (let r=0; r<repeat; ++r) {
      const delta = offsets[r%offsets.length];
      for (const item of items) {
        const obj = item && typeof item === "object" && !Array.isArray(item) ? item : {pitch:item};
        const {pitch:key, d=step, v=velocity, lag:shift=lag} = obj;
        integer(d, 1, maxSteps-s, "音型时值");
        if (key !== null && key !== "-" && key !== "z") {
          const ns = Array.isArray(key) ? chordNotes(key) : [pitch(key)];
          for (const n of ns) stage(pending, p, n+delta, s, d, v, shift);
        }
        s += d;
      }
    }
    return commit(pending, [p], s);
  }

  function abc(text, tracks=[0], startBar=1) {
    integer(startBar, 1, maxBars, "起始小节");
    check(label(text).length > 0, "ABC 乐谱为空");
    const tunes = ABCJS.parseOnly(text);
    check(tunes.length === 1, "一次请导入一首 ABC 乐谱");
    const tune = tunes[0];
    if (tune.warnings && tune.warnings.length)
      throw new Error("ABC "+String(tune.warnings[0]).replace(/<[^>]*>/g,""));
    const score = tune.setUpAudio({chordsOff:true});
    const parts = (Array.isArray(tracks) ? tracks : [tracks]).map(part);
    check(parts.length === 1 || parts.length === score.tracks.length,
          "请指定一个合并轨道，或依次指定 "+score.tracks.length+" 个声部");
    // ABC uses whole-note times. Convert compound beats to the project's
    // quarter-note BPM. Keep the project tempo when no Q: header is present.
    const beat = typeof tune.getBeatLength === "function" ? tune.getBeatLength() : 0.25;
    const bpm = tune.metaText && !tune.metaText.tempo ? song.bpm : Math.round(tune.getBpm()*beat*4);
    integer(bpm, 50, 210, "ABC 速度");
    const offset = (startBar-1)*steps, pending = [];
    let end = offset + Math.round(number(score.totalDuration || 0, 0, maxBars, "ABC 时长")*steps);
    score.tracks.forEach((voice, index) => {
      const p = parts.length === 1 ? parts[0] : parts[index];
      for (const e of voice) {
        if (e.cmd !== "note" || e.volume === 0) continue;
        const at = number(e.start, 0, maxBars, "ABC 起点")*steps;
        const duration = number(e.duration, 0, maxBars, "ABC 时值")*steps;
        check(duration > 0, "ABC 音符时值必须大于 0");
        // Round absolute boundaries independently so tuplets do not drift.
        const s = Math.round(at), d = Math.max(1, Math.round(at+duration)-s);
        const n = p.id === 3 ? drums[e.pitch] : e.pitch;
        if (p.id === 3) check(n !== undefined, "鼓组不支持 MIDI 鼓键 "+e.pitch);
        const v = e.volume === undefined ? 96 : Math.max(1, Math.min(127, Math.round(e.volume)));
        stage(pending, p, n, offset+s, d, v, 0);
      }
    });
    check(pending.length || end > offset, "ABC 乐谱中没有音符或休止符");
    commit(pending, parts, end);
    song.bpm = bpm;
    return api;
  }

  function track(t, volume, mute, solo) {
    const p = part(t);
    if (volume !== undefined) number(volume, 0, 1, "音量");
    if (mute !== undefined) flag(mute, "静音");
    if (solo !== undefined) flag(solo, "独奏");
    enable(p);
    if (volume !== undefined) song.volume[p.id] = volume;
    if (mute !== undefined) song.mute[p.id] = mute;
    if (solo !== undefined) song.solo[p.id] = solo;
    return api;
  }
  function clear(t) {
    if (t === undefined) song.events = [];
    else {
      const id = part(t).id;
      song.events = song.events.filter(e => e.t !== id);
    }
    return api;
  }
  function transpose(t, delta) {
    const p = part(t);
    integer(delta, -127, 127, "移调半音数");
    check(p.id !== 3 && p.id !== 4, "鼓组和人声不支持移调");
    const notes = song.events.filter(e => e.t === p.id);
    notes.forEach(e => validKey(p, e.n+delta));
    notes.forEach(e => {
      e.n += delta;
      if (e.fret !== undefined) {
        if (e.fret+delta >= 0 && e.fret+delta <= 24) e.fret += delta;
        else { delete e.fret; delete e.string; }
      }
    });
    return api;
  }
  function piano(name) {
    const key = label(name).toLowerCase();
    const preset = pianos.find(row => row.some(x => x.toLowerCase() === key));
    check(preset, "未知钢琴音色 "+name);
    song.piano = preset[0];
    return api;
  }
  function rig(index) {
    integer(index, 0, presets.length-1, "吉他预设编号");
    song.rig = JSON.parse(JSON.stringify(presets[index]));
    return api;
  }
  function pedal(kind, values, on=true) {
    const key = label(kind).toLowerCase();
    check(pedals.indexOf(key) >= 0, "未知效果器 "+kind);
    check(Array.isArray(values) && values.length === 3, "每个效果器需要三个参数");
    for (const x of values) number(x, 0, 1, "效果器参数");
    check(song.rig.pedals.length < 12, "效果链最多支持 12 块踏板");
    const id=uuid();
    song.rig.pedals.push({id, kind:key, values:values.slice(), on:flag(on,"踏板开关")});
    if(song.rig.links){
      const last=song.rig.links.find(link=>link.to==="out");
      if(last){last.to=id;song.rig.links.push({from:id,to:"out"});}
    }
    return api;
  }
  function loop(first, last, on=true) {
    integer(first, 1, song.chords.length, "循环起始小节");
    integer(last, first, song.chords.length, "循环结束小节");
    song.loop = flag(on, "循环开关");
    song.lo = first-1;
    song.hi = last-1;
    return api;
  }
  function section(bar, name) {
    const index = integer(bar, 1, song.chords.length, "段落起始小节")-1;
    const text = label(name);
    check(text.length, "段落名称不能为空");
    const i = song.markers.findIndex(x => x >= index);
    if (i < 0) { song.markers.push(index); song.sections.push(text); }
    else if (song.markers[i] === index) song.sections[i] = text;
    else { song.markers.splice(i, 0, index); song.sections.splice(i, 0, text); }
    return api;
  }
  function routing(edges) {
    const id = x => x === "in" || x === "out" ? x :
        song.rig.pedals[integer(x,0,song.rig.pedals.length-1,"踏板序号")].id.toUpperCase();
    song.rig.positions = {};
    if(edges === null) delete song.rig.links;
    else {
      check(Array.isArray(edges) && edges.length<=91,"连线数量超出范围");
      song.rig.links=edges.map(pair=>({
        from:id(pair[0]),to:id(pair[1]),
        gainDB:pair[2]===undefined?undefined:number(pair[2],-60,12,"连线增益"),
        mute:pair[3]===undefined?undefined:flag(pair[3],"连线静音")
      }));
    }
    return api;
  }
  function scene(bar, step, name) {
    const s=(integer(bar,1,song.chords.length,"小节")-1)*16+integer(step,0,15,"格");
    song.scenes=song.scenes.filter(x=>x.step!==s);
    if(name!==null){
      check(song.scenes.length<128,"场景过多");
      song.scenes.push({id:uuid(),name:label(name),step:s,rig:JSON.parse(JSON.stringify(song.rig))});
      song.scenes.sort((a,b)=>a.step-b.step);
    }
    song.automation=true;
    return api;
  }
  function room(preset=2, params={}) {
    const value = {...rooms[integer(preset,0,rooms.length-1,"混响预设")]};
    for(const k of Object.keys(params)){
      check(["enabled","mix","decay","damping","predelay"].includes(k),"未知混响参数 "+k);
      value[k]= k==="enabled" ? flag(params[k],k) : number(params[k],0,1,k);
    }
    song.reverb=value;
    return api;
  }
  function send(t,x){
    const p=part(t); enable(p);
    const tone=song.tones[p.id] || [0.75,0.5,0.5,0.15];
    tone[3]=number(x,0,1,"混响发送量");
    song.tones[p.id]=tone;
    return api;
  }
  function space(bar,name){
    const pos=integer(bar,1,song.chords.length,"混响场景小节")-1;
    song.halls=song.halls.filter(x=>x.bar!==pos);
    if(name!==null){
      const sends={};
      for(const t of [0,1,2,3,4,...song.extraTracks]){
        sends[t]=song.tones[t] ? song.tones[t][3] : 0.15;
      }
      song.halls.push({id:uuid(),name:label(name),bar:pos,hall:{...song.reverb},sends});
      song.halls.sort((a,b)=>a.bar-b.bar);
    }
    song.reverbAutomation=true;
    return api;
  }
  function pan(t,x){
    const p=part(t); enable(p);
    if(number(x,-1,1,"立体声像")===0)delete song.pan[p.id];
    else song.pan[p.id]=x;
    return api;
  }
  const api = { pan,room,send,space,routing,scene,
    bars, note, chord, pattern, abc, track, clear, transpose, piano, rig, pedal, loop, section,
    title(name) { song.title = label(name); return api; },
    tempo(bpm) { song.bpm = integer(bpm, 50, 210, "速度"); return api; },
    harmony(bar, name) {
      song.chords[integer(bar, 1, song.chords.length, "和弦所在小节")-1] = label(name);
      return api;
    }
  };
  return api;
})();
