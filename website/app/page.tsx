import {
  AppleLogo,
  ArrowUpRight,
  Microphone,
  Keyboard,
  BookOpenText,
  MagicWand,
  Plus,
  ShieldCheck,
} from "@phosphor-icons/react/dist/ssr";
import Demo from "./demo";
import Nav from "./nav";
const repo = "https://github.com/whhjdi/felt";
const faq = [
  [
    "哪些 Mac 可以使用 Felt？",
    "支持搭载 Apple Silicon 芯片、运行 macOS 14 或更高版本的 Mac。当前没有 Intel 版本。",
  ],
  [
    "下载后如何安装？为什么系统可能阻止打开？",
    "打开 DMG，把 Felt 拖到「应用程序」，再从那里打开。GitHub 发布版使用临时签名，未经 Apple 公证，macOS 可能会阻止打开。可在发布页下载 SHA256SUMS 校验文件。",
  ],
  [
    "第一次使用要准备模型吗？",
    "可以先在试说区体验离线演示。真实听写需要另外添加本地模型目录，或配置支持音频输入的语音大模型。安装包不含模型，公开版也无法加载要求同证书签名的识别插件。",
  ],
  [
    "断网时能听写吗？",
    "可以。提前添加本地模型，选择「原始听写」，就能在 Mac 上完成识别和个人词典替换。使用远程润色或云端语音模型时需要联网，服务商可能收费。",
  ],
  [
    "为什么需要麦克风和辅助功能权限？",
    "麦克风用于录制你说的话。要在其他应用中使用全局快捷键并写入文字，还需在「系统设置 → 隐私与安全性 → 辅助功能」中允许 Felt。",
  ],
  [
    "没选好输入框，能先说吗？",
    "可以。开始时没有输入框，就在说完前切到目标位置。结束时仍没有可写位置，可以在浮窗里复制全文。",
  ],
  [
    "录音和听写记录会保存吗？",
    "Felt 不保存录音，听写记录默认关闭。词典、手动保存的草稿和开启后的记录以明文保存在本机。关闭记录不会清除已有内容，可在「隐私与记录」里手动清理。",
  ],
];
function Screenshot({ page, alt }: { page: "home" | "trial"; alt: string }) {
  return (
    <div className="screenshot">
      {["light", "dark"].map((theme) => (
        <img
          key={theme}
          data-mode={theme}
          src={`/${page}-${theme}.png`}
          alt={alt}
          loading="lazy"
          width={1880}
          height={1320}
        />
      ))}
    </div>
  );
}
function Download() {
  return (
    <div className="download">
      <a className="primary" href={repo + "/releases/latest"}>
        <AppleLogo weight="fill" size={22} />
        下载 macOS 版
      </a>
      <p className="text-sm muted mt-3">
        GitHub Releases　·　Apple Silicon　·　macOS 14+
      </p>
    </div>
  );
}
export default function Home() {
  return (
    <div id="top">
      <a className="sr-only focus:not-sr-only" href="#main">
        跳至正文
      </a>
      <Nav />
      <main id="main">
        <section className="hero">
          <h1 className="text-6xl sm:text-8xl font-bold">想到，就说。</h1>
          <p className="subtitle text-base sm:text-xl">
            Felt 是一款为 Mac 打造的语音输入工具。
            <br />
            按下快捷键，自然说话，
            <br className="sm:hidden" />
            文字就出现在光标所在的位置。
          </p>
          <Download />
          <Demo />
        </section>
        <section id="features" className="wrap reveal">
          <h2>跟得上你说话的节奏</h2>
          <div className="features">
            <article>
              <Keyboard />
              <h3>留在正在写的地方</h3>
              <p>
                写邮件、记笔记、回消息，轻按右 Option
                就能说。再按一次，直接写入当前输入框。
              </p>
            </article>
            <article>
              <MagicWand />
              <h3>把口语整理成文</h3>
              <p>
                配置文字润色后，可以精简口头禅、翻译文字，或按你自己的提示词整理内容。
              </p>
            </article>
            <article>
              <BookOpenText />
              <h3>让术语写得准确</h3>
              <p>
                把常听错的词加入个人词典。比如说出「派森」，写入时就会替换成
                Python。
              </p>
            </article>
          </div>
          <figure>
            <Screenshot
              page="home"
              alt="Felt 客户端首页，展示听写快捷键、今日统计和最近记录"
            />
            <figcaption>Felt for Mac　·　听写概览</figcaption>
          </figure>
        </section>
        <section className="tag">
          <h2>
            {["灵感", "来的", "时候，", "先", "说", "下来。"].map((w, i) => (
              <span key={i}>{w}</span>
            ))}
            <br />
            {["在哪", "落笔，", "稍后", "再", "决定。"].map((w, i) => (
              <span key={i}>{w}</span>
            ))}
          </h2>
        </section>
        <section className="wrap setup reveal" id="setup">
          <div>
            <h2>第一次听写</h2>
            <ol>
              {[
                [
                  "安装 Felt",
                  "打开 DMG，把 Felt 拖入「应用程序」。公开版未经 Apple 公证，macOS 可能会阻止打开。",
                ],
                [
                  "选择识别方式",
                  "允许麦克风访问，添加本地模型或配置语音大模型。跨应用输入还需开启辅助功能权限。",
                ],
                [
                  "按住右 Option 说话",
                  "看到浮窗后开始说话，松开即结束。也可以在试说区先用离线演示熟悉操作。",
                ],
              ].map(([title, text], i) => (
                <li key={title}>
                  <span>{i + 1}</span>
                  <div>
                    <h3>{title}</h3>
                    <p>{text}</p>
                  </div>
                </li>
              ))}
            </ol>
            <a className="link" href={repo + "#选择识别渠道"}>
              查看模型配置指南 <ArrowUpRight />
            </a>
          </div>
          <Screenshot
            page="trial"
            alt="Felt 试说区和声波、随行、审阅三种浮窗"
          />
        </section>
        <section className="wrap privacy reveal" id="privacy">
          <ShieldCheck size={48} />
          <h2>决定哪些内容留在 Mac 上</h2>
          <div className="features">
            <article>
              <h3>本地识别</h3>
              <p>
                用本地模型搭配原始听写，音频和文字都在 Mac 上处理。Felt
                不保存录音，听写记录默认关闭。
              </p>
            </article>
            <article>
              <h3>云端处理</h3>
              <p>
                语音大模型会收到完整录音和提示词。单独配置的文字润色服务只接收替换后的文字和提示词。
              </p>
            </article>
            <article>
              <h3>按应用控制</h3>
              <p>
                可为指定应用关闭听写或不留记录。Felt
                会避开已识别的密码框。跨应用粘贴时，剪贴板管理器可能保留文字。
              </p>
            </article>
          </div>
          <a className="link" href={repo + "#隐私与记录"}>
            阅读隐私说明 <ArrowUpRight />
          </a>
        </section>
        <section className="wrap faq reveal" id="faq">
          <h2>常见问题</h2>
          {faq.map(([q, a]) => (
            <details key={q}>
              <summary>
                {q}
                <Plus />
              </summary>
              <p>{a}</p>
            </details>
          ))}
        </section>
        <section className="end reveal">
          <Microphone size={40} />
          <h2>下一句，试着说出来。</h2>
          <Download />
          <p className="text-sm muted mt-3">
            未经 Apple 公证，安装前请查看
            <a className="underline" href="#setup">
              使用说明
            </a>
            。
          </p>
        </section>
      </main>
      <footer className="wrap flex flex-wrap justify-center gap-6 text-sm">
        <b>Felt</b>
        <a href={repo}>GitHub</a>
        <a href={repo + "/releases"}>更新日志</a>
        <a href="#privacy">隐私说明</a>
        <a href="#setup">使用条件</a>
        <a href="#top">回到顶部 ↑</a>
      </footer>
    </div>
  );
}
