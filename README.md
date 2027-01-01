# 触记 NFC · TapNote

**作者 KAY奶茶**　·　iPhone / iOS 17 及以上　·　SwiftUI、Core NFC 与 Vision

[下载 v1.1.0 未签名 IPA](https://github.com/weiweicai261-ai/TapNote-NFC/releases/download/v1.1.0/TapNote-1.1.0-unsigned.ipa)　·　[所有版本](https://github.com/weiweicai261-ai/TapNote-NFC/releases)　·　[项目仓库](https://github.com/weiweicai261-ai/TapNote-NFC)

触记可以识别常见读卡器品牌、读写兼容的 NFC 标签，并管理已开通的门禁与电梯入口。

**只有实体卡时，请继续带上原卡。** 保存卡片、生成二维码、安装自签 IPA 都不会让手机自动获得开门或选层权限。触记不模拟实体门禁卡，也不制作住户钥匙。

![触记 NFC 的扫卡、卡包、写标签和通行页面](docs/TapNote-UI.png)

## 从实体卡开始

1. 在「通行」轻点「只有实体卡？」。选择读卡器上品牌文字的局部照片，或手动输入字样。避开住址、人脸、卡号与二维码。
2. 触记在设备上匹配 22 个常见品牌。只识别文字，无法判断纯图形标志。电梯厂牌可能与读卡器不同。没有匹配结果时，不会猜测机型。
3. 核实官方应用的开发者和机型。若小区已开通手机通行服务，可在官方住户账户内查看激活选项。大门与电梯楼层的权限需要分别核实。支持 Apple 钱包的楼宇可通过发行方的邀请添加住户钥匙。

## 先确认你需要的功能

| 功能 | 实际条件 |
| --- | --- |
| 扫描标签 | 需要支持 NFC 的 iPhone 和具备 NFC Tag Reading 授权的签名。扫描后显示技术类型、NDEF 状态、可用时的容量以及公开内容摘要。 |
| 卡包 | 能手动建立门禁、电梯、标签等记录。支持收藏置顶、搜索、排序、编辑、分享技术摘要、删除和 JSON 合并备份。记录不能直接刷卡。 |
| 写入标签 | 只为自己的空白可写 NDEF Type 2 标签设计，如部分 NTAG213、215、216。系统须将标签识别为 Ultralight。仅写一条文字或 HTTPS 网址，检查空白和容量后写入，再读回校验。 |
| 二维码 | 用本地文字或 HTTPS 网址生成和分享普通二维码。不会自动成为小区通行码。 |
| 楼门与电梯入口 | 「通行」页分别添加物业提供的公开 HTTPS 页面或自己已有且获授权的快捷指令名称。确认后打开。入口不会自动授予门禁和楼层权限。 |
| 品牌查找 | 图片识别与名称匹配均在本机完成，不需要 NFC 读卡权限。点选结果才会前往 App Store，匹配不等于支持手机通行。 |
| Apple 钱包 | 通过系统面板预览和添加发行方签名的单个 .pkpass，文件最大 10 MB。住户钥匙按物业说明开通。 |

## 下载和自签

在 [GitHub Releases](https://github.com/weiweicai261-ai/TapNote-NFC/releases/latest) 下载名称以 `-unsigned.ipa` 结尾的文件。Windows 可用 PowerShell 的 `Get-FileHash -Algorithm SHA256` 核对签名前的文件与版本页的校验值。源代码压缩包不能直接安装。

### 自签前核对

证书、描述文件、App ID 必须匹配。若要读写 NFC，请为实际使用的 App ID 开通 **Near Field Communication Tag Reading**，确保签名工具保留以下权限且描述文件允许它。工程使用示例 Bundle ID `com.example.tapnote.localapp`，应改为你自己配置的标识。

```xml
<key>com.apple.developer.nfc.readersession.formats</key>
<array><string>TAG</string></array>
```

单独把以上内容写进文件不会产生授权。若签名工具移除了这项能力，应用即使能启动，系统也可能拒绝 NFC 会话。无需向任何人提供你的证书、登录账号或密码。

没有 NFC 读卡权限时，仍可使用手动记卡、本地二维码、读卡器品牌查找和已授权入口。Apple 的 NFC Tag Reading 只负责标签读写，不会授予卡模拟能力。

## 自己编译和测试

- **GitHub Actions** 在自己的仓库打开 **Actions → Build TapNote → Run workflow**。构建使用 macOS runner，运行前请核对可用额度。工作流仅手动触发，不需要任何证书或密码。
- **构建产物** `TapNote-unsigned` 包含 IPA 和权限示例，`TapNote-Launch` 包含 10 张模拟器截图，`TapNote-Release-Home` 包含 Release 配置的启动截图。请检查全部步骤的结果，IPA 生成后仍有界面测试。
- **自动化检查** 包含本地数据库增删改查、备份边界条件、通行入口校验、空白标签判断、品牌匹配和合成图像文字识别和二维码生成解码。XCUITest 在模拟器内检查手动记卡与重启、品牌查找、通行入口表单、二维码和关于页面。模拟器无法测试实体刷卡。

### 在 Mac 上直接运行

用 Xcode 16 或更高版本打开 `TapNote.xcodeproj`，选中 TapNote target。在 Signing & Capabilities 中选 Team，改成自己的 Bundle Identifier，确认已启用 Near Field Communication Tag Reading。选择连接的 iPhone 运行。模拟器可以查看非 NFC 页面。

如需本机导出未签名 IPA，在工程目录运行 `bash build-mac.sh`。脚本会新建临时构建目录，最后输出包所在路径。它不会上传文件或使用任何签名证书。

## 真机验证范围

- **首次启动** 先创建一条手动记录，编辑备注、收藏、搜索，再关掉应用重新打开。导出备份后再次导入，同一条记录应跳过。测试删除时只用这条测试记录。
- **读卡** 点“开始扫描”，让一张普通 NFC 标签贴近 iPhone 顶部。部分加密卡、专有卡和 125 kHz 卡可能无响应。一次扫描失败不能判断具体卡型或权限。
- **写入** 只用可消耗的个人空白测试标签，写入“触记测试”。等待读回验证后再扫描。对同一张已有内容的测试标签再次尝试写入，应提示不允许覆盖。中途中断请重新扫描检查状态。
- **物业入口** 先在“快捷指令”中建一个只显示通知的测试指令，在「通行」页输入相同名称，确认调用后应看到通知。实际通行需要物业另行开通。不要在网址里保存令牌或密码。
- **应用锁** 从「扫卡」页的齿轮开启。回到桌面后再次进入，应该要求设备验证。应用锁不保护外部导出的文件。

## 数据与权限

品牌照片交给本机 Vision 识别。触记不保存照片或完整识别文字，不会自动打开图片中的网址。查询 App Store 时只使用匹配到的品牌名或对应的公开应用链接。

卡包文件使用 iOS 完整文件保护，排除在常规设备备份之外。入口名称和公开地址保存在应用偏好设置中。扫描不会收集原始卡号，也不会自动访问标签中的链接。只有勾选后才将公开内容摘要随卡保存，最多查看前 12 条记录的文字摘录或网址域名。

JSON 备份为明文，不包含物业入口。卡包上限为 500 条、4 MB。导入按内部 UUID 去重，现有记录不会被覆盖。更换签名标识或卸载前请先备份。清空本机数据不会撤销物业权限或删除系统钱包票券。

## Apple 资料

- [NFC Tag Reader Session Formats 权限](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.nfc.readersession.formats)
- [NFCTagReaderSession 支持的标签与前置条件](https://developer.apple.com/documentation/corenfc/nfctagreadersession)
- [添加物业发放的住户钥匙](https://support.apple.com/zh-cn/119941)
- [Apple NFC 与安全元件平台的授权范围](https://developer.apple.com/support/nfc-se-platform/)
