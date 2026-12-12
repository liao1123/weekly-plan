# 记录

**[下载「记录」1.4.21 · macOS 通用预览版 ZIP](https://github.com/liao1123/weekly-plan/releases/download/v1.4.21/WeeklyPlan-v1.4.21-macOS-universal-preview.zip)** · [版本说明](https://github.com/liao1123/weekly-plan/releases/tag/v1.4.21)

「记录」（原名「周计划」）是一款原生 macOS 应用。用周表和月历安排工作，用 DDL 跟踪截止日期，在 Idea 里验证想法，也可以写一条随记。支持 macOS 14 及以上的 Apple 芯片和 Intel Mac。

打开「记录.app」后，**左键单击屏幕顶部状态栏的日历图标**即可打开主窗口。关闭窗口后，再点图标即可打开。右键可设置置顶、启用登录时打开或退出应用。

主窗口顶部有五个栏目。点击栏目或按 `⌘1` 至 `⌘5` 依次切换周计划、月计划、DDL、Idea 和随记。

点右上角的 **Aa** 调整字号与间距。紧凑、标准、宽松分别以 14、15、16 磅为正文字号，默认使用标准。长文本行距和列表留白会一起调整，随记正文再大一磅。五个栏目和独立 Idea 窗口共用这个设置，重启后仍然保留。

## 功能

### 周计划与月计划

- 点「今天」定位到当天待办，点「本周」回到本周顶部。周目标和每日安排分别显示完成进度。点「本周目标」可收起或展开，拖动日期列右侧的分隔线可调整列宽，应用会记住列宽。
- 点每行右侧的「＋」添加周目标或待办。单击文字可在末尾续写，回车保存。双击进入详细编辑，可按 `⌘↩` 保存或点「删除」并确认。
- 点每日待办左边的方框，按空框（待办）、绿勾（已完成）、红叉（未完成）的顺序循环切换。已完成的文字会划横线，隔天不会自动变成红叉。
- 月计划用左右箭头翻月，也可以直接选日期。日期格标出待办和 DDL 数量。当天详情沿用周表的三种状态，点「打开所在周」可回到周表并定位到这一天。

### DDL

卡片按截止时间排列，待完成事项在前。可以按「全部」「待完成」「已完成」筛选。点「＋」添加，点名称编辑，点方框切换完成状态。时间按 Mac 当前时区显示，红色倒计时可逐条关闭。添加网页链接后，点卡片右侧的链接图标即可打开。

### Idea

写下想法后点「＋」或按 `⌘↩` 保存。点开条目可以补充验证方法和结果，并标记为「待验证」「验证中」或「已验证」。也可以从状态栏菜单选「打开 Idea」，在独立窗口里使用。

按 `⌘F` 搜索想法、验证方法或结果，可同时按状态筛选。拖动左侧的手柄调整优先级，越靠前优先级越高，排序自动保存。筛选后拖动只调整匹配条目的顺序，其他条目的位置保持不变。

### 随记

在随记列表点「＋」或按 `⌘N` 开始写，停笔后自动保存在本机。一天可以写多条，列表只显示有记录的日期，最新的在前。按 `⌘F` 搜索全文，点开旧记录可以续写。误清空正文时，点「恢复原文」可取回上次保存的内容。彻底删除需点垃圾桶并确认。

## 安装与升级

1. 在 [GitHub Releases](https://github.com/liao1123/weekly-plan/releases/tag/v1.4.21) 的 Assets 中下载 `WeeklyPlan-v1.4.21-macOS-universal-preview.zip`。安装 App 无需 Xcode。标有 Source code 的压缩包供开发者使用。
2. 升级前保存编辑，从状态栏右键菜单退出旧版。解压 ZIP，将「记录.app」拖进「应用程序」。从「周计划.app」升级时，请使用新名称打开应用，避免两个版本同时运行。
3. 首次打开「记录.app」后，从 Mac 顶部状态栏的日历图标进入。应用会沿用旧版的本机数据和设置。

1.4.21 预览包使用临时签名，未经 Apple 公证。macOS 可能会提示无法验证开发者。请核对来源与文件校验值，参阅 [Apple 的打开应用说明](https://support.apple.com/zh-cn/102445)。

可在终端运行 `shasum -a 256 ~/Downloads/WeeklyPlan-v1.4.21-macOS-universal-preview.zip`，核对本次发布的 ZIP 的 SHA-256。

```text
52f440fb487208e02ab6090cc44d2ee5f0f496418903966b687c5bad2e4fa1c9
```

## 本机构建

在装有 Swift 6 工具链的 Mac 上执行以下命令。

```sh
sh test.sh
sh build.sh
```

生成的 App 在 `build/记录.app`。运行 `sh package.sh` 会在 `dist/` 生成包含两种架构的 `-universal-preview.zip`。上面的校验值只对应本次上传的附件，本地重新构建的 ZIP 可能不同。

可使用钥匙串里已有的 Apple Development 身份构建本机签名版。以下名称需要替换为本机签名身份。

```sh
WEEKPLAN_SIGNING_IDENTITY='Apple Development: 你的签名身份' sh build.sh build/signed
```

准备公开发布包时，使用 Developer ID Application 身份和预先保存在钥匙串里的 `notarytool` 配置。

```sh
WEEKPLAN_SIGNING_IDENTITY='Developer ID Application: 你的签名身份' \
WEEKPLAN_NOTARY_PROFILE='weekly-plan-notary' \
sh package.sh
```

完成公证后，脚本生成 `-universal.zip`。发布时从本地验收通过的同一份源码构建，将 ZIP 作为对应版本的 GitHub Release 附件。

## 数据与隐私

计划、DDL、Idea 和随记保存在当前 Mac 的 `~/Library/Application Support/local.woxi.weekplan/计划.json`，旧版备注也保留在这个文件里。应用在本机处理这些数据。同时编辑同一条记录时，如果原内容已在别处修改或删除，应用会阻止旧草稿覆盖新内容。可将草稿另存为一条新记录。

项目源码包含 Swift 文件、资源、测试和打包脚本。发布前应核对提交文件及 ZIP 清单。个人计划、构建缓存、日志和签名凭据均列入忽略规则。签名证书及公证凭据保存在本机钥匙串。演示和截图使用示例数据。
