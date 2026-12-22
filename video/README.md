# Aurel launch videos

The [composition registry](launch/src/Root.tsx) includes Launch (15 s), LaunchShort (9 s), BrandStory (32 s, landscape) and BrandStoryVertical (28 s, portrait). The workflow below describes the original Launch composition.

1080×1920 · 30fps · 15s · H.264 · no audio.

## Why this project exists

`dsh-remotion` 插件（`~/.dsh/profiles/desktop/node_modules/dsh-remotion`）自带官方技能与模板，但它的
`remotion_render prepare` 找不到 npm：插件从 DSH 进程的 PATH 里找 `node_modules/npm/bin/npm-cli.js`，
而本机 Node 在 `/opt/homebrew/bin`，DSH 是从 Finder 启动的，PATH 里没有它。

所以这里用系统自带的 npm 手工建了工程（`npx create-video@latest --blank`），仍然用官方 Remotion CLI 渲染。

## Edit

- `src/scenes.tsx` — 四个镜头（2003 钩子 / 成片 / 四相机 / 尾卡）
- `src/Launch.tsx` — 时间轴、快门白闪、颗粒
- `src/theme.ts` — 品牌色与画布尺寸（1080×1920）
- `public/` — 从 `store/captures/iphone/` 复制的截图 + App 图标

改价格改 `scenes.tsx` 里 `SceneD` 的 `$9.99 once. Forever.`

## Render

```bash
cd video/launch
npm_config_cache=/tmp/npm-cache-pccd npx remotion render Launch out/launch.mp4 --codec=h264 --crf=19
```

`npm_config_cache` 是绕开 `~/.npm` 权限问题（该目录里有 root 拥有文件）。渲染需要本机 Chrome Headless Shell，
首次会自动下载。

## Preview

```bash
npm run dev     # Remotion Studio
```

## Legacy

`scripts/make_launch_video.py` 是同一支视频的 Pillow + ffmpeg 版本，仅作备用（Remotion 不可用时）。
