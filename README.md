# English

面向个人沉浸备考与长期语感习得的原生 `SwiftUI` + `SwiftData` 全能英语学习工作台（适配 **macOS 15+** 与 **iPadOS 18+** 大屏分屏及实体键盘，支持深浅双模式）。

## v0.1.0 核心特性

- **深浅双模式视觉与扁平排版**：内置 `English` 浅色（暖白纸本 `#FAF7F2`）与深色（曜石暗夜 `#141518`）双外观图标与色彩系统。
- **多考种真题与外刊自适应引擎**：
  - 挂载 `QuestionGroup` 的真题（内置 **雅思阅读** 与 **考研英语** 样卷）自动进入可拖拽比例的**左文右题机考双栏**（含倒计时、题号导航栏、Flag 标记、模考态与复盘态严格隔离）；
  - 无题组语料（内置 **CGTN 外刊** 样文）自动切换为**单栏沉浸双语精读**；
  - 顶栏支持一键**导入本地 `.json` 题库包**。
- **零误差句子级证据定位与同义替换复盘**：点击右侧“定位原文证据句”，左侧通过 `ScrollViewReader` 平滑滚动并高亮对应 `p1_s2` 句子，同时支持三档段落译文（隐藏 / 毛玻璃点击显影 / 双语常显）。
- **离线词形还原点词与多源语境闪卡舱**：集成缓存版 `WordFlowLayout`、`NLTagger` 词形还原与 `ecdict.sqlite` SQLite 离线查询；支持键盘快捷键（`Space` 显影、`1–4` 评分）的 FSRS 间隔重复复习与历次刷题档案统计。

## 本机编译运行（无需安装完整 Xcode IDE）

```bash
bash Tools/build_local_macos_app.sh
open build/English.app
```

## GitHub Actions 云端双端构建

每次推送 `main` 或打 `v*` 标签，`.github/workflows/build.yml` 自动通过 `XcodeGen + xcodebuild` 构建并发布：
- `English-macOS.zip`（macOS 原生应用）
- `English.ipa`（iPadOS / iOS 应用安装包）
