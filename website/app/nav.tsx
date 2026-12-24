"use client";
import { useState, useEffect } from "react";
import { Moon, Sun, GithubLogo } from "@phosphor-icons/react/dist/ssr";
import logo from "./icon.png";
const links = [
  ["demo", "体验听写"],
  ["features", "功能"],
  ["privacy", "隐私"],
  ["faq", "常见问题"],
];
export default function Nav() {
  const [open, show] = useState(false);
  const [active, mark] = useState("");
  useEffect(() => {
    const sections = document.querySelectorAll<HTMLElement>(".reveal");
    const observer = new IntersectionObserver((entries) =>
      entries.forEach((e) => {
        if (e.isIntersecting) {
          e.target.classList.remove("waiting");
          observer.unobserve(e.target);
        }
      }),
    );
    sections.forEach((s) => {
      s.classList.add("waiting");
      observer.observe(s);
    });
    const words = document.querySelectorAll<HTMLElement>(".tag span");
    const blocks = links.map(([id]) => document.getElementById(id)!);
    let frame = 0;
    function update() {
      frame = 0;
      const h = innerHeight;
      mark(
        blocks.find((b) => {
          const r = b.getBoundingClientRect();
          return r.top < h * 0.48 && r.bottom > h * 0.36;
        })?.id || "",
      );
      words.forEach((w, i) =>
        w.classList.toggle(
          "lit",
          w.getBoundingClientRect().top < h * (0.84 - i * 0.03),
        ),
      );
    }
    function scroll() {
      if (!frame) frame = requestAnimationFrame(update);
    }
    update();
    window.addEventListener("scroll", scroll);
    window.addEventListener("resize", scroll);
    return () => {
      observer.disconnect();
      cancelAnimationFrame(frame);
      window.removeEventListener("scroll", scroll);
      window.removeEventListener("resize", scroll);
    };
  }, []);
  useEffect(() => {
    if (!open) return;
    function close(e: KeyboardEvent) {
      if (e.key === "Escape") show(false);
    }
    document.addEventListener("keydown", close);
    return () => document.removeEventListener("keydown", close);
  }, [open]);
  return (
    <nav className={open ? "open" : ""} aria-label="主导航">
      <a href="#top" className="brand" onClick={() => show(false)}>
        <img src={logo.src} width="40" height="40" alt="" />
        Felt
      </a>
      <div id="links">
        {links.map(([id, title], i) => (
          <a
            key={id}
            href={"#" + id}
            aria-current={active === id ? "location" : undefined}
            style={{ animationDelay: i * 60 + "ms" }}
            onClick={() => show(false)}
          >
            {title}
          </a>
        ))}
      </div>
      <div className="tools">
        <button
          aria-label="切换深浅色"
          onClick={() => {
            const d = document.documentElement.dataset;
            d.theme = d.theme === "dark" ? "light" : "dark";
            try {
              localStorage.theme = d.theme;
            } catch {}
          }}
        >
          <Sun size={20} />
          <Moon size={20} />
        </button>
        <a aria-label="GitHub 仓库" href="https://github.com/whhjdi/felt">
          <GithubLogo weight="fill" size={22} />
        </a>
        <button
          className="menu"
          aria-label="导航菜单"
          aria-controls="links"
          aria-expanded={open}
          onClick={() => show(!open)}
        >
          <i />
          <i />
        </button>
      </div>
    </nav>
  );
}
