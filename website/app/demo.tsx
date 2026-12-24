"use client";
import { useEffect, useRef, useState } from "react";
import {
  Play,
  Stop,
  ArrowCounterClockwise,
  ArrowElbowDownLeft,
  NotePencil,
} from "@phosphor-icons/react/dist/ssr";
const modes = ["声波", "随行", "审阅"];
const captions = [
  "只显示声波和时长，松开后写入。",
  "在光标下方实时显示草稿，松开后写入。",
  "说完先核对全文，确认后再写入。",
];
const raw = "明天下午两点，嗯不对，三点一起过一下设计稿";
const result = "明天下午三点，一起过一下设计稿。";
function Mark() {
  return (
    <span className="felt-mark" aria-hidden>
      <i />
      <i />
      <i />
    </span>
  );
}

export default function Demo() {
  const [mode, choose] = useState(1);
  const [phase, set] = useState<
    "idle" | "playing" | "polish" | "review" | "done"
  >("idle");
  const [elapsed, tick] = useState(0);
  const held = useRef(false);
  const playing = phase === "playing";
  function reset() {
    held.current = false;
    set("idle");
    tick(0);
  }
  const began = useRef(0);
  function start() {
    began.current = performance.now();
    tick(0);
    set("playing");
  }
  useEffect(() => {
    function down(e: KeyboardEvent) {
      if (e.key === "Escape") {
        reset();
        return;
      }
      if (
        e.code !== "AltRight" ||
        e.repeat ||
        e.ctrlKey ||
        e.metaKey ||
        document.querySelector("nav.open")
      )
        return;
      const box = document.getElementById("demo")!.getBoundingClientRect();
      if (box.bottom < 100 || box.top > innerHeight) return;
      e.preventDefault();
      held.current = true;
      start();
    }
    function up(e: KeyboardEvent) {
      if (e.code === "AltRight" && held.current) {
        held.current = false;
        set("polish");
      }
    }
    function blur() {
      if (held.current) reset();
    }
    window.addEventListener("keydown", down);
    window.addEventListener("keyup", up);
    window.addEventListener("blur", blur);
    return () => {
      window.removeEventListener("keydown", down);
      window.removeEventListener("keyup", up);
      window.removeEventListener("blur", blur);
    };
  }, []);
  useEffect(() => {
    if (playing) {
      const id = setInterval(() => {
        const t = performance.now() - began.current;
        tick(t);
        if (!held.current && t >= 4200) set("polish");
      }, 80);
      return () => clearInterval(id);
    }
    if (phase === "polish") {
      const id = setTimeout(() => set(mode === 2 ? "review" : "done"), 650);
      return () => clearTimeout(id);
    }
  }, [phase, mode, playing]);
  const draft = raw.slice(0, Math.ceil(elapsed / 155));
  const seconds = Math.floor(elapsed / 1000);
  const clock = [Math.floor(seconds / 60), seconds % 60]
    .map((n) => String(n).padStart(2, "0"))
    .join(":");
  const action = playing
    ? "停止演示"
    : phase === "done"
      ? "重新体验"
      : "播放听写演示";
  const hint = {
    idle: "点击播放体验听写",
    playing: held.current ? "松开结束" : "点击停止演示",
    polish: "正在润色",
    review: "确认后写入备忘录",
    done: "点击重新体验",
  }[phase];
  const inline = mode === 1 && playing;
  const player = (
    <button
      className={"player " + (mode === 0 ? "timer" : "caption")}
      aria-label={action}
      onClick={() => {
        held.current = false;
        if (playing) set("polish");
        else start();
      }}
    >
      <Mark />
      {playing ? (
        mode === 0 ? (
          <span className="clock">{clock}</span>
        ) : (
          <span className="draft">
            <span>
              {draft || "正在听…"}
              {mode === 1 ? "▏" : ""}
            </span>
          </span>
        )
      ) : (
        <span className="grow text-left">{action}</span>
      )}
      {(!playing || !held.current) && (
        <span className="stop">
          {playing ? (
            <Stop size={14} weight="fill" />
          ) : phase === "done" ? (
            <ArrowCounterClockwise />
          ) : (
            <Play size={14} weight="fill" />
          )}
        </span>
      )}
    </button>
  );
  return (
    <div id="demo" className={"demo " + phase}>
      <div className="stage">
        <div className="ribbons" aria-hidden>
          <svg viewBox="0 0 1440 360" preserveAspectRatio="none">
            {Array.from({ length: 48 }, (_, i) => {
              const t = i / 47;
              return (
                <path
                  key={i}
                  d={`M-10 ${100 + t * 158} C 130 ${398 - t * 390}, 220 ${-196 + t * 520}, 414 ${117 + t * 99} S 608 195 720 182 S 900 ${296 - t * 167} 1060 ${201 - t * 66} S 1260 ${-126 + 590 * t} 1450 ${128 + t * 116}`}
                  fill="none"
                  stroke={`hsl(${198 + t * 37} 99% 64%)`}
                  strokeOpacity={0.34 + Math.abs(t - 0.5) * 0.44}
                  strokeWidth=".95"
                />
              );
            })}
            {Array.from({ length: 23 }, (_, i) => (
              <path
                key={i}
                d={`M-10 ${217 + i * 3} C 220 ${278 - i * 16},300 ${72 + i * 13}, 495 196 S 691 131 905 179 S 1180 ${355 - i * 17} 1450 ${80 + i * 7}`}
                fill="none"
                stroke="#56afff"
                strokeOpacity=".25"
              />
            ))}
          </svg>
        </div>
        {(playing || phase === "done" || phase === "polish") && (
          <div className="note">
            <span>
              <NotePencil size={18} />
              备忘录
            </span>
            <div className="editor">
              <span aria-live="polite">{phase === "done" ? result : ""}</span>
              <span className="caret">
                <b />
                {inline && player}
              </span>
            </div>
          </div>
        )}
        {phase === "review" ? (
          <form
            className="review-card"
            onSubmit={(e) => {
              e.preventDefault();
              set("done");
            }}
          >
            <header>
              <Mark />
              审阅 · 备忘录<span>{result.length} 字</span>
            </header>
            <p>{result}</p>
            <div>
              <button type="button" onClick={reset}>
                取消
              </button>
              <button className="confirm" autoFocus>
                确认写入 <ArrowElbowDownLeft />
              </button>
            </div>
          </form>
        ) : phase === "polish" ? (
          <div className="processing">•••　正在润色</div>
        ) : (
          !inline && player
        )}
      </div>
      <p className="hint text-sm">
        {phase === "idle" && (
          <span className="hidden sm:inline">
            按住 <kbd>右 ⌥ Option</kbd> 或{" "}
          </span>
        )}
        {hint} <span className="muted">· 预设演示，不录音</span>
      </p>
      <div className="modes" role="group" aria-label="浮窗样式">
        {modes.map((m, i) => (
          <button
            key={m}
            aria-pressed={mode === i}
            onClick={() => {
              reset();
              choose(i);
              start();
            }}
          >
            {m}
          </button>
        ))}
      </div>
      <p className="text-sm muted">{captions[mode]}</p>
    </div>
  );
}
