<img src="Docs/AppIcon.png" width="100" height="100" align="right" alt="Table Tool 图标">

# Table Tool Modern

[English](README.en.md) · [示例表格](Examples/coffee.csv) · [MIT 许可](LICENSE)

用 Swift 6 和 AppKit 编写的原生 macOS 表格编辑器，面向 Apple 芯片 Mac。可以查看、编辑和转换 CSV、TSV 及竖线分隔的文本表格。保留 `0001` 这样的编号和 `68.00` 这样的小数原文。

这是基于 [Table Tool](https://github.com/jakob/TableTool) 和 [Tabletool Swift](https://github.com/aoyamashou/Tabletool-Swift) 的独立开源版本。它使用独立的应用标识，可以与原版并存。

## 快速开始

需要 Apple 芯片 Mac、支持 Swift 6 的 Xcode Command Line Tools，以及包含 macOS 15 或更高版本 API 的 SDK。部署目标为 macOS 14。2.0.0 版在 macOS 27.3.1、SDK 27.3 和 Swift 6.4.4 上通过实机测试，较早的系统尚未逐一验证。

```sh
git clone https://github.com/HZH9856/TableTool-Modern.git
cd TableTool-Modern
./build.sh
open ".build/Table Tool Modern.app"
```

构建脚本会生成并校验 `.build/Table Tool Modern.app`。下载源码后可离线构建，无需完整 Xcode 或第三方包管理器。若要长期使用，可将生成的应用拖入「应用程序」。本地构建使用临时签名，未经 Apple 开发者 ID 签名或公证。

### 用示例表格试一遍

用 ⌘O 打开 [Examples/coffee.csv](Examples/coffee.csv)。其中的 5 条虚构库存记录涵盖前导零、逗号、双引号、空字段和单元格内换行。按 ⌘F 搜索「上海」，应看到 2 条记录。

**保存会保留整张表。** 要单独保存这 2 条记录，按 ⇧⌘E，勾选「仅导出符合筛选条件的行」。启用首行表头时，导出副本也会带上表头。

## 常用操作

| 操作 | 快捷键或方式 |
| --- | --- |
| 打开文件或新建标签页 | ⌘O 或 ⌘T，也可拖入文件 |
| 编辑单元格 | 双击或按回车，按 Tab 前往下一列 |
| 编辑多行文本 | ⌘回车 |
| 选中与调整行列顺序 | 点按行号或列标题，拖动调整顺序 |
| 筛选、下一个结果、清除筛选 | ⌘F、⌘G、Esc |
| 显示或隐藏格式检查器 | ⌥⌘I |
| 保存、另存、导出副本 | ⌘S、⇧⌘S、⇧⌘E |
| 设置语言、外观、字号和自动保存 | ⌘, |

## 格式与数据保护

- 可识别逗号、分号、制表符和竖线分隔的文本，支持 UTF-8、GBK、GB18030、UTF-16 等 19 种编码选项。旧编码和表头可能有多种解释，编辑前可通过检查器核对。
- 默认按 ⌘S 保存。可在设置中开启原位自动保存。自动保存和语言偏好在重新启动应用后生效。重新解析已有文稿前需先保存修改。
- 保存时尽量保留原引号、BOM、换行符和短行。混合换行符在修改后会统一为识别出的第一种记录换行符。重排列时可能需要补齐短行。
- 「Excel 预设」导出带 BOM 的 UTF-8 CSV，使用逗号分隔和 CRLF 换行。应用不计算公式，也不直接编辑 `.xlsx` 工作簿。
- 应用在 macOS 沙盒中运行，读写用户选择的文件。表格在本机处理，未申请网络访问权限。

## 开发与测试

```sh
./test.sh
./benchmark.sh 100000
```

测试脚本使用命令行断言工具运行 94 项测试。基准测试在内存中生成 10 万行数据，验证筛选结果和往返读写后的字节是否一致。请在提交更改前运行测试，用虚构数据复现问题。

- [App](App) 包含 AppKit 窗口、文档保存、表格编辑、筛选与导出。
- [CSVCore](CSVCore) 包含解析器、编码转换、格式检测和写入器。详见[接口约定](CSVCore/CONTRACT.md)。
- [Tests](Tests) 和 [CSVCore/Tests](CSVCore/Tests) 包含回归测试与格式样例。

## 来源与许可

本项目使用 [MIT 许可](LICENSE)。[Table Tool v1.2.1](https://github.com/jakob/TableTool/tree/6b32fc1f6f0b16c685e45cda0ee3c1d463d236fd) 提供原版图标、文档工作流、沙盒配置与部分测试样例。[Tabletool Swift](https://github.com/aoyamashou/Tabletool-Swift/tree/5e85946f66049017ea840bb25c4fdd4c50c4361e) 提供 Swift 移植基础、CSVCore、测试和部分翻译。完整署名见 [NOTICE](Resources/NOTICE.txt)。
