# musicdl 搜歌 — iPhone App

原生 SwiftUI 应用：输入歌名，一个一个搜，点一下把歌下载到手机里，也能在 App 里直接播。

## 来源

- 主力：酷我（oiapi.net 公开接口）——搜索 + 直链，实测可用，支持 FLAC/320K。
- 备用：网易云 / QQ音乐（api.qijieya.cn Meting 代理）——代理不稳定时可能没结果，App 里不报错、只显示有结果的源。

不用登录，不用会员，不用装 Python。

## 编译

GitHub Actions 自动编：push 到 `main` 就跑 `macos-latest`，`xcodebuild archive`
（`CODE_SIGNING_ALLOWED=NO`），再 ad-hoc 签名打成 `.ipa`，在 Actions 的
artifacts 里下载，用 TrollStore 安装。

- Bundle ID：`com.yang.musicdl`
- 部署目标：iOS 15.0
- 显示名：musicdl 搜歌

## 本地开发

用 Xcode 打开 `MusicDLApp.xcodeproj`，选真机或模拟器运行即可。
