# Pixel Relay for Google Photos

Pixel Relay 是一个运行在 NAS 上的照片中转工具，用于把 NAS 中已有的手机相册自动分批投喂到 Pixel 手机，再由 Pixel 上的 Google 相册完成备份。

它适合这种场景：

- 你已经有一台 NAS，手机照片已经备份到 NAS。
- 你有一台 Pixel，希望利用 Pixel 端 Google 相册备份能力。
- Pixel 存储空间有限，不能一次性接收几百 GB 或数 TB 的照片。
- 你希望流程尽量自动化，但又不希望误删 NAS 原始照片。

> 官方建议式说明：Pixel Relay 不会把 NAS 原始照片库当作可删除对象。项目只读取原始照片，通过硬链接生成临时上传队列；上传队列同步到 Pixel 后，由 Google 相册负责备份。用户确认 Google 相册完成备份后，再清理临时队列。

---

## 工作原理

```text
NAS 原始照片库
/vol1/1000/Android/MobileBackup
        ↓ Pixel Relay 分批硬链接，不复制原文件
NAS 上传队列
/vol1/1000/pixel_backup/RelayUpload/batch_xxx/手机名/年份/原文件
        ↓ VerySync / 微力同步
Pixel 本地目录
/storage/emulated/0/pixel_nas/RelayUpload/batch_xxx/手机名/年份/原文件
        ↓ Google 相册备份设备文件夹
Google Photos
```

Pixel Relay 使用“结构化批次”方式保存目录结构，而不是把几万个文件打平到一个目录。这样通常更适合微力同步、Android 媒体扫描和 Google 相册识别。

---

## 核心特性

- **保护 NAS 原始照片**：只读源目录，不删除 `/vol1/1000/Android/MobileBackup`。
- **硬链接投喂**：同一文件系统内使用硬链接，避免在 NAS 上重复占用大量空间。
- **分批同步**：按容量和文件数量限制每一批，避免 Pixel 被塞满。
- **保留目录结构**：队列结构为 `batch_xxx/手机名/年份/原文件`，同步速度更稳定。
- **Pixel 空间检测**：通过 Termux SSH 读取 Pixel 剩余空间，空间不足时不继续投喂。
- **安全模式**：默认 `AUTO_CLEANUP=0`，不会自动删除；需要用户确认 Google 相册备份完成后手动标记完成。
- **交互式菜单**：提供 `en` 快捷命令，支持查看状态、手动运行、完成批次、取消批次、设置计划任务等。
- **防误删保护**：Pixel SSH 断开或空间读取失败时，脚本跳过本轮，不会把 `0MB` 误判为需要删除。

---

## 目录说明

| 路径 | 作用 | 是否会被删除 |
|---|---|---|
| `/vol1/1000/Android/MobileBackup` | NAS 原始照片库 | 不会 |
| `/vol1/1000/pixel_backup/RelayUpload` | NAS 临时上传队列 | 会，在用户确认完成后删除 |
| `/storage/emulated/0/pixel_nas/RelayUpload` | Pixel 本地接收目录 | 会，在用户确认完成后删除 |
| `/vol1/1000/pixel_relay_state` | 脚本状态记录 | 不建议手动删除 |
| `/etc/pixel-relay.conf` | 配置文件 | 不会自动删除 |

---

## 系统要求

### NAS 端

- Linux NAS，例如飞牛、群晖、Debian、Ubuntu 等。
- Bash、OpenSSH client、GNU coreutils、find、awk、sed。
- 支持硬链接的文件系统，例如 ext4、Btrfs、ZFS 等。
- NAS 原始照片目录和上传队列目录应位于同一文件系统内，否则硬链接会失败。
- 微力同步 / VerySync 已安装并运行。

### Pixel 端

- Android / Pixel 手机。
- Termux 已安装。
- Termux 已执行 `termux-setup-storage` 并授权文件访问。
- Termux 中 SSH 服务可用并能开机自启动。
- Google 相册已安装并登录正确账号。
- 微力同步 / VerySync 已安装，且与 NAS 同步目录配对。

---

## 一、Pixel 端准备

### 1. Termux 授权存储

在 Pixel 手机上打开 Termux，执行：

```bash
termux-setup-storage
```

手机弹出授权窗口时选择允许。授权后，Termux 中的：

```text
$HOME/storage/shared
```

对应 Android 公共存储：

```text
/storage/emulated/0
```

### 2. 创建 Pixel 接收目录

在 NAS 上通过 SSH 测试：

```bash
ssh -p 8022 u0_aXXX@192.168.x.x 'mkdir -p "$HOME/storage/shared/pixel_nas/RelayUpload" && ls -ld "$HOME/storage/shared/pixel_nas/RelayUpload"'
```

成功后，手机真实路径为：

```text
/storage/emulated/0/pixel_nas/RelayUpload
```

### 3. 配置免密码 SSH

