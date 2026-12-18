band.clear().bars(4).title("雨中拱廊").tempo(106)
  .section(1,"双路引子").section(3,"双声部吉他").loop(1,4,false);
band.track("小提琴",0.78).track("手风琴",0.51).track("吉他",0.77).track("贝斯",0.68).track("鼓组",0.64);
band.rig(8).pedal("overdrive",[0.31,0.5,0.55]).pedal("amp",[0.4,0.6,0.6])
  .pedal("chorus",[0.2,0.4,0.2]).pedal("reverb",[0.5,0.5,0.22]);
band.routing([["in",0],[0,1],[1,3],["in",2],[2,3],[3,"out"]]);
band.scene(1,0,"双路合奏");
band.rig(2).scene(3,0,"和声独奏");
["Dm","Gm","A7","Dm"].forEach((chord,bar)=>{
  let s=bar*16;
  band.harmony(bar+1,chord);
  let r=[38,31,33,38][bar];
  band.note("贝斯",r,s,5,96).note("贝斯",r+7,s+6,2,85).note("贝斯",r,s+8,6,94);
  let keys=[[57,62,65],[58,62,67],[57,61,67],[57,62,65]][bar];
  band.chord("手风琴",keys,s+2,4,60).chord("手风琴",keys,s+10,4,67);
  if(bar<2){
    band.chord("吉他",[r+12,r+19],s,5,99).chord("吉他",[r+12,r+19],s+8,4,83);
  }
});
band.pattern("鼓组",[[0,2],2,[1,2],2,[0,2],2,[1,2],2],{step:2,repeat:4,velocity:82});
band.pattern("小提琴",["D5","A4","D5","F5","G5","D5","Bb4","G4"],{step:4,start:0,velocity:88});
band.note("小提琴","E5",32,12,67).note("小提琴","D5",48,14,72);
let solo=[[69,73],[71,74],[73,76],[74,77],[76,79],[74,77],[73,76],[69,73],[69,74],[67,70],[65,69],[67,70],[69,72],[65,69]];
solo.forEach((pair,i)=>band.chord("吉他",pair,32+2*i,2,93,0.007));
band.chord("吉他",[62,65],60,4,96);
