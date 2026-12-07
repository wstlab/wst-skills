# 模板用法

把 `minimal.html` 与 `board-serial.js` 一起复制到项目目录。可以将 HTML 改名为 `index.html`，用桌面 Chrome 或 Edge 打开。点击「连接掌控板」，选择设备的 COM 口。默认自动识别，排查时可手选「mPython 官方固件」或「FirmataExpress」。没有设备时用「演示数据」预览。

串口打开后未收到可用传感器数据时，保留模板中的固件提示和官方更新链接。 [mPython 在线平台](https://online.mpython.cn/)

`minimal.html` 负责界面与串口生命周期，`board-serial.js` 负责协议和采样。可在 `handleSample()` 里用读数更新图表、实验数据或虚拟设备，也可以追加事件监听。

```js
window.addEventListener('handpy-web:sample', ({ detail: sample }) => {
  if (sample.light != null) chart.addPoint(sample.light, sample.lightUnit);
});
```

`sample.source` 可用来识别 `demo`、`micropython` 和 `firmata`。字段和单位见 [采样记录](../references/mpython.md#采样记录)。制作离线页面时继续用普通 `<script>` 引入本地脚本。
