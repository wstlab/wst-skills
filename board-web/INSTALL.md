# 安装 board-web 技能

> **兼容性：仅支持掌控板 2.0**（ESP32 + pinpong 固件）。
> 掌控板 3.0 是 ESP32-S3 + MicroPython，协议不同，本技能不适用。
>
> **离线可用**：`assets/` 已预置 esptool 与固件，使用者**无需安装 Python、pinpong 或 npm**
> 即可在网页里写入固件。

一个用来做「掌控板控制网页」的技能包：网页通过浏览器 Web Serial 直连掌控板，
读取光线/声音/加速度/触摸/按键，并能反过来驱动页面里的 3D 模型、图表、动画。

## 谁可以装

任何支持 **Agent Skills** 约定（目录 + `SKILL.md` + YAML frontmatter）的智能体都能用，
包括 DeepSeek Harness、以及遵循同一约定的其他工具。技能本身不含可执行代码，
不会在安装时运行任何东西——`templates/` 里的 HTML 只有你主动打开时才会执行。

## DeepSeek Harness 安装

技能根目录按优先级有四处，任选其一：

| 位置 | 适用范围 |
| --- | --- |
| `~/.dsh/skills/` | 当前用户所有项目（推荐） |
| `<项目目录>/.dsh/skills/` | 只对该项目生效 |
| `<项目目录>/.agents/skills/` | 同上，兼容 agents 约定 |
| 自定义目录 | 需在 provider 的 `customSkillDirs` 里配置 |

用户级安装：

```bash
unzip board-web-skill.zip -d ~/.dsh/skills/
# 结果：~/.dsh/skills/board-web/SKILL.md
```

项目级安装：

```bash
unzip board-web-skill.zip -d .dsh/skills/
```

安装后**无需重启**：文件系统 provider 会监听技能根目录，新技能会出现在下一次会话目录里。
验证方法：新开一个会话，确认技能列表里出现 `board-web`，或直接让智能体加载它。

## 其他智能体

把 `board-web/` 整个目录放进该工具的技能目录即可（目录名与 `name` 字段保持一致最稳妥）。
`SKILL.md` 的 frontmatter 只有 `name` / `description` / `whenToUse` / `metadata`，
即使工具不识别 `metadata` 也会正常忽略。

## 安装后怎么用

对智能体说：

> 用掌控板做一个能控制网页的 3D 模型的页面

或直接点名技能。智能体会优先 `cp templates/minimal.html ./index.html` 起步，
再按 `references/` 里的协议表改字段。

## 包内容

```
board-web/
├── SKILL.md                    主文件：连接时序、字段说明、页面组织、自查清单
├── INSTALL.md                  本文件
├── assets/
│   ├── vendor.js               esptool-js IIFE 包（512 KB，离线烧录）
│   └── firmware.js             pinpong 2.9 固件 base64（435 KB，离线烧录）
├── templates/
│   ├── board-link.js           ★ 核心组件：连接 + 固件检测 + 询问写入 + 重连
│   ├── flash.js                烧录模块（BoardFlash.probe / .flash）
│   ├── minimal.html            用核心组件写成的最小页面
│   └── README.md               模板改法
└── references/
    ├── protocol.md             38 字节帧完整字段表、手势码、烧录地址
    ├── browser-setup.md        打包 esptool-js、内嵌固件、file:// 限制
    └── verification.md         假串口注入、真机排查顺序
└── tools/
    └── prepare-flash-assets.sh 一键生成 vendor.js + firmware.js（网页烧录用）
```

## 版本

`2.2.0`（预置 `assets/`，离线烧录开箱即用，无需 Python/npm），
在掌控板 2.0（ESP32-D0WDQ6 / CP2104 / 8MB Flash）上实测验证。
