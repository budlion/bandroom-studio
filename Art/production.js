// Beats are quarter notes, positions & track indices are zero based.
function uuid() {
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g,c=>{
    const r=Math.floor(Math.random()*16);
    return (c==="x"?r:(r&3)|8).toString(16);
  }).toUpperCase();
}
function copy3(v){return JSON.parse(JSON.stringify(v))}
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
    while(score.bars.length<=i) score.bars.push(copy3(score.bars[score.bars.length-1]||{n:4,d:4,bpm:96,endBPM:96,label:""}));
    score.bars[i]={bpm,endBPM,n,d,label};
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
