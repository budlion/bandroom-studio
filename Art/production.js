// Beats are quarter notes, positions & track indices are zero based.
function uuid() {
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g,c=>{
    const r=Math.floor(Math.random()*16);
    return (c==="x"?r:(r&3)|8).toString(16);
  }).toUpperCase();
}
function copy3(v){return JSON.parse(JSON.stringify(v))}
// Keep the same half-open bar ranges and overlap rules as Opus.editBars.
function editBars3(tracks,firstBar,count,grid,destination,copies){
  if(!Array.isArray(tracks)||!tracks.length||new Set(tracks).size!==tracks.length||
     tracks.some(i=>studio.part(i).instrument===4))throw Error("Select instrument tracks");
  const n=score.bars.length;
  if(!Number.isInteger(firstBar)||firstBar<0||!Number.isInteger(count)||count<1||
     count>n-firstBar)throw Error("Invalid bar range");
  const starts=[0];
  for(const bar of score.bars)starts.push(starts[starts.length-1]+bar.n*4/bar.d);
  const start=starts[firstBar],end=starts[firstBar+count],offsets=[];
  if(grid!==null){
    if(![1,2,3,4,6,8,12,16].includes(grid))throw Error("Invalid grid");
  }else{
    if(!Number.isInteger(destination)||destination<0||!Number.isInteger(copies)||copies<1||
       copies>(n-destination)/count||(destination<firstBar+count&&destination+copies*count>firstBar))
      throw Error("Choose a separate destination within the score");
    for(let i=0;i<copies;i++){
      const b=destination+i*count;
      if(starts[b+count]-starts[b]!==end-start)throw Error("Unequal phrase lengths");
      offsets.push(starts[b]-start);
    }
  }
  const available=100000-score.parts.reduce((sum,p)=>sum+p.notes.length,0);
  const pending=[];
  let changed=0;
  for(const i of tracks){
    const part=studio.part(i),notes=part.notes.slice(),edited=new Set();
    for(const [index,note] of part.notes.entries()){
      if(note.start<start||note.start>=end||note.start+note.duration>end+1e-9)continue;
      if(grid!==null){
        let lo=firstBar,hi=firstBar+count;
        while(hi-lo>1){
          const mid=(lo+hi)>>1;
          if(starts[mid]<=note.start)lo=mid;else hi=mid;
        }
        const base=starts[lo],q=base+Math.round((note.start-base)*grid)/grid;
        if(q>=end||q+note.duration>end+1e-9)throw Error("Quantized note leaves selection");
        if(Math.abs(q-note.start)>1e-9){
          notes[index]={...note,start:q};
          edited.add(notes[index]);
        }
      }else{
        if(offsets.length>available-changed-edited.size)throw Error("Note limit reached");
        for(const offset of offsets){
          const copy={...note,id:uuid(),start:note.start+offset};
          notes.push(copy);
          edited.add(copy);
        }
      }
    }
    if(!edited.size)continue;
    const active=new Map(),moved=new Map();
    for(const note of notes.slice().sort((a,b)=>a.start-b.start)){
      const key=note.pitch,touched=edited.has(note),stop=note.start+note.duration;
      if((touched?active:moved).get(key)>note.start+1e-9)
        throw Error("Overlapping pitch "+key+" on track "+i);
      active.set(key,Math.max(active.get(key)||0,stop));
      if(touched)moved.set(key,stop);
    }
    pending.push([part,notes]);
    changed+=edited.size;
  }
  for(const [part,notes] of pending)part.notes=notes;
  return changed;
}
const studio={
  part(i){ if (!Number.isInteger(i)||!score.parts[i]) throw Error("Unknown track "+i); return score.parts[i]; },
  add(t,name){
    if(typeof t==="string") t=catalog.findIndex(x=>x.zh===t||x.en===t);
    if (!catalog[t]) throw Error("Unknown instrument");
    const p=copy3(defaultPart);
    Object.assign(p,{id:uuid(),name:name||catalog[t].zh,instrument:t});
    return score.parts.push(p)-1;
  },
  clone(i,name){
    const p=copy3(this.part(i));
    p.id=uuid();p.name=name||p.name+" II";p.solo=false;
    for(const n of p.notes.concat(p.clips)) n.id=uuid();
    return score.parts.push(p)-1;
  },
  note(i,pitch,start,duration,velocity=88,style="normal",bend=0){
    if(Array.isArray(pitch))return pitch.map(n=>this.note(i,n,start,duration,velocity,style,bend));
    const n={id:uuid(),pitch,start,duration,velocity,style,bend,lag:0};
    this.part(i).notes.push(n);
    return n;
  },
  curve(i,key,points,shape="linear"){
    this.part(i).curves[key]=points.map(([beat,value,type])=>({beat,value,shape:type||shape})).sort((a,b)=>a.beat-b.beat);
  },
  bar(i,bpm,endBPM=bpm,n=4,d=4,label=""){
    if(!Number.isInteger(i)||i<0||i>=512)throw Error("Invalid bar");
    while(score.bars.length<=i){
      const next=copy3(score.bars[score.bars.length-1]||{n:4,d:4,bpm:96,endBPM:96,label:""});
      delete next.keySignature;
      score.bars.push(next);
    }
    score.bars[i]={...score.bars[i],bpm,endBPM,n,d,label};
  },
  keySignature(bar,fifths,mode="major"){
    if(!Number.isInteger(bar)||!score.bars[bar])throw Error("Invalid bar");
    if(fifths===null){delete score.bars[bar].keySignature;return;}
    if(!Number.isInteger(fifths)||fifths< -7||fifths>7||!["major","minor"].includes(mode))
      throw Error("Invalid key signature");
    score.bars[bar].keySignature={fifths,mode};
  },
  quantizeBars(tracks,firstBar,count,grid=4){
    if(grid===null)throw Error("Invalid grid");
    return editBars3(tracks,firstBar,count,grid);
  },
  repeatBars(tracks,firstBar,count,destination,copies=1){
    return editBars3(tracks,firstBar,count,null,destination,copies);
  },
  tempoRamp(firstBar,count,bpm,endBPM){
    if(!Number.isInteger(firstBar)||firstBar<0||!Number.isInteger(count)||count<1||
       count>score.bars.length-firstBar)throw Error("Invalid tempo ramp range");
    if(![bpm,endBPM].every(rate=>Number.isFinite(rate)&&rate>=20&&rate<=320))
      throw Error("Tempo must be between 20 and 320 BPM");
    const bars=score.bars.slice(firstBar,firstBar+count);
    let total=0;
    for(const {n,d} of bars){
      if(!Number.isInteger(n)||n<1||n>32||![1,2,4,8,16].includes(d))throw Error("Invalid meter");
      total+=n*4/d;
    }
    let elapsed=0,current=bpm;
    for(const bar of bars){
      elapsed+=bar.n*4/bar.d;
      bar.bpm=current;
      current=elapsed===total?endBPM:bpm+(endBPM-bpm)*(elapsed/total);
      bar.endBPM=current;
    }
  },
  at(i,offset=0){return score.bars.slice(0,i).reduce((q,x)=>q+x.n*4/x.d,offset)},
  rig(i,index,beat){
    const p=this.part(i), rig=copy3(presets[index]);
    if(beat===undefined)p.rig=rig;
    else p.rigCues=p.rigCues.filter(c=>c.beat!==beat).concat({beat,rig}).sort((a,b)=>a.beat-b.beat);
    return rig;
  },
  room(i,index){return score.halls[i]=copy3(rooms[index])},
  mix(i,values){Object.assign(this.part(i),values)},
  transpose(i,steps,start=0,end=Infinity){
    for(const n of this.part(i).notes) if(n.start>=start && n.start<end)n.pitch+=steps;
  }
};
