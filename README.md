<div align="center">
  <p>
    <img src="docs/img/appicon.png" width="84" alt="PowerPulse"><br>
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/img/wordmark-dark.png">
      <img src="docs/img/wordmark-light.png" width="192" alt="PowerPulse">
    </picture>
  </p>
  <p>
    <b>菜单栏里，看清每一瓦。</b><br>
    <sub>macOS 14+ · Apple Silicon · 纯 AppKit · 无第三方依赖</sub>
  </p>
  <p>
    <a href="https://powerpulse.qijunhao.xyz"><b>官网</b></a>
    &nbsp;·&nbsp;
    <a href="https://github.com/777cola/PowerPulse/releases"><b>下载</b></a>
    &nbsp;·&nbsp;
    <a href="https://github.com/777cola/PowerPulse/issues"><b>反馈</b></a>
  </p>
  <p>
    <img src="https://img.shields.io/github/v/release/777cola/PowerPulse?label=&style=flat-square&color=1A4B8C" alt="release">
    <img src="https://img.shields.io/badge/macOS-14.0%2B-1A4B8C?style=flat-square" alt="macOS 14+">
    <img src="https://img.shields.io/badge/MIT-E86C00?style=flat-square" alt="MIT">
  </p>
  <br>
  <p>
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/img/readme-flow-dark.png">
      <img src="docs/img/readme-flow-light.png" width="640" alt="功率流">
    </picture>
  </p>
</div>

每秒读一次 macOS 硬件传感器，把充电器输出、整机功耗和电池充放拆开显示，墙插、系统、电池三个数始终对得上。

五个面板、菜单栏颜色说明、交互式结构图以及详细的数据来源，直接看官网：**[powerpulse.qijunhao.xyz](https://powerpulse.qijunhao.xyz)**。

## 安装

```bash
curl -fsSL https://powerpulse.qijunhao.xyz/install.sh | bash
```

自动查最新版、解压到 `/Applications` 并打开，升级重跑同一条就行，终端下载不带 `com.apple.quarantine` 标记，装完直接能开。

如果是从浏览器下载压缩包，因为只做了 ad-hoc 签名未公证，首次打开被系统拦住时，去「系统设置 → 隐私与安全性」点「仍要打开」，或者在终端跑一次 `xattr -dr com.apple.quarantine /Applications/PowerPulse.app`。

## 说明

- **纯本地运行**：没有账号，不上传数据，只有手动点检查更新时才会连一次 GitHub。
- **低开销**：弹窗关闭常驻约 0.4% CPU、20 MB 内存，息屏后采样自动降到 15 秒一次。
- **台式机可用**：Mac Studio、Mac mini、Mac Pro 直接向 SMC 读整机功率，自动隐藏电池相关页面。
- **Intel Mac**：预编译包只有 arm64，Intel 机型可以改 `build_app.sh` 里的 `-target` 自己编译。

<details>
<summary><b>从源码构建</b></summary>

<br>

需要 macOS 14+ 和命令行工具（`xcode-select --install`），不需要 Xcode 工程也没有第三方依赖：

```bash
git clone https://github.com/777cola/PowerPulse.git
cd PowerPulse && ./build_app.sh
open PowerPulse.app
```

</details>

## License

MIT © AutumnPants

---

<div align="center">
  <h2>PowerPulse <sub>English</sub></h2>
  <p>
    <b>Every watt, right in the menu bar.</b><br>
    <sub>macOS 14+ · Apple Silicon · pure AppKit · no dependencies</sub>
  </p>
  <p>
    <a href="https://powerpulse.qijunhao.xyz/en/"><b>Website</b></a>
    &nbsp;·&nbsp;
    <a href="https://github.com/777cola/PowerPulse/releases"><b>Download</b></a>
    &nbsp;·&nbsp;
    <a href="https://github.com/777cola/PowerPulse/issues"><b>Feedback</b></a>
  </p>
</div>

Samples macOS hardware sensors once a second to separate wall output, system draw, and battery flow so all three numbers always add up.

For panels, menu bar colors, interactive anatomy, and sensor details, visit **[powerpulse.qijunhao.xyz/en/](https://powerpulse.qijunhao.xyz/en/)**.

### Install

```bash
curl -fsSL https://powerpulse.qijunhao.xyz/install.sh | bash
```

Fetches the latest release, unpacks it into `/Applications`, and opens it. Re-run to upgrade. Terminal downloads carry no `com.apple.quarantine` flag, so Gatekeeper will not block launch.

Prebuilt packages are ad-hoc signed and not notarized. If downloaded via a browser, allow it once in **System Settings → Privacy & Security → Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/PowerPulse.app`.

### Notes

- **Local only**: No account and no telemetry; only checks GitHub when you click Check for Updates.
- **Lightweight**: About 0.4% CPU and 20 MB RAM while closed, dropping to 15 s polling on screen sleep.
- **Desktops**: Mac Studio, Mac mini, and Mac Pro read total power from SMC and hide battery panels automatically.
- **Intel Macs**: Prebuilt zips are arm64 only; adjust `-target` in `build_app.sh` to build for Intel.

<details>
<summary><b>Build from source</b></summary>

<br>

```bash
git clone https://github.com/777cola/PowerPulse.git
cd PowerPulse && ./build_app.sh
open PowerPulse.app
```

</details>

### License

MIT © AutumnPants