Pixel Relay 不会保存 SSH 密码。建议 NAS root 使用密钥登录 Pixel。

在 NAS 上执行：

```bash
mkdir -p /root/.ssh
ssh-keygen -t ed25519 -f /root/.ssh/id_ed25519 -N ""
ssh-copy-id -p 8022 -i /root/.ssh/id_ed25519.pub u0_aXXX@192.168.x.x
```

测试：

```bash
ssh -p 8022 u0_aXXX@192.168.x.x 'df -h /storage/emulated/0'
```

如果不再要求输入密码，说明免密登录成功。

---

## 二、微力同步 / VerySync 设置

### NAS 端同步目录

```text
/vol1/1000/pixel_backup
```

推荐设置：

```text
仅发送模式：开启
忽略删除：开启
```

### Pixel 端同步目录

```text
/storage/emulated/0/pixel_nas
```

推荐设置：

```text
仅发送模式：关闭
忽略删除：关闭
```

这样 NAS 中的：

```text
/vol1/1000/pixel_backup/RelayUpload
```

会同步到 Pixel：

```text
/storage/emulated/0/pixel_nas/RelayUpload
```

---

## 三、安装 Pixel Relay

克隆项目后，在 NAS 上执行：

```bash
git clone https://github.com/your-name/pixel-relay-gphotos.git
cd pixel-relay-gphotos
sudo ./install.sh
```

安装后会生成：

```text
/usr/local/bin/pixel-relay
/usr/local/bin/pixel-relay-menu
/usr/local/bin/en
/etc/pixel-relay.conf
```

编辑配置：

```bash
nano /etc/pixel-relay.conf
```

需要重点修改：

```bash
SRC_ROOT="/vol1/1000/Android/MobileBackup"
QUEUE_ROOT="/vol1/1000/pixel_backup/RelayUpload"
PIXEL_ROOT="/data/data/com.termux/files/home/storage/shared/pixel_nas/RelayUpload"
PIXEL_HOST="192.168.x.x"
PIXEL_PORT="8022"
PIXEL_USER="u0_aXXX"
```

---

## 四、首次体检

执行：

```bash
pixel-relay doctor
```

正常输出应包含：

```text
Check Pixel SSH:
ok
...
Check verysync access:
...
Check hardlink:
hardlink ok
```

如果硬链接失败，通常表示 `SRC_ROOT` 和 `QUEUE_ROOT` 不在同一文件系统内。

---

## 五、运行第一批

执行：

```bash
pixel-relay run
```

查看日志：

```bash
tail -n 100 /var/log/pixel_relay.log
```

正常会看到类似：

```text
Create structured batch: batch_20260604_120000, limit=6000MB, max_files=3000
Batch staged: batch_20260604_120000, files=1234, size=5999MB
```

查看 NAS 队列：

```bash
du -sh /vol1/1000/pixel_backup/RelayUpload
find /vol1/1000/pixel_backup/RelayUpload -maxdepth 5 -type d | head
```

应看到类似：

```text
/vol1/1000/pixel_backup/RelayUpload/batch_20260604_120000
/vol1/1000/pixel_backup/RelayUpload/batch_20260604_120000/iPhone 15 Plus
/vol1/1000/pixel_backup/RelayUpload/batch_20260604_120000/iPhone 15 Plus/2024
```

---

## 六、Google 相册设置

在 Pixel 打开 Google 相册：

```text
Google 相册 → 头像 → 相册设置 → 备份 → 备份设备文件夹
```

打开：

```text
pixel_nas / RelayUpload
```

之后每个 batch 同步到该目录后，Google 相册会自动扫描并上传。

---

## 七、交互式菜单

执行：

```bash
en
```

菜单功能：

```text
1) 查看状态（带解释）
2) 手动运行一轮（生成下一批上传队列）
3) 查看当前批次
4) 标记批次已上传完成并删除（写入 done，不再重复传）
5) 取消批次，不标记完成（以后会重新传）
6) 清空当前队列，不标记完成（全部重试用）
7) 设置/修改自动计划（crontab）
8) 暂停自动计划
9) 修改参数
10) 查看日志
11) 开启安全模式（AUTO_CLEANUP=0，推荐）
12) 关闭安全模式（AUTO_CLEANUP=1，到期自动清理）
```

### 常用快捷命令

```bash
en              # 打开菜单
en s            # 查看状态
en run          # 手动运行一轮
en log          # 查看日志
en start        # 每 30 分钟自动运行
en stop         # 暂停自动运行
en safe         # 开启安全模式 AUTO_CLEANUP=0
en unsafe       # 关闭安全模式 AUTO_CLEANUP=1
```

---

## 八、推荐流程

### 历史照片补传阶段

建议使用安全模式：

```bash
en safe
```

也就是：

```bash
AUTO_CLEANUP=0
```

流程：

