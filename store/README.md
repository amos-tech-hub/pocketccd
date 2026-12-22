# Aurel 商店素材

当前构建为 1.2.1（4）。[八种语言的版本说明](release/ASC_1_2_1.md)对应本次配方分享与指南更新。[1.2.0 元数据](release/ASC_FIELDS_ALL_1_2_0.md)保留上一版本的各地区字段。下文为既有截图生成流程。

上架文案在 `release/`，图片由 `tools/make_store_screens.py` 从 `captures/iphone/*.png` 生成。

## 文件关系

```
store/
├── copy-deck.json        出图源数据（文案 + 品牌色 + 每屏 raw 路径），approved 必须为 true
├── captures/iphone/      1206×2622 原始截图（01-camera … 06-privacy）
├── creative/             header 3840×1646、search 1920×1280（png + jpg）
├── iphone/en/            成片 1206×2622，文件名 01-result.png … 07-samples.png
├── manifest.json         成片清单：尺寸、色彩模式、sha256
├── social/               按日期的社媒包（4:5 帖图 + 9:16 Reel + 文案）
├── release/              可直接粘贴进 App Store Connect 的文案与审核答复
└── tools/
    ├── make_store_screens.py   生成器（尺寸锁死，slot 不在白名单直接报错）
    └── render_text.swift       文字渲染辅助
```

## 三机身对比屏（2026-11-25 起的主方案）

`tools/make_compare_screens.py` 出 3 张 1206×2622：每张把同一晚的三张真机成片并排成三栏
（栏内色点 + 代号 + 性格名），标题写三台的性格（Warm, green, or silver. / Flash, cold, or glow. /
Film, medium, or silver.）。素材是用户自己的八张成片，`--out store/iphone/en` 直接覆盖。

```bash
$PY store/tools/make_compare_screens.py --out store/iphone/en
```

## 旧方案：样张屏（01-samples，2026-11-25）

现在的顺序是 6 屏：**01 样张 → 02 成片 → 03 Flash Party → 04 Pocket Roll → 05 Moment → 06 隐私**。
02–06 的内嵌画面是 XCUITest harness 的模拟器截图；第 1 屏反过来，直接用真机成片当素材，
证明「这些是相机拍的，不是滤镜」：

- 素材：`../pictures/test2/IMG_6959…6966`（2026-11-25 夜，同一机位，A7/A8/C1/N2/N1/H1/P3/M1 各一张），
  出图读 `samples-1125/*.jpg`（1600 px 长边，q88）
- 生成器支持 4 张（2×2）与 8 张（2×4）两种样张屏；8 张时会按可用高度自动定格子尺寸
- 旧 1.0.1 的 7 屏素材在 `iphone-1_0_1/`、`creative-1_0_1/`

> 旧版本 07-samples 用的是 `../pictures/IMG_5610 / 5616 / 5653 / 5697`（2026-11-19，iPhone 16 Plus，A7 白天）
- 在 `copy-deck.json` 里以 `kind: "samples"` + `photos[]` 描述，每张可给 `cx/cy` 指定裁切焦点
  （0–1，相对原图），`tile_aspect` 控制格子比例，默认 0.8（4:5）
- 生成器会裁切填满格子、加白边与投影，不缩放变形；照片本身带日期戳，不做二次加工
- 换图只改 `photos[]` 的路径与焦点，然后重跑生成命令；尺寸断言不变

> 5616 那张有可识别人物，必须是你本人或已获授权者；上架前确认这一点，否则换成 5659（城市天际线）之类无脸画面。

## 重新出图

```bash
# 用带 Pillow 的解释器（DSH 运行时自带）
PY=/Users/adam/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
cd store
$PY tools/make_store_screens.py copy-deck.json --print-copy   # 只打印文案表
$PY tools/make_store_screens.py copy-deck.json --out . --root .  # 出图 + 重写 manifest
```

生成器会断言：尺寸等于白名单（header 3840×1646 / search 1920×1280 / iphone 1206×2622 …）、
RGB、无 alpha、header 文案在 1646×661 安全区内。出完图后核对：

