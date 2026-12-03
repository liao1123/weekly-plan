# 周计划

「周计划」是一款原生 macOS 应用，用周表整理日常工作，用月历回查历史安排，用 DDL 倒计时跟踪会议、交稿和长期待办。支持 macOS 14 及以上的 Apple 芯片和 Intel Mac。

打开「周计划.app」后，**左键单击屏幕顶部状态栏的日历图标**即可查看周计划。关闭窗口后，再点图标即可打开。右键可设置置顶、启用登录时打开或退出应用。

主窗口顶部可点击「周计划」「月计划」「DDL」「Idea」直接切换。

## 功能

- **周计划**。按周一到周日排布。拖动日期与待办之间的分隔线可调整列宽，应用会记住列宽设置。点「＋」添加周目标或当天待办。单击任务文字可在末尾续写，按回车保存，双击可打开详细编辑和删除。每点一次每日待办左边的方框，状态就按「空框（待办）→ 绿勾（已完成）→ 红叉（未完成）→ 空框」切换。完成时文字划横线。
- **月计划**。在月历里查看整月安排。点月份标题两侧的箭头切换上个月或下个月。日期格标出待办和 DDL 的数量。选中日期后可查看当天详情，点「打开所在周」回到周表并定位到那一天。
- **DDL**。独立栏目用等高卡片按时间展示截止事项，未完成项在前。卡片随窗口宽度自动并排，红色倒计时可逐条关闭，时间按 Mac 当前时区显示。点「＋」添加，点名称编辑，点方框切换完成状态。可附上网页链接，点卡片右侧的链接图标打开。
- **Idea**。写下想法后点「＋」或按 `⌘↩` 保存。拖动每条 Idea 左侧的手柄可调整优先级，越靠前优先级越高，排序会自动保存。点开一条 Idea 可以补充验证方法和结果，并标记为「待验证」「验证中」或「已验证」。可按状态筛选，换周后仍能找到之前的记录。也可以从状态栏菜单选「打开 Idea」，在独立窗口里使用。

## 安装

正式发布后，从 GitHub Releases 下载 macOS 通用 ZIP，解压后把「周计划.app」拖进「应用程序」，并打开一次。更新前先保存当前编辑并退出旧版本。 [GitHub Releases](https://github.com/liao1123/weekly-plan/releases)

默认的本地构建使用临时签名，预览包可用于本机测试。对外提供下载的安装包使用 Developer ID 签名和 Apple 公证。 [Apple 签名与公证说明](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 本机构建

在装有 Swift 6 工具链的 Mac 上执行以下命令。

```sh
sh test.sh
sh build.sh
```

生成的 App 在 `build/周计划.app`。运行 `sh package.sh` 会在 `dist/` 生成包含两种架构的 `-native-preview.zip`。安装 App 不需要安装 Xcode、模拟器或其他运行时。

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

计划、DDL 和 Idea 保存在当前 Mac 的「应用程序支持」目录。应用在本机处理这些数据，原数据文件也保存着旧版本的备注。

项目源码包含 Swift 文件、资源、测试和打包脚本。发布前应核对提交文件及 ZIP 清单。个人计划、构建缓存、日志和签名凭据均列入忽略规则。签名证书及公证凭据保存在本机钥匙串。演示和截图使用示例数据。
