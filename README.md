# iMusic

基于 [Kumone（雲の音）](https://github.com/missuo/kumone) 魔改的个人自用音乐播放器（iOS）。

作者：Puppy-ball（Lilith）与 Muse（AI 协作者）共同开发。

原版 Kumone 是网易云音乐的第三方客户端，歌单与收藏都绑定网易云账号。iMusic 在它的界面与播放框架之上做了修改，让它不登录任何第三方账号也能完整使用，并接上了多平台搜索与 LX 自定义音源。

## 功能

- **本地歌单与收藏免登录** —— 不登录网易云等任何第三方账号，即可在本机创建歌单、收藏歌曲
- **LX 自定义音源** —— 可导入 LX 格式的音源脚本（URL 或本地文件），用于 VIP / 灰色歌曲的播放解析，并按 128k → 320k → flac → flac24bit 自动降级尝试
- **多平台搜索** —— 网易云 / 酷我 / 酷狗 / QQ 音乐 / 咪咕 五个平台可切换搜索；外平台歌曲同样可以收藏、加入本地歌单
- **自定义主题色** —— 在「设置 → 外观」里自选强调色（默认红色）
- 保留原版 Kumone 的网易云搜索、灰色歌曲解锁与播放能力

## 安装

从本仓库的 [Releases](https://github.com/Puppy-ball/iMusic/releases) 页面下载最新版 `.ipa` 文件，用 [SideStore](https://sidestore.io) 签名安装到 iPhone。

## 致谢与协议

- 本项目基于 [Kumone（雲の音）](https://github.com/missuo/kumone)（作者 missuo）修改，遵循 [LGPL-3.0](LICENSE) 协议，许可证与原作者署名均完整保留。
- 主要修改：免登录本地歌单与收藏、LX 自定义音源引擎、酷我 / 酷狗 / QQ 音乐 / 咪咕多平台搜索与播放解析、自定义主题色、更名为 iMusic 并更换应用图标。
- 仅供个人学习与自用；音乐数据与版权归各来源平台所有。