```bash
$PY - <<'PY'
import json, hashlib
from PIL import Image
m = json.load(open('manifest.json'))
for a in m['assets']:
    im = Image.open(a['path'])
    assert im.size == (a['width'], a['height']) and im.mode == a['mode']
    assert hashlib.sha256(open(a['path'],'rb').read()).hexdigest() == a['sha256']
print('manifest ok', len(m['assets']))
PY
```

## 换成真机实拍（推荐）

现在前 6 张截图来自 XCUITest harness：模拟器没有相机，取景与成片用的是
`.review/fixtures/mock-night-scene.swift` 里程序化生成的夜景（已做景深模糊 +
闪光衰减，但仍是合成画面）。它们没有版权与肖像风险，适合过审，
但转化率最好的仍然是真机直闪实拍。

替换步骤：

1. 真机拍 3–5 张有人的直闪夜拍（须为你自己或已授权的出镜者）；
2. 保持 1206×2622、PNG、RGB，按 `captures/iphone/` 现有文件名覆盖（至少覆盖
   `02-result.png`、`03-flash-party.png`、`04-roll.png`，`01-camera.png` 视情况）；
3. 重跑上面的出图命令，再跑一次 manifest 校验；
4. `01-result.png` 的文案写的是 A8 直闪，若替换图不是 A8，把 `copy-deck.json`
   里第一条的 `visual` 与 `release/APP_STORE_CONNECT_METADATA.md` 的描述同步改掉。

## 截图流水线修复记录（2026-11-18）

`.review/setup_harness.sh` 以前生成的工程**编译不过**，报 `Unable to resolve module dependency: 'XCTest' (in target 'PocketCCD')` / `no such module 'XCTest'`。

根因不是 XCTest，而是**工程对象 ID 撞车**：fixtures 给 UI 测试和 review 测试用了 `A00000000000000000000122 / 223`，而主工程里这组 ID 已经属于 `ShootingIdentity.swift` 和 `OriginalFrameArchive.swift`（build file 与 file reference 都撞）。重复 ID 让 Xcode 把测试源文件当成 App target 的源文件，于是 App 模块里出现 `import XCTest`。

修法：把 fixtures 的测试文件 ID 换成未占用段——build file `…130 / …131`，file reference `…230 / …231`（见 `.review/fixtures/add_uitest_target.py` 与 `setup_harness.sh`）。修完后 `build-for-testing` 通过，UI 测试可跑。

另外 UI 测试里的品牌文案也跟着改成 `Pocket CCD`（付费墙标题、About 入口），并在 `test03` 开头把镜头恢复成 1×——镜头选择会跨启动记忆，之前那张 01 截图停在 0.5×。

## 从模拟器重截（没有真机时）

```bash
bash .review/setup_harness.sh
xcodebuild test -project .review/harness/PocketCCD.xcodeproj -scheme PocketCCD \
  -destination 'platform=iOS Simulator,id=<iPhone 17 Pro 的 UDID>' \
  -derivedDataPath .derived-store-screens \
  -only-testing:PocketCCDUITests/PocketCCDUITests/test03_camera_chrome \
  -only-testing:PocketCCDUITests/PocketCCDUITests/test04_capture_result_roll \
  -only-testing:PocketCCDUITests/PocketCCDUITests/test05_settings_pages \
  -only-testing:PocketCCDUITests/PocketCCDUITests/test09_flash_party \
  -resultBundlePath .review/store-run.xcresult
xcrun xcresulttool export attachments --path .review/store-run.xcresult \
  --output-path .review/store-run-shots
```

附件名到文件名的映射：

| harness 附件 | captures/iphone/ |
|---|---|
| `10-camera` | `01-camera.png` |
| `21-result` | `02-result.png` |
| `60-flash-party-result` | `03-flash-party.png` |
| `25-roll-one-photo` | `04-roll.png` |
| `14-camera-moment-mode` | `05-moment.png` |
| `34-privacy` | `06-privacy.png` |

注意：`-only-testing` 必须写成 `Bundle/Class/method` 三段，写两段会「通过」但实际执行 0 个用例；
首次跑之前给模拟器授权相册，否则 test04 会在 Save to Photos 处失败：

```bash
xcrun simctl privacy <UDID> grant photos-add work.doublenine.pocketccd
```
