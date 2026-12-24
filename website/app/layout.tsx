import { GeistSans } from "geist/font/sans";
import "./globals.css";
const title = "Felt · Mac 语音输入工具";
const description =
  "按下右 Option，把说出的话写入 Mac 上的备忘录、邮件或编辑器。支持个人词典、文字润色和本地离线识别。";
export const metadata = {
  metadataBase: new URL(
    "https://" +
      (process.env.VERCEL_PROJECT_PRODUCTION_URL || "localhost:3000"),
  ),
  title,
  description,
  openGraph: {
    title,
    description,
    locale: "zh_CN",
    images: ["/home-dark.png"],
  },
  twitter: {
    card: "summary_large_image",
    title,
    description,
    images: ["/home-dark.png"],
  },
};
export default function Layout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="zh-CN" className={GeistSans.className} suppressHydrationWarning>
      <body>
        <script
          dangerouslySetInnerHTML={{
            __html: `try {document.documentElement.dataset.theme=localStorage.theme || (matchMedia('(prefers-color-scheme:dark)').matches?'dark':'light')}catch{}`,
          }}
        />
        {children}
      </body>
    </html>
  );
}
