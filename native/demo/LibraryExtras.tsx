import React from "react";
import {AbsoluteFill, Sequence, useCurrentFrame} from "remotion";
import {G, slowDrift} from "./kit/motion";
import {LensFx2} from "./kit/lens2";

const paper = "#f2f0e9";
const ink = "#1a1918";
const red = "#862e2b";
const centered: React.CSSProperties = {
  display: "grid",
  placeItems: "center",
  fontFamily: "Noto Sans SC, sans-serif",
};

const names = ["信息上浮", "小物件弹出", "硬换", "轻微慢漂", "镜头质感"];
const modes = ["info", "pop", "hard"] as const;

const Example: React.FC<{index: number}> = ({index}) => {
  const frame = useCurrentFrame();
  const settled = (
    <div style={{...centered, width: 1070, height: 320, border: "2px solid #b6b0a1", background: "#fdfaf0"}}>
      <div style={{fontSize: 116, color: ink, fontWeight: 700, letterSpacing: 12}}>{names[index]}</div>
    </div>
  );
  return (
    <AbsoluteFill style={{...centered, background: paper, color: ink}}>
      <div style={{position: "absolute", left: 100, top: 76, fontSize: 28, letterSpacing: 7}}>CODING CUT / 动效组件演示</div>
      <div style={{position: "absolute", left: 100, right: 100, top: 137, borderTop: "2px solid #b6b0a1"}} />
      {index < modes.length ? (
        <G f={frame} t={24} enter={modes[index]} drift={false}>
          <AbsoluteFill style={centered}>{settled}</AbsoluteFill>
        </G>
      ) : index === 3 ? (
        <div style={{transform: "translateX(" + slowDrift(frame, 22, 2.4, 55) + "px)"}}>{settled}</div>
      ) : (
        <LensFx2 id="coding-cut-lens" vig={frame > 21 ? 0.65 : 0} grain={frame > 21 ? 0.07 : 0}
          ca={frame > 21 ? 7 : 0} edgeBlur={frame > 21 ? 3 : 0} bloom={0.18}>
          <AbsoluteFill style={{...centered, background: red}}>{settled}</AbsoluteFill>
        </LensFx2>
      )}
    </AbsoluteFill>
  );
};

export const LibraryExtras: React.FC = () => (
  <AbsoluteFill>
    {names.map((name, index) => (
      <Sequence key={name} from={index * 90} durationInFrames={90}>
        <Example index={index} />
      </Sequence>
    ))}
  </AbsoluteFill>
);
