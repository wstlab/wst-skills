# 温科高AI科创中心技能集

> 温州科技高中AI科创实验室系列原创AI技能集。
>
> 适用于支持 Agent Skills 约定（目录 + `SKILL.md` + YAML frontmatter）的智能体，包括 DeepSeek Harness 等工具。

---

## 技能列表

### 1. handpy-web-skill

**版本：** v1.2.3 &nbsp;|&nbsp; **更新日期：** 2026-12-07

这是一个软硬结合的交互网页制作技能，为掌控板（handpy）设计，提供了掌控板和网页交互的编程模板，支持掌控板 1.0、2.0 和 3.0。建议使用掌控板的官方固件（[在线刷固件地址](https://online.mpython.cn/)），同时支持 pinpong 库固件，即 FirmataExpress。插入掌控板后，选择串口即可自动识别。

- **适用浏览器：** 桌面版 Chrome 或 Edge（Web Serial）
- **支持硬件：** 掌控板 1.0 / 2.0 / 3.0
- **固件要求：** 官方 mPython 固件（推荐）或 pinpong 的 FirmataExpress
- **触发方式：** 「用掌控板做一个能控制网页 3D 模型的页面」
- **相关作品和插件支持：** <https://github.com/vvplan/> · <https://aim.quickform.cc/>

**包含文件：**

```
handpy-web/
├── SKILL.md                    主文件：功能简介、连接时序、字段说明、页面组织
├── INSTALL.md                  安装说明
├── templates/
│   ├── board-serial.js         核心组件：协议与采样
│   ├── minimal.html            最小可用页面（可直接改）
│   └── README.md               模板改法
└── references/
    ├── mpython.md              mPython 接入实现与传感器单位
    ├── protocol.md             Firmata 协议字段表
    └── verification.md         验证与排查
```

**快速体验：** 将 `templates/minimal.html` 与 `templates/board-serial.js` 放在同一目录，用 Chrome/Edge 打开 HTML，点击「连接掌控板」即可。

> **注：该技能由萧山倪颖竹老师协助更新**

---

### 2. handpy-firmata-web

**版本：** v2.2.2 &nbsp;|&nbsp; **更新日期：** 2026-12-04

用掌控板 2（ESP32）配合 **Firmata 协议**（pinpong 的 FirmataExpress 固件 + DFROBOT 扩展）通过浏览器 Web Serial 驱动网页元素——基于 Firmata 的 38 字节传感器帧读取光线/声音/加速度/触摸/按键，板子反过来控制页面里的 3D 模型、图表、动画。核心组件 BoardLink 封装连接、固件检测、写入询问与断线重连；含 Firmata 协议字段表、浏览器烧录方案与离线验证方法。

- **适用浏览器：** 桌面版 Chrome 或 Edge（Web Serial）
- **支持硬件：** 仅掌控板 2.0（ESP32-D0WDQ6 / CP2104 / CH9102 / 8MB Flash）
- **固件要求：** pinpong 的 `FirmataExpress.HANDPY.2.9`
- **触发方式：** 「用掌控板 2 控制网页」「做一个数字化科学实验网页」

**包含文件：**

```
handpy-firmata-web/
├── SKILL.md                    主文件：连接时序、字段说明、自查清单
├── INSTALL.md                  安装说明
├── assets/
│   ├── vendor.js               esptool-js IIFE 包（512 KB，离线烧录用）
│   └── firmware.js             pinpong 2.9 固件 base64（435 KB，离线烧录用）
├── templates/
│   ├── board-link.js           ★ 核心组件：连接 + 固件检测 + 询问写入 + 重连
│   ├── flash.js                烧录模块
│   ├── minimal.html            最小可用页面（可直接改）
│   └── README.md               模板改法与常见改造方向
├── references/
│   ├── protocol.md             38 字节帧完整字段表、手势码、烧录地址
│   ├── browser-setup.md        打包 esptool-js、内嵌固件、file:// 限制
│   └── verification.md         假串口注入、真机排查顺序
└── tools/
    └── prepare-flash-assets.sh 一键生成 vendor.js + firmware.js
```

**核心特性：**
- 离线烧录开箱即用，**无需安装 Python、pinpong 或 npm**
- 自动检测固件状态，无数据时提示并支持网页一键烧录
- 38 字节固定帧，约 18 帧/秒实时数据推送
- 处理 DTR 复位、端口释放、烧录后重连等底层细节

---

### 3. 视频号文件下载-skill

**版本：** v1.0.0 &nbsp;|&nbsp; **更新日期：** 2026-10-27

下载微信视频号视频与封面。当用户给出 `weixin.qq.com/sph/xxx` 形式的视频号分享链接（或视频号 ID），要求下载、保存、提取视频/封面，或需要视频号视频直链时使用。

- **适用平台：** 微信视频号（`weixin.qq.com/sph/` 链接）
- **不适用：** 公众号文章视频、抖音、小红书等其他平台
- **触发方式：** 「下载这个视频号视频」「提取视频号封面」

**包含文件：**

```
视频号文件下载/
├── SKILL.md                    主文件：使用方式与失败兜底
├── scripts/
│   └── wxchannels_dl.py        下载脚本：解析 → 取直链 → 下载 → 校验 → 抽帧
└── references/
    └── protocol-notes.md       协议细节、备选站点与已验证失败路径
```

**一条命令：**

```bash
python3 scripts/wxchannels_dl.py "https://weixin.qq.com/sph/AF4S5859Dg" --out /workspace
```

**前置依赖：** `playwright`（含 chromium）、`requests`、`ffmpeg/ffprobe`

---

## 安装方法

### 通用安装（适用于 DeepSeek Harness 等）

**用户级安装（推荐）：**

```bash
# handpy-web-skill
unzip handpy-web-skill.zip -d ~/.dsh/skills/

# handpy-firmata-web
unzip handpy-firmata-web.zip -d ~/.dsh/skills/

# 视频号文件下载-skill
unzip 视频号文件下载-skill.zip -d ~/.dsh/skills/
```

**项目级安装：**

```bash
unzip <技能包>.zip -d .dsh/skills/
# 或
unzip <技能包>.zip -d .agents/skills/
```

安装后**无需重启**，新技能会出现在下一次会话目录里。

---

## 下载

| 技能包 | 文件 | 大小 |
|--------|------|------|
| handpy-web-skill | [handpy-web-skill.zip](./handpy-web-skill.zip) | ~20 KB |
| handpy-firmata-web | [handpy-firmata-web.zip](./handpy-firmata-web.zip) | ~390 KB |
| 视频号文件下载-skill | [视频号文件下载-skill.zip](./视频号文件下载-skill.zip) | ~11 KB |

---

*温州科技高中 AI 科创实验室 © 2026*
