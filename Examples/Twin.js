// Bandroom 3  ·  studio --from canon --js Twin.js
score.title="双弦回声 · D 大调摇滚卡农"
const lead=studio.part(1)
lead.name="吉他 I · 主奏与节奏"
lead.pan=-.36
lead.sendB=.12
const answer=studio.add(1,"吉他 II · 轮奏与和声")
studio.rig(answer,4)
studio.rig(answer,2,80)
studio.rig(answer,4,96)
studio.rig(answer,0,128)
studio.rig(answer,4,144)
studio.mix(answer,{volume:.39,pan:.52,lowDB:-3,midDB:.65,highDB:-1,sendA:.24})
const triads=[[50,57,66],[45,57,64],[47,54,62],[42,57,61],[43,55,62],[50,57,66],[43,55,62],[45,57,64]]
for(const q of [48,96]){
  triads.forEach((notes,i)=>{
    const time=q+i*2
    for (let j=0;j<6;j++) {
      const t=studio.note(answer,notes[[0,1,2,1,2,1][j]],time+j/3,.38,j===0?70:j===2?63:49)
      t.lag=(j%2)*.011
    }
  })
}
for(const n of lead.notes.filter(n=>n.start>=64&&n.start<80)){
  const a=studio.note(answer,n.pitch+12,n.start+16,n.duration*.96,Math.min(n.velocity,80),"vibrato",.1)
  a.lag=.018
}
for(const n of lead.notes.filter(n=>n.start>=128&&n.start<144)){
  const a=studio.note(answer,n.pitch,n.start,Math.min(1.18,n.duration*1.05),Math.min(n.velocity,86))
  a.lag=.023
}
studio.note(answer,[50,57,66],160,3.4,55)
studio.curve(answer,"expression",[[48,.52],[64,.83],[79,.72],[92,.92],[96,.47],[124,.61],[128,1],[144,.86],[164,.32]],"smooth")
studio.curve(answer,"sendB",[[48,.26],[80,.16],[96,.28],[128,.075],[144,.22],[164,.53]])
studio.curve(1,"pan",[[64,-.14],[80,-.56],[100,-.32],[112,-.12],[127,-.17],[128,-.61],[144,-.32]],"smooth")
for(const i of [4,5,6]){
  const part=studio.part(i)
  part.sendB=.21
  for(const n of part.notes)if(n.duration>=1)n.style="legato"
}
for (let i=0;i<4;i++) {
  const b=score.bars[37+i];b.bpm=96-i*5;b.endBPM=91-i*5
}
score.bars[41].bpm=76;score.bars[41].endBPM=76
studio.room(1,2).mix=.34
score.master.gainDB=1.1
