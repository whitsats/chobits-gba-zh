# 数据目录

本目录保存与平台无关的槽位清单、译名和译稿。当前尚无译文，字段先定稿。

## 译名

- 唯一来源为父项目 `../../data/glossary.tsv`（东立爱藏版核对，24 条）。
- GBA 原文与父项目不一致的专名写入 `glossary-gba.tsv`，字段同父表，并注明依据；不复制父表。

## 槽位清单 `text-index.jsonl`

由汉化 L1 生成，一行一个文本槽位，id 定稿后不再变更：

```json
{"id": "AOCJ:0004eedc-0004ef0c", "offset": 323292, "byte_len": 48, "source_sha256": "...", "source_ja": "イベント番号が大きすぎます。", "ref_count": 1, "control_codes": [], "slot_kind": "system"}
```

- `source_ja`：从 ROM 解出的日文原文（便于人工校对，不参与构建）。
- `ref_count`：被引用的次数，>1 表示共享槽位。
- `slot_kind`：`system` / `place` / `name` / `script` / `unknown`。

## 译稿 `translation.jsonl`

一行一条，与 `text-index.jsonl` 的 `id` 一一对应：

```json
{"id": "AOCJ:0004eedc-0004ef0c", "source_sha256": "...", "source_ja": "...", "zh_hans": "...", "gba_short": null, "tm_source": "exact", "tm_id": "SLPM_652.55:00103353-001033ab", "translation_status": "draft_review_pending"}
```

- `tm_source`：`exact` / `joined` / `fuzzy` / `manual`，标明译文来自父项目哪种匹配。
- `tm_id`：命中的父项目译稿 id，`manual` 时为 null。
- `gba_short`：受槽位宽度限制时的短写；构建器优先使用它，为空时使用 `zh_hans`。
- `translation_status`：`draft_review_pending` / `reviewed` / `blocked`。

## 父项目输入（只读）

| 路径 | 用途 |
| --- | --- |
| `../../data/translation_pc.jsonl` | 13,011 条已审译稿，含 `ja` / `ps2_zh` / `pc_zh`，译文记忆来源 |
| `../../data/glossary.tsv` | 权威译名 |

生成的匹配索引与候选写在 `local/analysis/`，可再生，不入库。
