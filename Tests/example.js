// 四小节小乐队。小节从 1 开始，音符起点从 0 开始，每小节 16 格。
band.clear().bars(4).title("夜风合奏").piano("concert");
band.abc(`X:1
T:夜风合奏
M:4/4
L:1/8
Q:1/4=112
V:melody
V:chords
K:Em
[V:melody] B2 e2 g2 fe | d3 B G2 A2 | A2 Bc d2 F2 | G2 F2 E4 |]
[V:chords] [E,G,B,]4 z2 [G,B,E]2 | [C,E,G,]4 z2 [E,G,C]2 | [D,F,A,]4 z2 [F,A,D]2 | [E,G,B,]6 z2 |]`,
  ["小提琴", "Piano"]);

band.section(1, "呼唤").section(3, "回应").loop(1, 4);
["Em", "C", "D", "Em"].forEach((name, bar) => band.harmony(bar+1, name));
band.track("钢琴", 0.65).track("Violin", 0.8).track("吉他", 0.74);
band.rig(8).pedal("overdrive", [0.25, 0.58, 0.52])
  .pedal("amp", [0.32, 0.50, 0.56]).pedal("reverb", [0.26, 0.55, 0.13]);

// 每次重复时将低音从 E2 移至 C2、D2，再返回 E2。
band.pattern("贝斯", ["E2", "-", "B2", "E2"], {
  step:4, repeat:4, transpose:[0,-4,-2,0], velocity:94
});
band.pattern("鼓组", [[0,2],2,[1,2],2,[0,2],2,[1,2],2], {
  step:2, repeat:4, velocity:85
});
["E5@2","C5@3","D5@3","E5@2"].forEach((shape, bar) => {
  band.chord("吉他", shape, bar*16, 6, 98, 0.007);
  band.chord("吉他", shape, bar*16+10, 3, 84, 0.012);
});
