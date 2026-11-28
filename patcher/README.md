# 一键打补丁工具

把干净日版 ROM 打上 `chobits-gba-zh-hans-v0.9.5.ips`，产出可直接运行的中文 ROM。
**本工具和补丁都不含 ROM**，输入必须是自己合法持有的日版转储。

## 使用

### 图形界面（Release 里的 EXE）

1. 把 `Chobits-GBA-Patcher.exe` 和 `.ips` 放在同一个文件夹；
2. 把干净日版 `.gba` 拖到 EXE 上（或双击 EXE 后选文件）；
3. 成功后在原盘旁边生成 `<原盘名>-汉化版-v0.9.5.gba`。

程序会先校验原盘的 SHA-256（`443cd8ec…e6914591f`），再校验成品的
SHA-256（`97b80e8f…c5343da9`）。任何一步不符都不会写出文件。

### 命令行（任意平台，需要 Python 3.9+）

```bash
python patcher.py <干净日版.gba>
python patcher.py <干净日版.gba> --ips <补丁.ips> --out <输出.gba>
```

只用标准库，没有第三方依赖。

## 构建 EXE

```bash
python -m PyInstaller --noconfirm --distpath local/dist --workpath local/pyi patcher/patcher.spec
```

## 支持的版本

| 项 | 值 |
| --- | --- |
| 游戏 | ちょびっツ ～アタシだけのヒト～（日版） |
| 卡带头 | `CHOBITS-MMV1` |
| 游戏代码 / 厂商 | `AOCJ` / `9N` |
| 原盘大小 | 8,388,608 字节 |
| 原盘 SHA-256 | `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f` |
| 成品 SHA-256 | `97b80e8f86b702857e970c18cdb862dbfdfdc274b0818cf151d30e53c5343da9` |

其他版本、改版或已经打过别的补丁的 ROM 会被拒绝。
