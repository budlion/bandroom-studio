// --from blank. 两把电吉他，一把钢琴。三连音与渐慢，最后一小节留给空间尾音。
score.title="山门前的双吉他"
const left=studio.add(1,"北 · 清音")
const right=studio.add(1,"南 · 过载")
studio.rig(left,0)
studio.rig(right,2)
studio.mix(left,{pan:-.56,volume:.57,sendA:.32,sendB:.21})
studio.mix(right,{pan:.54,volume:.42,sendA:.29,sendB:.12})
studio.mix(0,{piano:"felt",volume:.75,sendA:.36})
studio.room(0,1)
studio.room(1,3)
for(let i=0;i<8;i++){
  let speed = i<5 ? 88+i*2 : 98-(i-5)*8
  studio.bar(i,speed,speed+(i<5?2:-8),i===3?3:4,4,["入山","","","回声","开阔","","归来","余响"][i])
}
const progression=[[38,57,62,66],[33,57,61,64],[35,54,59,62],[30,54,57,61],
                   [31,55,59,62],[33,52,57,61],[38,54,57,62]]
for (let i=0;i<7;i++){
  const chord=progression[i], q=studio.at(i)
  studio.note(0,chord[0],q,2.7,71)
  studio.note(0,chord.slice(1),q+.5,1.95,i===6?58:62)
  for (let j=0;j<6;j++)
    studio.note(left,chord[[1,2,3,2,1,2][j]],q+j/3,.31,64+(j%3===0?12:0))
  const lead=[78,76,74,73,71,73,74][i]
  studio.note(right,lead,q+.04,2.45,i===6?75:83,i===1?"slide":"vibrato",i===1?2:.13)
}
studio.curve(right,"expression",[[0,.7],[8,.98],[15,.82],[20,1],[27,.58]],"smooth")
studio.curve(0,"sustain",[[0,1],[14,0],[15,1],[26,0]],"hold")
studio.curve(left,"sendB",[[0,.12],[14,.43],[20,.16],[27,.42]],"smooth")
score.master.gainDB=2