```text
1. en run 或 crontab 自动生成 batch
2. 微力同步 batch 到 Pixel
3. Google 相册上传
4. Google 相册显示“备份完成”
5. en → 4 标记批次已上传完成并删除
6. 下一轮继续投喂
```

### 日常新增照片阶段

历史照片补完后，可以继续保持安全模式，也可以在非常确认流程稳定后开启自动清理：

```bash
en unsafe
```

开启后，超过 `KEEP_DAYS` 的批次会自动清理。

> 不建议在历史补传阶段开启自动清理，因为 Google 相册是否完成上传无法被脚本准确读取。

---

## 九、自动计划

通过菜单设置：

```bash
en
# 选择 7
```

或者直接开启每 30 分钟运行：

```bash
en start
```

查看 crontab：

```bash
en cron
```

暂停：

```bash
en stop
```

---

## 十、参数解释

配置文件：

```bash
nano /etc/pixel-relay.conf
```

关键参数：

| 参数 | 默认值 | 说明 |
|---|---:|---|
| `BATCH_MAX_MB` | 6000 | 单个 batch 最大容量，单位 MB。 |
| `BATCH_MAX_FILES` | 3000 | 单个 batch 最多文件数，防止小文件过多导致同步慢。 |
| `MAX_QUEUE_MB` | 12000 | RelayUpload 总队列上限。达到后不再新增 batch。 |
| `MIN_PIXEL_FREE_MB` | 18000 | Pixel 至少保留空间。低于该值不再投喂。 |
| `KEEP_DAYS` | 30 | 自动清理模式下，batch 保留天数。 |
| `AUTO_CLEANUP` | 0 | 0 为手动确认删除；1 为到期自动删除。 |

推荐起步值：

```bash
BATCH_MAX_MB=6000
BATCH_MAX_FILES=3000
MAX_QUEUE_MB=12000
MIN_PIXEL_FREE_MB=18000
KEEP_DAYS=30
AUTO_CLEANUP=0
```

---

## 十一、如何判断某批可以删除

在 Pixel 上打开 Google 相册，查看右上角头像的备份状态。

当 Google 相册显示：

```text
备份完成
```

并且照片能在 Google 相册主时间线中看到，就可以在菜单中执行：

```text
en → 4
```

这会做三件事：

1. 删除 NAS 上传队列中的 batch。
2. 删除 Pixel 本地对应 batch。
3. 把该 batch 中的文件记录到 `done_files.keys`，以后不会重复投喂。

如果不确定是否上传完成，请使用：

```text
en → 5
```

这会删除当前队列，但不写入 done，以后会重新投喂。

---

## 十二、故障排查

### 1. Pixel free 显示 0MB

含义：NAS 无法通过 SSH 读取 Pixel 存储。可能原因：

- Pixel 离线。
- Termux SSH 没启动。
- 手机 Wi-Fi 断开。
- SSH 密钥失效。

测试：

```bash
ssh -p 8022 u0_aXXX@192.168.x.x 'df -h /storage/emulated/0'
```

Pixel Relay 在这种情况下会跳过本轮，不会删除 batch。

### 2. 同步很慢

常见原因：

- 文件数量太多。
- Pixel 处于省电模式。
- 微力同步被 Android 后台限制。
- Pixel 使用 2.4GHz Wi-Fi。

建议：

```text
Pixel 插电
微力同步电池设置为不受限制
Google 相册电池设置为不受限制
Termux 电池设置为不受限制
使用 5GHz Wi-Fi
降低 BATCH_MAX_FILES
```

### 3. 硬链接失败

测试：

```bash
pixel-relay doctor
```

如果出现 hardlink failed，通常说明 `SRC_ROOT` 和 `QUEUE_ROOT` 不在同一文件系统。需要把队列目录放到和原始照片库相同的存储卷中。

### 4. VerySync 没有权限

修复：

```bash
pixel-relay fix-acl
```

或者手动：

```bash
setfacl -m u:verysync:--x /vol1
setfacl -m u:verysync:--x /vol1/1000
setfacl -R -m u:verysync:rX /vol1/1000/pixel_backup
```

### 5. 误取消了 batch

如果使用了“取消批次，不标记完成”，不用担心。原始照片还在，脚本以后会重新投喂。

---

## 安全说明

Pixel Relay 的安全边界如下：

- 不删除 `SRC_ROOT` 中的原始照片。
- 删除动作只发生在 `QUEUE_ROOT` 和 `PIXEL_ROOT`。
- 默认不开启自动清理。
- Pixel SSH 失败时不会触发删除。
- 用户应在 Google 相册确认备份完成后，再标记 batch 完成。

本项目不能直接读取 Google 相册内部的“每个文件是否已上传完成”状态。因此，是否标记完成需要用户依据 Google 相册 App 的备份状态确认。

---

## 卸载

```bash
sudo ./uninstall.sh
```

卸载只删除命令和 crontab 任务，不删除配置和状态目录。

---

## License

MIT License
